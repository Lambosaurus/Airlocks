# Networked Placement Service Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A server-authoritative `NetworkPlacement` autoload that replicates *structure* (spawn / adopt / reparent / despawn of nodes) so items can be truly reparented between the world, holders, and moving structures — and stay correct for drop-in joiners — replacing the `duplicate + free` transfer.

**Architecture:** The service owns a registry `id -> { node, source, parent_ref }`. The server mutates it and replicates via reliable RPCs (deltas) plus a full snapshot to each joining peer (applied parent-before-child). Continuous position stays on each node's existing `MultiplayerSynchronizer`; the service stores no transform. Reparents use `keep_global_transform = true`, proven by the standalone spike to preserve synchronizer replication when every peer moves in lockstep.

**Tech Stack:** Godot 4.7, GDScript, ENet, `MultiplayerSynchronizer`, autoloads.

**Spec:** `docs/superpowers/specs/2026-07-11-networked-placement-design.md`

---

## Testing note

No unit-test framework in this project. Tests here are:
- **Pure-logic headless tests** — `extends SceneTree` scripts run with `godot --headless --script`, no multiplayer, no scene tree hang.
- **Standalone two-peer harness** — a throwaway Godot project under the scratchpad that autoloads a **copy of the real `network_placement.gd`** and runs a server + client as two headless processes (the pattern proven by `reparent_spike`). This validates the networked paths (deltas, drop-in) without the game's Steam autoload. Each harness task copies the current service file in before running.
- **Two-peer playtest** — final acceptance in the real game (two instances).

Scratchpad: `C:/Users/hoppe/AppData/Local/Temp/claude/C--Users-hoppe-OneDrive-Documents-airlocks/2a95c645-b675-484e-8250-26553fc7d248/scratchpad`

The service is written **dependency-free** (no `NetworkService`/`SpawnHandler`/`EntityService` calls) precisely so it runs in the standalone harness.

---

## File structure

- **Create** `services/network_placement.gd` — the autoload. Owns the registry, references, apply-locally functions, RPC deltas, and drop-in snapshot.
- **Modify** `project.godot` — register the `NetworkPlacement` autoload; remove nothing yet.
- **Modify** `tools/item_spawner.gd` — spawn through `NetworkPlacement.spawn` instead of `SpawnHandler.spawn`.
- **Modify** `main/main.gd` — set the placement world root; spawn the hand camera through the service.
- **Modify** `main/main.tscn` — remove the item `MultiplayerSpawner` ("Spawner") and the slot `EntitySpawner`s once items are placement-managed.
- **Modify** `items/slots/slot.gd` — grab/drop become `NetworkPlacement.reparent` calls (no more `move_to_space`, no per-slot spawner).
- **Modify** `actors/player.gd` — `grab`/`drop`/`throw` route through the service; keep the client-request → server-validate flow.
- **Modify** `items/scenes/item.gd` — drop the duplicate-adoption synchronizer guard (items are persistent now).

---

## Phase A — Core service (validated headless / standalone harness)

### Task 1: Service skeleton — registry, ids, reference resolution (pure logic)

**Files:**
- Create: `services/network_placement.gd`
- Test: `<scratchpad>/np_logic.gd`

- [ ] **Step 1: Create the service with ids + reference resolution only**

```gdscript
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
```

- [ ] **Step 2: Write the logic test**

```gdscript
# <scratchpad>/np_logic.gd
extends SceneTree
func _init():
	var NP = load("res://services/network_placement.gd").new()
	get_root().add_child(NP)
	# Fake world tree
	var world = Node.new(); world.name = "World"; get_root().add_child(world)
	var hand = Node.new(); hand.name = "Hand"; world.add_child(hand)
	NP.set_world_root(world)
	# ids are monotonic and unique
	var a = NP._generate_id(); var b = NP._generate_id()
	print("IDS ", a, " ", b, " unique=", a != b)
	# world ref resolves to world_root; sub_path resolves under it
	print("WORLDREF ", NP._resolve_parent(NP.make_world_ref()) == world)
	print("SUBREF ", NP._resolve_parent(NP.make_world_ref(^"Hand")) == hand)
	# managed ref resolves via a registered anchor
	NP._entries["ship1"] = { "node": world, "source": {}, "parent_ref": {} }
	print("MANAGEDREF ", NP._resolve_parent(NP.make_managed_ref(&"ship1", ^"Hand")) == hand)
	quit()
```

Run the service through `--check-only` first:
`godot --headless --check-only --script services/network_placement.gd 2>&1 | grep -iE "error|SCRIPT" || echo clean`
Expected: `clean`.

- [ ] **Step 3: Run the logic test**

Run: `timeout 60 godot --headless --script "<scratchpad>/np_logic.gd" 2>&1 | grep -E "IDS|WORLDREF|SUBREF|MANAGEDREF"`
Expected: `IDS place_0 place_1 unique=true`, `WORLDREF true`, `SUBREF true`, `MANAGEDREF true`.

- [ ] **Step 4: Commit**

```bash
git add services/network_placement.gd
git commit -m "Add NetworkPlacement skeleton: registry, ids, reference resolution

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 2: Local apply — spawn / reparent / despawn (single-peer, no RPC)

**Files:**
- Modify: `services/network_placement.gd`
- Test: `<scratchpad>/np_apply.gd`, `<scratchpad>/np_apply_scene.tscn`

- [ ] **Step 1: Add the apply functions**

Append to `services/network_placement.gd`:

```gdscript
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
```

- [ ] **Step 2: Create the tiny scene the test spawns**

```
# <scratchpad>/np_apply_scene.tscn
[gd_scene format=3]
[node name="Thing" type="Node3D"]
```

- [ ] **Step 3: Write the apply test**

```gdscript
# <scratchpad>/np_apply.gd
extends SceneTree
func _init():
	var NP = load("res://services/network_placement.gd").new()
	get_root().add_child(NP)
	var world = Node3D.new(); world.name = "World"; get_root().add_child(world)
	var box = Node3D.new(); box.name = "Box"; world.add_child(box)
	NP.set_world_root(world)
	# spawn under world
	NP._apply_spawn(&"place_0", {"kind":"spawn","scene_path":"res://np_apply_scene.tscn"}, NP.make_world_ref())
	var n = NP.node_of(&"place_0")
	print("SPAWN in_world=", n.get_parent() == world, " name=", n.name)
	# reparent under Box
	NP._apply_reparent(&"place_0", NP.make_world_ref(^"Box"))
	print("REPARENT under_box=", NP.node_of(&"place_0").get_parent() == box)
	# despawn
	NP._apply_despawn(&"place_0")
	print("DESPAWN gone=", NP.node_of(&"place_0") == null)
	quit()
```

- [ ] **Step 4: Run it**

Copy the service into the scratchpad project used by earlier spikes is not needed — this test loads `res://services/network_placement.gd` from the game project. Run from the game root:
`timeout 60 godot --headless --path . --script "<scratchpad>/np_apply.gd" 2>&1 | grep -E "SPAWN|REPARENT|DESPAWN"`
Expected: `SPAWN in_world=true name=place_0`, `REPARENT under_box=true`, `DESPAWN gone=true`.

Note: `np_apply_scene.tscn` must be reachable as `res://np_apply_scene.tscn`; copy it into the game root for the test and delete after, or place it under a `tests/` dir and adjust the path. Use: `cp "<scratchpad>/np_apply_scene.tscn" np_apply_scene.tscn` before, `rm np_apply_scene.tscn` after. Do NOT commit it.

- [ ] **Step 5: Commit**

```bash
git add services/network_placement.gd
git commit -m "NetworkPlacement: local apply for spawn/reparent/despawn

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 3: Server API + RPC deltas + drop-in snapshot

**Files:**
- Modify: `services/network_placement.gd`

- [ ] **Step 1: Add server API, RPCs, adoption, and the snapshot**

Append:

```gdscript
func _ready() -> void:
	if multiplayer:
		multiplayer.peer_connected.connect(_on_peer_connected)

# ---- server API (server only) ----

func spawn(scene_path: String, parent_ref: Dictionary) -> StringName:
	var id := _generate_id()
	var source := { "kind": "spawn", "scene_path": scene_path }
	_apply_spawn(id, source, parent_ref)
	_remote_spawn.rpc(id, source, parent_ref)
	return id

func adopt(node: Node, parent_ref: Dictionary) -> StringName:
	var id := _generate_id()
	var adopt_path := world_root.get_path_to(node)
	var source := { "kind": "adopt", "adopt_path": adopt_path }
	_entries[id] = { "node": node, "source": source, "parent_ref": parent_ref }
	_apply_reparent(id, parent_ref)
	_remote_adopt.rpc(id, adopt_path, parent_ref)
	return id

func reparent(id: StringName, new_parent_ref: Dictionary) -> void:
	if not _entries.has(id): return
	_apply_reparent(id, new_parent_ref)
	_remote_reparent.rpc(id, new_parent_ref)

func despawn(id: StringName) -> void:
	_apply_despawn(id)
	_remote_despawn.rpc(id)

# ---- adoption apply (resolve an already-present node by path) ----

func _apply_adopt(id: StringName, adopt_path: NodePath, parent_ref: Dictionary) -> void:
	var node := world_root.get_node_or_null(adopt_path)
	if not node: return
	_entries[id] = { "node": node, "source": {"kind":"adopt","adopt_path":adopt_path}, "parent_ref": parent_ref }
	_apply_reparent(id, parent_ref)

# ---- RPCs (server -> peers) ----

@rpc("authority", "call_remote", "reliable")
func _remote_spawn(id: StringName, source: Dictionary, parent_ref: Dictionary) -> void:
	_apply_spawn(id, source, parent_ref)

@rpc("authority", "call_remote", "reliable")
func _remote_adopt(id: StringName, adopt_path: NodePath, parent_ref: Dictionary) -> void:
	_apply_adopt(id, adopt_path, parent_ref)

@rpc("authority", "call_remote", "reliable")
func _remote_reparent(id: StringName, parent_ref: Dictionary) -> void:
	_apply_reparent(id, parent_ref)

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
		out.append({ "id": id, "source": e["source"], "parent_ref": e["parent_ref"] })
	return out

@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(snapshot: Array) -> void:
	for row in snapshot:
		if row["source"]["kind"] == "spawn":
			_apply_spawn(row["id"], row["source"], row["parent_ref"])
		else:
			_apply_adopt(row["id"], row["source"]["adopt_path"], row["parent_ref"])

func _topological_order() -> Array:
	var result: Array = []
	var placed := {}
	var pending: Array = _entries.keys()
	while not pending.is_empty():
		var progress := false
		var still: Array = []
		for id in pending:
			var anchor = _entries[id]["parent_ref"]["anchor"]
			if anchor == WORLD or placed.has(anchor):
				result.append(id); placed[id] = true; progress = true
			else:
				still.append(id)
		pending = still
		if not progress:
			for id in pending: result.append(id)  # orphaned; avoid infinite loop
			break
	return result
```

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script services/network_placement.gd 2>&1 | grep -iE "error|SCRIPT" || echo clean`
Expected: `clean`.

- [ ] **Step 3: Topological-order logic test**

```gdscript
# <scratchpad>/np_topo.gd
extends SceneTree
func _init():
	var NP = load("res://services/network_placement.gd").new()
	# child before parent in insertion order; topo must reorder parent first
	NP._entries["child"] = { "source":{}, "parent_ref": NP.make_managed_ref(&"ship") }
	NP._entries["ship"]  = { "source":{}, "parent_ref": NP.make_world_ref() }
	var order = NP._topological_order()
	print("TOPO ", order, " ship_before_child=", order.find("ship") < order.find("child"))
	quit()
```

Run: `timeout 60 godot --headless --path . --script "<scratchpad>/np_topo.gd" 2>&1 | grep TOPO`
Expected: `ship_before_child=true`.

- [ ] **Step 4: Commit**

```bash
git add services/network_placement.gd
git commit -m "NetworkPlacement: server API, RPC deltas, drop-in snapshot

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 4: Validate replication + drop-in in a standalone two-peer harness

**Files:**
- Create: `<scratchpad>/np_harness/project.godot`, `<scratchpad>/np_harness/main.gd`, `<scratchpad>/np_harness/main.tscn`, `<scratchpad>/np_harness/thing.tscn`
- Copy in: `services/network_placement.gd` -> `<scratchpad>/np_harness/network_placement.gd`

- [ ] **Step 1: Create the harness project**

`project.godot`:
```
config_version=5
[application]
config/name="NPHarness"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.7")
[autoload]
NetworkPlacement="*res://network_placement.gd"
```

`main.tscn`:
```
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[node name="Main" type="Node3D"]
script = ExtResource("1")
[node name="World" type="Node3D" parent="."]
```

`thing.tscn`:
```
[gd_scene format=3]
[node name="Thing" type="Node3D"]
```

`main.gd`:
```gdscript
extends Node3D
const PORT := 45998
var is_server := false
var tag := ""
var log_accum := 0.0
func _ready():
	is_server = "--server" in OS.get_cmdline_user_args()
	tag = "SERVER" if is_server else "CLIENT"
	NetworkPlacement.set_world_root($World)
	var peer := ENetMultiplayerPeer.new()
	if is_server:
		peer.create_server(PORT); multiplayer.multiplayer_peer = peer
		multiplayer.peer_connected.connect(_on_peer)
	else:
		await get_tree().create_timer(1.0).timeout
		peer.create_client("127.0.0.1", PORT); multiplayer.multiplayer_peer = peer
	get_tree().create_timer(9.0).timeout.connect(func(): print(tag, " DONE"); get_tree().quit())
func _on_peer(id):
	# Spawn one item under World, then reparent it under World/Slot 1s later.
	# The client's 1s connect delay makes it a late joiner for drop-in.
	var sub = Node3D.new(); sub.name = "Slot"; $World.add_child(sub)
	var pid = NetworkPlacement.spawn("res://thing.tscn", NetworkPlacement.make_world_ref())
	print("SERVER spawned ", pid)
	await get_tree().create_timer(1.0).timeout
	NetworkPlacement.reparent_to(pid, NetworkPlacement.make_world_ref(^"Slot"))
	print("SERVER reparented ", pid, " under Slot")
func _process(delta):
	log_accum += delta
	if log_accum >= 0.75:
		log_accum = 0.0
		var n = NetworkPlacement.node_of(&"place_0")
		var where = n.get_parent().name if n else "MISSING"
		print("%s place_0 parent=%s" % [tag, where])
```

Note the harness client connects AFTER the server has already spawned+reparented in some runs — that exercises **drop-in** (the client should receive the snapshot and end up with `place_0` under `Slot`). The 1s client delay + 1s reparent delay means the client is a late joiner relative to the spawn.

- [ ] **Step 2: Copy the current service in and run both peers**

```bash
SP="<scratchpad>/np_harness"
cp services/network_placement.gd "$SP/network_placement.gd"
timeout 90 godot --headless --path "$SP" --import 2>&1 | grep -i error | head
godot --headless --path "$SP" -- --server > "$SP/server.log" 2>&1 &
godot --headless --path "$SP" -- --client > "$SP/client.log" 2>&1 &
wait
echo "=== SERVER ==="; grep -E "SERVER" "$SP/server.log"
echo "=== CLIENT ==="; grep -E "CLIENT" "$SP/client.log"
```

- [ ] **Step 3: Verify**

Expected: server logs `spawned place_0` then `reparented ... under Slot`; **client** logs progress from `parent=World` (or `MISSING` before it receives state) to `parent=Slot` and ends at `parent=Slot`. That proves the delta RPCs + drop-in snapshot reconstruct the tree on the client. If the client ends at `MISSING` or `parent=World`, replication/drop-in is broken — debug with superpowers:systematic-debugging before proceeding.

- [ ] **Step 4: Commit** (nothing new in the repo; the service is already committed — this task is validation only. If a fix was needed, commit it.)

```bash
git add services/network_placement.gd 2>/dev/null; git commit -m "NetworkPlacement: fixes from two-peer harness validation" 2>/dev/null || echo "no fixes needed"
```

---

## Phase B — Integration into the game

### Task 5: Register the autoload and set the world root

**Files:**
- Modify: `project.godot`
- Modify: `main/main.gd`

- [ ] **Step 1: Add the autoload**

In `project.godot` `[autoload]`, add after `EntityService`:
```
NetworkPlacement="*res://services/network_placement.gd"
```

- [ ] **Step 2: Point the world root at EntitySpace**

In `main/main.gd` `_ready()`, after `SpawnHandler.set_global_spawn_space($EntitySpace)`, add:
```gdscript
	NetworkPlacement.set_world_root($EntitySpace)
```

- [ ] **Step 3: Parse-check main.gd (autoload identifiers will still error under --script; confirm no NEW errors beyond those)**

Run: `godot --headless --check-only --script main/main.gd 2>&1 | grep -iE "SCRIPT ERROR" | sort -u`
Expected: only the pre-existing `Identifier not found: NetworkService/SpawnHandler/EntityService` lines (now possibly plus `NetworkPlacement`), no syntax errors.

- [ ] **Step 4: Commit**

```bash
git add project.godot main/main.gd
git commit -m "Register NetworkPlacement autoload and set world root

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 6: Spawn items through the service

**Files:**
- Modify: `tools/item_spawner.gd`
- Modify: `main/main.gd`

- [ ] **Step 1: Route item_spawner through NetworkPlacement**

Replace `spawn_item()` in `tools/item_spawner.gd`:
```gdscript
func spawn_item():
	if not multiplayer.is_server(): return

	var id := NetworkPlacement.spawn(item_scene.resource_path, NetworkPlacement.make_world_ref())
	var item := NetworkPlacement.node_of(id) as Item
	item.global_position = get_spawn_position()
	item.item_type = item_type
	item.init_type()

	return item
```

- [ ] **Step 2: Route the hand-camera spawn through the service**

In `main/main.gd`, replace `_spawn_scene_items()`:
```gdscript
func _spawn_scene_items():
	var id := NetworkPlacement.spawn(HAND_CAMERA_SCENE.resource_path, NetworkPlacement.make_world_ref())
	NetworkPlacement.node_of(id).global_position = Vector3(0, 0.7, -1)
```

- [ ] **Step 3: Remove the item MultiplayerSpawner from main.tscn**

Delete the `Spawner` node (the `entity_spawner.tscn` instance with `spawn_path = ../EntitySpace`) from `main/main.tscn`. Leave `PlayerSpawner` (players still use it).

- [ ] **Step 4: Two-peer playtest checkpoint (manual)**

Launch host + client. Spawn balls/torches (keys 1/2) and confirm they appear on **both** peers at the right place. Confirm the hand camera appears once on each. (No pickup yet.)

- [ ] **Step 5: Commit**

```bash
git add tools/item_spawner.gd main/main.gd main/main.tscn
git commit -m "Spawn items through NetworkPlacement instead of MultiplayerSpawner

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 7: Grab / drop / throw via reparent

**Files:**
- Modify: `items/slots/slot.gd`
- Modify: `actors/player.gd`
- Modify: `items/slots/slot.tscn` (remove the per-slot `EntitySpawner`)

- [ ] **Step 1: Add `id_of` to the service**

Append to `services/network_placement.gd`:
```gdscript
func id_of(node: Node) -> StringName:
	for id in _entries:
		if _entries[id]["node"] == node:
			return id
	return &""
```

- [ ] **Step 2: Reduce Slot to a hold-point + assignment, reparent-based**

Replace `add_to_slot`/`take_from_slot` bodies in `items/slots/slot.gd` so grabbing reparents the item under this slot's hold point via the service, and releasing reparents back to the world:
```gdscript
func _placement_id(item: Item) -> StringName:
	# The item may be authored (not yet managed) -> adopt it lazily on first move.
	var id := NetworkPlacement.id_of(item)
	if id == &"":
		id = NetworkPlacement.adopt(item, NetworkPlacement.make_world_ref())
	return id

func add_to_slot(body: Item):
	if not multiplayer.is_server(): return
	if assigned: return
	var id := _placement_id(body)
	var hand_ref := NetworkPlacement.make_world_ref(NetworkPlacement.world_root.get_path_to(hold_point))
	NetworkPlacement.reparent_to(id, hand_ref)
	body.mesh.set_layer_mask_value(12, false)
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.held = true
	assigned = body
	return assigned

func take_from_slot():
	if not multiplayer.is_server(): return
	if not assigned: return
	var id := NetworkPlacement.id_of(assigned)
	NetworkPlacement.reparent_to(id, NetworkPlacement.make_world_ref())
	assigned.held = false
	var removed = assigned
	assigned = null
	return removed
```

- [ ] **Step 3: Simplify player.gd grab/drop/throw (no move_to_space)**

Replace `grab`/`drop`/`throw` in `actors/player.gd`:
```gdscript
func grab(hand: Slot, item: Item):
	if item.held: return
	if hand.is_assigned():
		drop(hand)
	hand.add_to_slot(item)

func drop(hand: Slot):
	var item = hand.assigned
	if not item: return
	hand.take_from_slot()
	item.global_position = hand.global_position
	return item

func throw(hand: Slot):
	var item = drop(hand)
	if item:
		item.apply_impulse(throw_vector)
```

- [ ] **Step 4: Remove the per-slot EntitySpawner**

Delete the `EntitySpawner` node from `items/slots/slot.tscn`, and remove the `$EntitySpawner.spawn_path = ...` line from `slot.gd`'s `_ready()`.

- [ ] **Step 5: Parse-check the changed scripts**

Run: `for f in services/network_placement.gd items/slots/slot.gd; do godot --headless --check-only --script "$f" 2>&1 | grep -iE "error|SCRIPT" || echo "$f clean"; done`
Expected: `clean` for both (player.gd/slot.gd will show autoload-identifier errors only).

- [ ] **Step 6: Commit**

```bash
git add items/slots/slot.gd items/slots/slot.tscn actors/player.gd services/network_placement.gd
git commit -m "Grab/drop/throw via NetworkPlacement reparent; retire move_to_space

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 8: Simplify item.gd (persistent items)

**Files:**
- Modify: `items/scenes/item.gd`

- [ ] **Step 1: Drop the duplicate-adoption synchronizer guard**

Items are never duplicated now, so `init_synchronizer` no longer needs to adopt a copied synchronizer. Replace the loop-guard at the top of `init_synchronizer()`:
```gdscript
func init_synchronizer():
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "ItemSynchronizer"
```
(Keep the rest of the function — the replication_config setup and `add_child(synchronizer)` — unchanged.)

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script items/scenes/item.gd 2>&1 | grep -iE "error|SCRIPT" || echo clean`
Expected: `clean`.

- [ ] **Step 3: Commit**

```bash
git add items/scenes/item.gd
git commit -m "Simplify item synchronizer setup: items are persistent now

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

### Task 9: Two-peer acceptance playtest

- [ ] **Step 1: Host + client.** Spawn balls/torches; confirm identical world state.
- [ ] **Step 2: Pick up / drop / throw** an item on the host and on the client (client sends request → server validates). Confirm the item moves to the hand on **both** peers with no duplicate left in the world (the bug that started this).
- [ ] **Step 3: Held item follows the holder** as the player moves, on both peers.
- [ ] **Step 4: Authored-item adoption.** Before this run, hand-place a torch (`items/scenes/torch_item.tscn`) statically under `EntitySpace` in `main/main.tscn`. Confirm it appears on both peers (scene-baked, no placement state), then pick it up — this exercises lazy `adopt` on first move. Confirm no world duplicate remains on the client.
- [ ] **Step 5: Drop-in.** With an item already held, connect a **third** instance; confirm it sees the item in the hand, not on the floor.
- [ ] **Step 6: Device item.** Pick up the hand camera; confirm its feed still works and the display still resolves it (device identity survives, now trivially, since the node is persistent).
- [ ] **Step 7:** If all pass, the branch is ready for review. If anything fails, capture both consoles and debug with superpowers:systematic-debugging.

---

## Self-review notes

- **Spec coverage:** identity/refs (T1), spawn/reparent/despawn apply (T2), server API + deltas + drop-in snapshot + topological order (T3), harness validation of replication+drop-in (T4), autoload + world root (T5), item spawn migration (T6), grab/drop/throw reparent + lazy adoption via `adopt` on first move (T7), item simplification (T8), acceptance incl. drop-in + moving parent + device item (T9). Ships/rooms nesting intentionally deferred (spec §Scope) — the reference model (T1 `make_managed_ref`) already supports it.
- **Ambiguity pinned:** spawned nodes are named by id (`node.name = str(id)`) so paths are deterministic across peers (needed for adopt/sub_path resolution). `id_of` is linear scan — fine at current item counts; revisit with a reverse map if item counts grow.
- **Known follow-ups (out of scope here):** despawn cascade for managed children (spec §Risks); reverse `node -> id` map for `id_of`; a marker group for non-`Item` placeables (ships scope).
