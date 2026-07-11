extends Node

# Server-authoritative manager for where managed nodes live in the tree. Owns a
# registry of managed nodes and replicates spawn/adopt/reparent/despawn. Only
# hierarchy is managed here — continuous state (position) stays on each node's
# MultiplayerSynchronizer. Written dependency-free so it can run in a standalone
# test harness.
#
# Placement refs/sources are PlacementRef/PlacementSource objects in code; they
# cross the RPC boundary as plain dicts (to_dict/from_dict), since Godot disables
# object decoding over the network by default.

# Emitted once the manager has its initial state: immediately on the server, and
# on a client after the first snapshot is applied. is_loaded guards against
# re-applying a later snapshot.
signal loaded

var is_loaded: bool = false

# id(StringName) -> { node: Node, source: PlacementSource, parent_ref: PlacementRef }
var _entries: Dictionary = {}
var _next_id: int = 0
var world_root: Node

func set_world_root(root: Node) -> void:
	world_root = root
	# The server is authoritative, so it is loaded as soon as it has its root.
	if multiplayer and multiplayer.is_server():
		_mark_loaded()

func _mark_loaded() -> void:
	if is_loaded: return
	is_loaded = true
	loaded.emit()

func _generate_id() -> StringName:
	var id := &"place_" + str(_next_id)
	_next_id += 1
	return id

func get_world_ref(sub_path: NodePath = ^"") -> PlacementRef:
	return PlacementRef.new(PlacementRef.WORLD, sub_path)

func get_managed_ref(anchor_id: StringName, sub_path: NodePath = ^"") -> PlacementRef:
	return PlacementRef.new(anchor_id, sub_path)

# Path from the world root to a node, for building a world ref that targets it.
func get_world_path(node: Node) -> NodePath:
	return world_root.get_path_to(node)

func _resolve_parent(parent_ref: PlacementRef) -> Node:
	var base: Node
	if parent_ref.is_world():
		base = world_root
	else:
		var anchor_entry = _entries.get(parent_ref.anchor)
		if not anchor_entry: return null
		base = anchor_entry["node"]
	if not base: return null
	if parent_ref.sub_path.is_empty(): return base
	return base.get_node_or_null(parent_ref.sub_path)

func node_of(id: StringName) -> Node:
	var e = _entries.get(id)
	return e["node"] if e else null

func id_of(node: Node) -> StringName:
	for id in _entries:
		if _entries[id]["node"] == node:
			return id
	return &""

# This node's placement id, guaranteed. If it isn't managed yet — e.g. an
# authored item sitting in the world — adopt it at the world root and return the
# new id. Server-only, since adoption mutates the registry and replicates.
func ensure_id(node: Node) -> StringName:
	var id := id_of(node)
	if id == &"":
		id = adopt(node, get_world_ref())
	return id

func _apply_spawn(id: StringName, source: PlacementSource, parent_ref: PlacementRef) -> void:
	var scene := load(source.scene_path) as PackedScene
	var node := scene.instantiate()
	node.name = str(id)  # deterministic name -> stable paths across peers
	var parent := _resolve_parent(parent_ref)
	parent.add_child(node)
	_entries[id] = { "node": node, "source": source, "parent_ref": parent_ref }

func _apply_reparent(id: StringName, parent_ref: PlacementRef) -> void:
	var e = _entries.get(id)
	if not e: return
	var node: Node = e["node"]
	var parent := _resolve_parent(parent_ref)
	e["parent_ref"] = parent_ref
	if parent and node.get_parent() != parent:
		node.reparent(parent, true)  # keep_global_transform

func _apply_despawn(id: StringName) -> void:
	var e = _entries.get(id)
	if not e: return
	if is_instance_valid(e["node"]):
		e["node"].queue_free()
	_entries.erase(id)

func _ready() -> void:
	if multiplayer:
		multiplayer.peer_connected.connect(_on_peer_connected)

# ---- server API (server only) ----

func spawn(scene_path: String, parent_ref: PlacementRef) -> StringName:
	var id := _generate_id()
	var source := PlacementSource.spawn(scene_path)
	_apply_spawn(id, source, parent_ref)
	_remote_spawn.rpc(id, source.to_dict(), parent_ref.to_dict())
	return id

func adopt(node: Node, parent_ref: PlacementRef) -> StringName:
	var id := _generate_id()
	var adopt_path := get_world_path(node)
	var source := PlacementSource.adopt(adopt_path)
	_entries[id] = { "node": node, "source": source, "parent_ref": parent_ref }
	_apply_reparent(id, parent_ref)
	_remote_adopt.rpc(id, adopt_path, parent_ref.to_dict())
	return id

# Named reparent_to (not reparent) to avoid overriding Node.reparent(Node, bool).
func reparent_to(id: StringName, new_parent_ref: PlacementRef) -> void:
	if not _entries.has(id): return
	_apply_reparent(id, new_parent_ref)
	_remote_reparent.rpc(id, new_parent_ref.to_dict())

func despawn(id: StringName) -> void:
	_apply_despawn(id)
	_remote_despawn.rpc(id)

# ---- adoption apply (resolve an already-present node by path) ----

func _apply_adopt(id: StringName, adopt_path: NodePath, parent_ref: PlacementRef) -> void:
	var node := world_root.get_node_or_null(adopt_path)
	if not node: return
	_entries[id] = { "node": node, "source": PlacementSource.adopt(adopt_path), "parent_ref": parent_ref }
	_apply_reparent(id, parent_ref)

# ---- RPCs (server -> peers). Refs arrive as dicts; rebuild the objects. ----

@rpc("authority", "call_remote", "reliable")
func _remote_spawn(id: StringName, source: Dictionary, parent_ref: Dictionary) -> void:
	_apply_spawn(id, PlacementSource.from_dict(source), PlacementRef.from_dict(parent_ref))

@rpc("authority", "call_remote", "reliable")
func _remote_adopt(id: StringName, adopt_path: NodePath, parent_ref: Dictionary) -> void:
	_apply_adopt(id, adopt_path, PlacementRef.from_dict(parent_ref))

@rpc("authority", "call_remote", "reliable")
func _remote_reparent(id: StringName, parent_ref: Dictionary) -> void:
	_apply_reparent(id, PlacementRef.from_dict(parent_ref))

@rpc("authority", "call_remote", "reliable")
func _remote_despawn(id: StringName) -> void:
	_apply_despawn(id)

# ---- drop-in: full snapshot to a joining peer, parent-before-child ----

func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server(): return
	_receive_snapshot.rpc_id(peer_id, _build_snapshot())

func _build_snapshot() -> Array:
	var out: Array = []
	for id in _topological_order():
		var e = _entries[id]
		out.append({ "id": id, "source": e["source"].to_dict(), "parent_ref": e["parent_ref"].to_dict() })
	return out

@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(snapshot: Array) -> void:
	if is_loaded: return  # only the first snapshot builds our initial state
	for row in snapshot:
		var source := PlacementSource.from_dict(row["source"])
		var parent_ref := PlacementRef.from_dict(row["parent_ref"])
		if source.is_spawn():
			_apply_spawn(row["id"], source, parent_ref)
		else:
			_apply_adopt(row["id"], source.adopt_path, parent_ref)
	_mark_loaded()

func _topological_order() -> Array:
	var result: Array = []
	var placed := {}
	var pending: Array = _entries.keys()
	while not pending.is_empty():
		var progress := false
		var still: Array = []
		for id in pending:
			var parent_ref: PlacementRef = _entries[id]["parent_ref"]
			if parent_ref.is_world() or placed.has(parent_ref.anchor):
				result.append(id); placed[id] = true; progress = true
			else:
				still.append(id)
		pending = still
		if not progress:
			for id in pending: result.append(id)  # orphaned; avoid infinite loop
			break
	return result
