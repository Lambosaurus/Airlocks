extends Node

# Server-authoritative manager for where managed nodes live in the tree. Owns a
# registry of managed nodes and replicates spawn/adopt/reparent/despawn. Only
# hierarchy is managed here — continuous state (position) stays on each node's
# MultiplayerSynchronizer. Written dependency-free so it can run in a standalone
# test harness.
#
# Wire protocol: placement ops are PlacementRef/PlacementSource objects in code,
# but on the wire every op issued in a frame is coalesced into ONE reliable RPC
# (_remote_ops) and encoded compactly — positional arrays, a per-batch string
# table, and integer ids — instead of one fat dict-carrying RPC per op. A flood of
# per-item spawns otherwise saturates ENet's reliable channel by packet *count*,
# which starves the unreliable position sync (measured: throttle collapse + jitter).

# Emitted once the manager has its initial state: immediately on the server, and
# on a client after the first snapshot is applied. is_loaded guards against
# re-applying a later snapshot.
signal loaded

# Server-only: emitted with a peer id once that peer's placement state is ready
# (the host as soon as it has its root; a client once it reports its snapshot
# applied). Lets orchestration gate per-peer work — e.g. spawning that peer's
# player — on the peer actually being able to receive it.
signal peer_loaded(peer_id: int)

var is_loaded: bool = false

# id -> NodePlacement (node, source, parent_ref). Internal only, never wired.
var _entries: Dictionary[StringName, NodePlacement] = {}
var _next_id: int = 0
var world_root: Node

# Managed-node ids are ID_PREFIX + integer; the wire carries just the integer.
const ID_PREFIX := "entity_"

# The four placement operations. The same value tags a buffered op in code and is
# its op code in the compact wire form (see _encode_op), so there's one vocabulary.
enum Op { SPAWN, ADOPT, REPARENT, DESPAWN }

# Ops issued this frame, flushed as one RPC at frame end (server side). Each entry
# is a small [Op, ...] tuple encoded lazily at flush.
var _op_buffer: Array = []
var _flush_queued := false
# Peers connected since the last flush; served a snapshot at flush time and
# excluded from that flush's live-op broadcast (the ops are already in the snapshot).
var _pending_joiners: Array[int] = []
# Client side: live-op batches that arrived before our snapshot finished applying,
# drained in order once loaded so they never reference a not-yet-spawned node.
var _deferred_ops: Array = []

func set_world_root(root: Node) -> void:
	world_root = root
	# The server is authoritative, so it is loaded as soon as it has its root.
	if multiplayer and multiplayer.is_server():
		_mark_loaded()

func _mark_loaded() -> void:
	if is_loaded: return
	is_loaded = true
	loaded.emit()
	if not multiplayer: return
	if multiplayer.is_server():
		peer_loaded.emit(multiplayer.get_unique_id())  # host is ready for its own player
	else:
		_report_loaded.rpc_id(1)  # tell the server we can now receive our player

# Client -> server: this peer has applied its snapshot and is ready.
@rpc("any_peer", "call_remote", "reliable")
func _report_loaded() -> void:
	if not multiplayer.is_server(): return
	peer_loaded.emit(multiplayer.get_remote_sender_id())

func _generate_id() -> StringName:
	var id := StringName(ID_PREFIX + str(_next_id))
	_next_id += 1
	return id

func _id_to_int(id: StringName) -> int:
	return String(id).trim_prefix(ID_PREFIX).to_int()

func _id_from_int(n: int) -> StringName:
	return StringName(ID_PREFIX + str(n))

func get_world_ref(sub_path: NodePath = ^"") -> PlacementRef:
	return get_managed_ref(PlacementRef.WORLD, sub_path)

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
		var anchor_entry: NodePlacement = _entries.get(parent_ref.anchor)
		if not anchor_entry: return null
		base = anchor_entry.node
	if not base: return null
	if parent_ref.sub_path.is_empty(): return base
	return base.get_node_or_null(parent_ref.sub_path)

func node_of(id: StringName) -> Node:
	var e: NodePlacement = _entries.get(id)
	return e.node if e else null

func id_of(node: Node) -> StringName:
	for id in _entries:
		if _entries[id].node == node:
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
	# Apply spawn-once data before the node enters the tree, so _ready sees it and
	# it never rides the continuous synchronizer.
	for property in source.spawn_data:
		node.set(property, source.spawn_data[property])
	var parent := _resolve_parent(parent_ref)
	parent.add_child(node)
	_entries[id] = NodePlacement.new(id, node, source, parent_ref)

func _apply_reparent(id: StringName, parent_ref: PlacementRef) -> void:
	var e: NodePlacement = _entries.get(id)
	if not e: return
	var node: Node = e.node
	var parent := _resolve_parent(parent_ref)
	e.parent_ref = parent_ref
	if parent and node.get_parent() != parent:
		node.reparent(parent, true)  # keep_global_transform

func _apply_despawn(id: StringName) -> void:
	var e: NodePlacement = _entries.get(id)
	if not e: return
	if is_instance_valid(e.node):
		e.node.queue_free()
	_entries.erase(id)

func _apply_adopt(id: StringName, adopt_path: NodePath, parent_ref: PlacementRef) -> void:
	var node := world_root.get_node_or_null(adopt_path)
	if not node: return
	_entries[id] = NodePlacement.new(id, node, PlacementSource.adopt(adopt_path), parent_ref)
	_apply_reparent(id, parent_ref)

func _ready() -> void:
	if multiplayer:
		multiplayer.peer_connected.connect(_on_peer_connected)

# ---- server API (server only): apply locally now, replicate batched ----

func spawn(scene_path: String, parent_ref: PlacementRef, spawn_data: Dictionary = {}) -> StringName:
	var id := _generate_id()
	var source := PlacementSource.spawn(scene_path, spawn_data)
	_apply_spawn(id, source, parent_ref)
	_enqueue([Op.SPAWN, id, source, parent_ref])
	return id

func adopt(node: Node, parent_ref: PlacementRef) -> StringName:
	var id := _generate_id()
	var adopt_path := get_world_path(node)
	var source := PlacementSource.adopt(adopt_path)
	_entries[id] = NodePlacement.new(id, node, source, parent_ref)
	_apply_reparent(id, parent_ref)
	_enqueue([Op.ADOPT, id, adopt_path, parent_ref], true)
	return id

# Named reparent_to (not reparent) to avoid overriding Node.reparent(Node, bool).
func reparent_to(id: StringName, new_parent_ref: PlacementRef) -> void:
	if not _entries.has(id): return
	_apply_reparent(id, new_parent_ref)
	_enqueue([Op.REPARENT, id, new_parent_ref], true)

func despawn(id: StringName) -> void:
	_apply_despawn(id)
	_enqueue([Op.DESPAWN, id], true)

# ---- batching: coalesce a frame's ops into one reliable RPC ----

# Spawns can flood (hundreds/frame from item spawners), so they coalesce into a
# per-frame batch. Adopt/reparent/despawn are rare user actions and flush
# immediately: deferring a reparent to frame-end made it land on the client AFTER
# the state that depends on it — the slot's _assigned_path (resolves the item by
# path) and the item's own post-reparent position/held sync — which broke slotting.
func _enqueue(op: Array, immediate := false) -> void:
	_op_buffer.append(op)
	if immediate:
		_flush_ops()
	else:
		_queue_flush()

func _queue_flush() -> void:
	if _flush_queued: return
	_flush_queued = true
	call_deferred("_flush_ops")

func _flush_ops() -> void:
	_flush_queued = false
	var joiners := _pending_joiners
	_pending_joiners = []

	# Serve each joiner a snapshot of state as of NOW (this frame's ops already
	# applied on the server), so they never also receive those ops as live deltas.
	if not joiners.is_empty():
		var snap := _encode_ops(_build_snapshot_ops())
		for peer_id in joiners:
			_receive_snapshot.rpc_id(peer_id, snap[0], snap[1])

	# Broadcast this frame's live ops to already-established peers only.
	if not _op_buffer.is_empty():
		var enc := _encode_ops(_op_buffer)
		_op_buffer.clear()
		for peer_id in multiplayer.get_peers():
			if peer_id in joiners: continue
			_remote_ops.rpc_id(peer_id, enc[0], enc[1])

# ---- compact codec ----
# A batch on the wire is [string_table, ops]. Every distinct string the ops need
# (scene paths, sub-paths, spawn-data keys/values) is interned once into
# string_table; each op then refers to it by integer index (a "sid", string id)
# instead of repeating the text — so 500 spawns of the same scene carry the path
# once. string_index is the encode-side reverse map (string -> index) used to dedupe
# while building the table; the decoder only needs the table itself.

# Intern one piece of text (a scene path, sub-path, or spawn-data key/value) into
# the batch's string_table, returning its index (its sid).
func _sid(text: String, string_table: Array, string_index: Dictionary) -> int:
	if string_index.has(text): return string_index[text]
	var i := string_table.size()
	string_table.append(text)
	string_index[text] = i
	return i

# parent -> [kind, anchor_int, sub_sid]  (kind 0 = world, 1 = managed; sub_sid -1 = none)
func _encode_ref(ref: PlacementRef, string_table: Array, string_index: Dictionary) -> Array:
	var sub_sid := -1
	if not ref.sub_path.is_empty():
		sub_sid = _sid(String(ref.sub_path), string_table, string_index)
	if ref.is_world():
		return [0, 0, sub_sid]
	return [1, _id_to_int(ref.anchor), sub_sid]

func _decode_ref(arr: Array, string_table: PackedStringArray) -> PlacementRef:
	var sub: NodePath = ^""
	if arr[2] >= 0: sub = NodePath(string_table[arr[2]])
	if arr[0] == 0:
		return PlacementRef.new(PlacementRef.WORLD, sub)
	return PlacementRef.new(_id_from_int(arr[1]), sub)

# spawn_data -> flat [k_sid, v_sid, ...]. Assumes string keys/values (item type
# path today); a non-string value would need a tagged encoding here.
func _encode_spawn_data(data: Dictionary, string_table: Array, string_index: Dictionary) -> Array:
	var out: Array = []
	for k in data:
		out.append(_sid(String(k), string_table, string_index))
		out.append(_sid(String(data[k]), string_table, string_index))
	return out

func _decode_spawn_data(arr: Array, string_table: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < arr.size():
		out[string_table[arr[i]]] = string_table[arr[i + 1]]
		i += 2
	return out

# raw[0] is an Op and doubles as the wire op code, so it passes straight through;
# only the payload is translated (in-memory objects -> interned indices).
func _encode_op(raw: Array, string_table: Array, string_index: Dictionary) -> Array:
	match raw[0]:
		Op.SPAWN:
			var source: PlacementSource = raw[2]
			return [raw[0], _id_to_int(raw[1]), _sid(source.scene_path, string_table, string_index),
				_encode_ref(raw[3], string_table, string_index), _encode_spawn_data(source.spawn_data, string_table, string_index)]
		Op.ADOPT:
			return [raw[0], _id_to_int(raw[1]), _sid(String(raw[2]), string_table, string_index),
				_encode_ref(raw[3], string_table, string_index)]
		Op.REPARENT:
			return [raw[0], _id_to_int(raw[1]), _encode_ref(raw[2], string_table, string_index)]
		Op.DESPAWN:
			return [raw[0], _id_to_int(raw[1])]
	return []

func _encode_ops(raw_ops: Array) -> Array:
	var string_table: Array = []
	var string_index := {}
	var ops: Array = []
	for raw in raw_ops:
		ops.append(_encode_op(raw, string_table, string_index))
	return [PackedStringArray(string_table), ops]

func _apply_encoded_op(op: Array, string_table: PackedStringArray) -> void:
	match op[0]:
		Op.SPAWN:
			var source := PlacementSource.spawn(string_table[op[2]], _decode_spawn_data(op[4], string_table))
			_apply_spawn(_id_from_int(op[1]), source, _decode_ref(op[3], string_table))
		Op.ADOPT:
			_apply_adopt(_id_from_int(op[1]), NodePath(string_table[op[2]]), _decode_ref(op[3], string_table))
		Op.REPARENT:
			_apply_reparent(_id_from_int(op[1]), _decode_ref(op[2], string_table))
		Op.DESPAWN:
			_apply_despawn(_id_from_int(op[1]))

# ---- RPCs (server -> peers). One batch per frame. ----

@rpc("authority", "call_remote", "reliable")
func _remote_ops(string_table: PackedStringArray, ops: Array) -> void:
	# Buffer live ops that arrive while our snapshot is still applying (chunked
	# across frames), so they never reference a node the snapshot hasn't spawned yet.
	if not is_loaded:
		_deferred_ops.append([string_table, ops])
		return
	for op in ops:
		_apply_encoded_op(op, string_table)

# ---- drop-in: full snapshot to a joining peer, parent-before-child ----

func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server(): return
	# Defer the snapshot to the frame-end flush so it captures this frame's ops and
	# the joiner is cleanly excluded from that flush's live broadcast.
	_pending_joiners.append(peer_id)
	_queue_flush()

func _build_snapshot_ops() -> Array:
	var raw: Array = []
	for id in _topological_order():
		var e: NodePlacement = _entries[id]
		if e.source.is_spawn():
			raw.append([Op.SPAWN, id, e.source, e.parent_ref])
		else:
			raw.append([Op.ADOPT, id, e.source.adopt_path, e.parent_ref])
	return raw

# How many snapshot entries to apply per frame. instantiate()/add_child() for a
# large world would stall the joining peer for a visible beat if done in one frame,
# so the application is spread across frames. Rows are in topological order, so a
# parent is always applied before its children even across a frame boundary.
const SNAPSHOT_CHUNK: int = 64

@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(string_table: PackedStringArray, ops: Array) -> void:
	if is_loaded: return  # only the first snapshot builds our initial state
	var applied := 0
	for op in ops:
		_apply_encoded_op(op, string_table)
		applied += 1
		if applied % SNAPSHOT_CHUNK == 0:
			await get_tree().process_frame
	_mark_loaded()
	# Now that the snapshot is fully applied, drain any live ops that arrived meanwhile.
	for pair in _deferred_ops:
		for op in pair[1]:
			_apply_encoded_op(op, pair[0])
	_deferred_ops.clear()

func _topological_order() -> Array:
	var result: Array = []
	var placed := {}
	var pending: Array = _entries.keys()
	while not pending.is_empty():
		var progress := false
		var still: Array = []
		for id in pending:
			var parent_ref := _entries[id].parent_ref
			if parent_ref.is_world() or placed.has(parent_ref.anchor):
				result.append(id); placed[id] = true; progress = true
			else:
				still.append(id)
		pending = still
		if not progress:
			for id in pending: result.append(id)  # orphaned; avoid infinite loop
			break
	return result
