extends Node

# Structure-only networked placement. Server-authoritative. Owns a registry of
# managed nodes and (later) replicates spawn/adopt/reparent/despawn. Continuous
# state (position) stays on each node's MultiplayerSynchronizer; no transform is
# stored here. Written dependency-free so it can run in a standalone test harness.

const WORLD := &"__world__"

# id(StringName) -> { node: Node, source: Dictionary, parent_ref: Dictionary }
var _entries: Dictionary = {}
var _next_id: int = 0
var world_root: Node

func set_world_root(root: Node) -> void:
	world_root = root

func _generate_id() -> StringName:
	var id := &"place_" + str(_next_id)
	_next_id += 1
	return id

func make_world_ref(sub_path: NodePath = ^"") -> Dictionary:
	return { "anchor": WORLD, "sub_path": sub_path }

func make_managed_ref(anchor_id: StringName, sub_path: NodePath = ^"") -> Dictionary:
	return { "anchor": anchor_id, "sub_path": sub_path }

func _resolve_parent(parent_ref: Dictionary) -> Node:
	var base: Node
	if parent_ref["anchor"] == WORLD:
		base = world_root
	else:
		var anchor_entry = _entries.get(parent_ref["anchor"])
		if not anchor_entry: return null
		base = anchor_entry["node"]
	if not base: return null
	var sub: NodePath = parent_ref["sub_path"]
	if sub.is_empty(): return base
	return base.get_node_or_null(sub)

func node_of(id: StringName) -> Node:
	var e = _entries.get(id)
	return e["node"] if e else null

func _apply_spawn(id: StringName, source: Dictionary, parent_ref: Dictionary) -> void:
	var scene := load(source["scene_path"]) as PackedScene
	var node := scene.instantiate()
	node.name = str(id)  # deterministic name -> stable paths across peers
	var parent := _resolve_parent(parent_ref)
	parent.add_child(node)
	_entries[id] = { "node": node, "source": source, "parent_ref": parent_ref }

func _apply_reparent(id: StringName, parent_ref: Dictionary) -> void:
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
