# Per-instance Devices Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give each device-carrying item its own `Device` instance and feed, with a network identifier that is server-resolved, replicated, and stable across the duplicate+rebuild transfer lifecycle.

**Architecture:** Two independent mechanisms. (1) `resource_local_to_scene` on the embedded device sub-resources makes device state per-instance. (2) A replicated `device_identifier` node property on the item, resolved once on the server (authored-name-wins, else a monotonic counter) and mirrored into the item's `Device`, which joins the shared global `DeviceNetwork` via the `Device` resource's existing auto-join setters.

**Tech Stack:** Godot 4.7, GDScript, `MultiplayerSpawner`/`MultiplayerSynchronizer`, Resource sub-resources.

---

## Testing note

This project has no unit-test framework. "Tests" here are:
- **Parse-checks:** `godot --headless --check-only --script <file>` (exit 0 = pass).
- **Headless behavior scripts:** small `extends SceneTree` scripts that `instantiate()` scenes **without adding them to the tree** (adding to the tree triggers the Steam autoload, which does not exit cleanly headless). Instantiation alone still runs `resource_local_to_scene` setup, which is what we need to verify.
- **Manual two-peer playtest:** the final acceptance gate for multiplayer behavior. Steps are explicit.

Scratchpad for throwaway scripts: `C:/Users/hoppe/AppData/Local/Temp/claude/C--Users-hoppe-OneDrive-Documents-airlocks/2a95c645-b675-484e-8250-26553fc7d248/scratchpad`

---

## File structure

- **Modify** `items/scenes/item.gd` — fix `item_type` to retain the assigned instance; add replicated `device_identifier`; add device resolve/join/leave logic guarded to `DeviceItem`.
- **Modify** `devices/video_device.gd` — stop creating an orphaned `SubViewport` in `_init()`.
- **Modify** `services/device_network.gd` — add a monotonic `generate_identifier()`.
- **Modify** `items/scenes/hand_camera.tscn` — mark embedded `DeviceItem` + `VideoDevice` sub-resources `resource_local_to_scene = true`.
- **Modify** `devices/camera_object.tscn` / `devices/camera_object.gd` — the static camera keeps working under the self-join model (author a stable name).
- **Modify** `main/main.gd` — drop the manual `router.add_device(...)` wiring now that devices self-join; keep display-unit selection.
- **Delete** `items/resources/camera.tres` — dead.
- **Modify** `.gitignore` — ignore Godot `.tmp` scene autosaves.

---

## Task 1: Verify load-bearing Godot behaviors (spike)

De-risk three assumptions before changing anything. If any result differs from "Expected", STOP and report — later tasks depend on these.

**Files:**
- Test (throwaway): `<scratchpad>/spike.gd`

- [ ] **Step 1: Write the spike script**

```gdscript
extends SceneTree
func _init():
	var scene := load("res://items/scenes/hand_camera.tscn") as PackedScene

	# (a) Embedded sub-resource has a non-empty, loadable resource_path
	var a = scene.instantiate()
	var it = a.item_type
	print("A item_type = ", it, " path='", (it.resource_path if it else "NULL"), "'")

	# (b) local_to_scene (once enabled) yields distinct device instances.
	#     Before enabling the flag this prints "SAME" (shared) - that is the bug.
	var b = scene.instantiate()
	var dev_a = a.item_type.device if a.item_type else null
	var dev_b = b.item_type.device if b.item_type else null
	print("B dev_a=", dev_a, " dev_b=", dev_b, " -> ", ("DISTINCT" if dev_a != dev_b else "SAME"))

	# (c) node.duplicate() and its resource sharing (transfer path uses duplicate())
	var c = a.duplicate()
	print("C dup item_type.device == orig? ", (c.item_type.device == dev_a) if c.item_type else "no item_type")

	a.free(); b.free(); c.free()
	quit()
```

- [ ] **Step 2: Run it**

Run: `timeout 60 godot --headless --script "<scratchpad>/spike.gd" 2>&1 | grep -E "^[ABC] " `
Expected now (pre-change): `A` prints a non-empty `res://items/scenes/hand_camera.tscn::...` path; `B` prints `SAME` (confirms the sharing bug); `C` prints `true`.

- [ ] **Step 3: Record results** in the plan file under this task (edit the "Expected" line to "Observed: ..."). No commit (throwaway script stays in scratchpad).

If `A` prints `NULL`, the `item_type`/`_item_type_path` reload assumption is wrong — Task 2's approach must be revisited before continuing.

---

## Task 2: Retain the assigned `item_type` instance

Today `item_type`'s getter returns `_item_type`, which is only ever set by re-`load()`ing `_item_type_path`. That hands back the shared template, defeating local-to-scene. Fix the setter to keep the assigned instance, and only load from the path when no instance is present (i.e. on a client receiving a runtime-assigned type).

**Files:**
- Modify: `items/scenes/item.gd:7-18`

- [ ] **Step 1: Replace the item_type / _item_type_path properties**

Replace lines 7-18 (the `item_type` and `_item_type_path` exported properties and the `_item_type` var) with:

```gdscript
@export var item_type: ItemType: # Property getter/setter
	set(value):
		_item_type = value
		if value: _item_type_path = value.resource_path
	get():
		return _item_type
@export var _item_type_path: String: # Store resource path for synchronizer
	set(value):
		_item_type_path = value
		# Load from the path only when it names a different resource than we
		# already hold. Scene-embedded / local-to-scene types have an empty
		# path and are set directly above; runtime-assigned shared types
		# (e.g. spawners) must still override on clients.
		if value and (not _item_type or _item_type.resource_path != value):
			_item_type = load(value)

var _item_type: ItemType # private item variable to detach resource name sync
```

> Note: the original plan used `if value and not _item_type`, which blocked *all*
> runtime item-type changes from replicating to clients (a client's scene-baked type is
> always non-null). Code review caught this; the path-difference compare above is the
> shipped version.

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script items/scenes/item.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 3: Behavior-check that a scene-set type still resolves**

Write `<scratchpad>/type_check.gd`:

```gdscript
extends SceneTree
func _init():
	# item.tscn sets item_type = ball.tres in the scene; getter must return it.
	var i = load("res://items/scenes/item.tscn").instantiate()
	print("item_type = ", i.item_type)
	i.free()
	quit()
```

Run: `timeout 60 godot --headless --script "<scratchpad>/type_check.gd" 2>&1 | grep -iE "item_type|error"`
Expected: prints the `ball.tres`-backed `ItemType` (non-null), no errors.

- [ ] **Step 4: Commit**

```bash
git add items/scenes/item.gd
git commit -m "Retain assigned item_type instance instead of reloading from path

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 3: Make embedded device sub-resources local-to-scene

**Files:**
- Modify: `items/scenes/hand_camera.tscn:8-15`

- [ ] **Step 1: Add the local-to-scene flag to both sub-resources**

Edit the two `[sub_resource]` blocks so each carries `resource_local_to_scene = true`:

```
[sub_resource type="Resource" id="Resource_75xne"]
resource_local_to_scene = true
script = ExtResource("2_k0n5c")
metadata/_custom_type_script = "uid://dvb80nrm6ndyh"

[sub_resource type="Resource" id="Resource_hi2yc"]
resource_local_to_scene = true
script = ExtResource("3_s4cxh")
device = SubResource("Resource_75xne")
metadata/_custom_type_script = "uid://bolpnnfgxy16k"
```

- [ ] **Step 2: Re-run the spike to confirm the sharing bug is gone**

Run: `timeout 60 godot --headless --script "<scratchpad>/spike.gd" 2>&1 | grep -E "^B "`
Expected: now prints `DISTINCT` (two `hand_camera` instances have their own `VideoDevice`).

- [ ] **Step 3: Commit**

```bash
git add items/scenes/hand_camera.tscn
git commit -m "Make hand_camera device sub-resources local to scene

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 4: Monotonic identifier generator on DeviceNetwork

`get_next_identifier()` derives from dict length, which is not stable across leave/rejoin. Add a counter-based generator for server-side auto ids.

**Files:**
- Modify: `services/device_network.gd:9-10`

- [ ] **Step 1: Add the generator and route `get_next_identifier` through it**

Replace `get_next_identifier` with the generator plus a delegating shim (so `join`'s default
arg and the generated ids share one counter and namespace — the old dict-length value could
collide with generated ids):

```gdscript
var _next_generated_id: int = 0

# Monotonic, stable across leave/rejoin. Server-only caller.
func generate_identifier() -> StringName:
	var id := &"device_" + str(_next_generated_id)
	_next_generated_id += 1
	return id

# Kept for join()'s default arg. Delegates so both paths share one counter and
# namespace (the old len()-based value could collide with generate_identifier).
func get_next_identifier():
	return generate_identifier()
```

> Note: the original plan left the old `len()`-based `get_next_identifier` in place; code
> review flagged the shared-namespace collision, so the shipped version delegates as above.

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script services/device_network.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 3: Commit**

```bash
git add services/device_network.gd
git commit -m "Add monotonic identifier generator to DeviceNetwork

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 5: Clean up VideoDevice._init orphaned SubViewport

The feed is always assigned externally by the owning scene; the `_init` SubViewport is orphaned immediately.

**Files:**
- Modify: `devices/video_device.gd`

- [ ] **Step 1: Replace the file body**

```gdscript
class_name VideoDevice
extends Device

# Feed is assigned by the owning scene (e.g. hand_camera.gd / camera_object.gd).
var feed: SubViewport
```

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script devices/video_device.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 3: Commit**

```bash
git add devices/video_device.gd
git commit -m "Stop creating orphaned SubViewport in VideoDevice._init

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 6: Item device identity — resolve, replicate, join, leave

Add the replicated `device_identifier` and the guarded device logic to `item.gd`. Uses the shared global network (same cached resource `DeviceRouter` and the display unit already use), and the `Device` resource's existing auto-join setters.

**Files:**
- Modify: `items/scenes/item.gd` (add constant, property, helpers; extend `init_synchronizer` and `_ready`; no `_exit_tree` — see Step 6)

- [ ] **Step 1: Add the global network constant near the top of the script (after `extends RigidBody3D`)**

```gdscript
const GLOBAL_NETWORK := preload("res://devices/resources/global_network.tres")
```

- [ ] **Step 2: Add the replicated property**

Directly after the `activated` export (currently `item.gd:29`) add:

```gdscript
# Replicated so every peer's device joins the network under the same id.
# Resolved once on the server (authored name wins, else a generated id).
@export var device_identifier: StringName:
	set(value):
		device_identifier = value
		_apply_device_identifier()
```

- [ ] **Step 3: Add `device_identifier` to the replication config**

In `init_synchronizer()`, alongside the other `add_property` calls, add:

```gdscript
	replication_config.add_property(^":device_identifier")
```

- [ ] **Step 4: Add the helper methods (place near `init_type`)**

```gdscript
func _is_device_item() -> bool:
	return item_type is DeviceItem and item_type.device != null

func _resolve_device_identifier() -> StringName:
	var authored: StringName = item_type.device.identifier
	if not String(authored).is_empty():
		return authored
	return GLOBAL_NETWORK.generate_identifier()

func _apply_device_identifier():
	if not _is_device_item(): return
	var dev: Device = item_type.device
	if dev.network != GLOBAL_NETWORK:
		dev.network = GLOBAL_NETWORK
	# Guard against re-joining under the same id. device_identifier is synced
	# continuously, so its setter fires every tick on clients; without this the
	# Device would leave+rejoin (and spam device_left/device_joined) every tick.
	if not String(device_identifier).is_empty() and dev.identifier != device_identifier:
		dev.identifier = device_identifier
```

> Note: the trailing idempotency guard (`dev.identifier != device_identifier`) was added in
> code review — without it, continuous sync churned the network every tick.

- [ ] **Step 5: Drive resolution from `_ready` (extend the existing `_ready`)**

Change `_ready()` from:

```gdscript
func _ready():
	init_type()
	init_synchronizer()
```

to:

```gdscript
func _ready():
	init_type()
	init_synchronizer()
	if _is_device_item():
		if multiplayer.is_server() and String(device_identifier).is_empty():
			# Setting the property runs _apply_device_identifier() via its setter
			# and replicates to clients.
			device_identifier = _resolve_device_identifier()
		else:
			# Client, or an id already present: ensure the device is joined.
			_apply_device_identifier()
```

- [ ] **Step 6: Do NOT add an `_exit_tree` network-leave**

The original plan added an `_exit_tree` that left the network. Code review (with a spike)
showed that `node.duplicate()` in the transfer path makes the duplicate **share** the
original's `Device` resource, so a freed original leaving the network erases the live
duplicate's registration. Registry entries are ref-counted and reused by id, so no
exit-leave is needed. Add this comment instead of an `_exit_tree` method:

```gdscript
# NOTE: intentionally no _exit_tree leave. Transfers (SpawnHandler.move_to_space)
# duplicate the item, and the duplicate SHARES this item's Device resource. A
# freed original leaving the network would erase the registration the live
# duplicate is still using. Entries are ref-counted and reused by id on rejoin.
```

- [ ] **Step 7: Parse-check**

Run: `godot --headless --check-only --script items/scenes/item.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 8: Commit**

```bash
git add items/scenes/item.gd
git commit -m "Resolve, replicate, and join device identifier on device items

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 7: Author a stable name for the static camera; align camera_object

The placed `CameraDevice` is a single, individually-named device — give it a stable authored name so it uses the "authored wins" branch. `camera_object` is a `Node3D` (not an `Item`), so it must join the network itself.

**Files:**
- Read first: `devices/camera_object.gd`, `devices/camera_object.tscn`
- Modify: `devices/camera_object.gd`

- [ ] **Step 1: Update camera_object.gd to author a name and self-join**

`camera_object.gd` currently creates/ensures a `VideoDevice` and assigns `device.feed = $SubViewport`. Extend `_ready()` so the device has a stable identifier and joins the shared network:

```gdscript
extends Node3D

const GLOBAL_NETWORK := preload("res://devices/resources/global_network.tres")

@export var device: VideoDevice
@export var device_name: StringName = &"wall_cam"

func _ready():
	if not device: device = VideoDevice.new()
	device.feed = $SubViewport
	device.network = GLOBAL_NETWORK
	device.identifier = device_name  # auto-joins via Device setter
```

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script devices/camera_object.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 3: Commit**

```bash
git add devices/camera_object.gd
git commit -m "Give static camera a stable name and self-join the network

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 8: Remove redundant manual device wiring from main.gd

Devices now self-join, so `router.add_device(...)` for the hand camera and the static camera is redundant and, for the hand camera, wrong (it pushed the shared template device). Keep the display-unit → network connection and the initial selection.

**Files:**
- Modify: `main/main.gd:19-23`

- [ ] **Step 1: Simplify `_configure_test_devices`**

Replace:

```gdscript
func _configure_test_devices():
	display_unit.connect_to_network(router.network)
	router.add_device($EntitySpace/HandCamera.item_type.device)
	router.add_device($CameraDevice.device)
	display_unit.current_device_identifier = 'hand_cam'
```

with:

```gdscript
func _configure_test_devices():
	# Devices self-join the shared network on spawn; just wire the display up.
	display_unit.connect_to_network(router.network)
	display_unit.current_device_identifier = &"wall_cam"
```

Note: the hand camera's authored name is currently blank, so it receives a generated id (`device_0`, ...). Selecting it by a fixed name isn't meaningful until it's authored; `wall_cam` (Task 7) is the stable, selectable one. If you want the hand camera selectable by name, set an authored `identifier` on its embedded `VideoDevice` sub-resource in `hand_camera.tscn` and select that instead.

- [ ] **Step 2: Parse-check**

Run: `godot --headless --check-only --script main/main.gd 2>&1 | grep -iE "error|SCRIPT" ; echo done`
Expected: no error lines, prints `done`.

- [ ] **Step 3: Commit**

```bash
git add main/main.gd
git commit -m "Drop redundant manual device wiring; devices self-join

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 9: Delete dead camera.tres and ignore Godot .tmp autosaves

**Files:**
- Delete: `items/resources/camera.tres`
- Modify: `.gitignore`

- [ ] **Step 1: Confirm nothing references it (besides stale .tmp autosaves)**

Run: `grep -rn "dky6dep555pee\|resources/camera.tres" --include=*.tscn --include=*.gd --include=*.tres .`
Expected: no matches in tracked `.tscn`/`.gd`/`.tres` files.

- [ ] **Step 2: Delete the file**

```bash
git rm items/resources/camera.tres
```

- [ ] **Step 3: Add .tmp autosaves to .gitignore**

Append to `.gitignore`:

```
# Godot editor scene autosave/backup files
*.tscn*.tmp
```

- [ ] **Step 4: Commit**

```bash
git add .gitignore
git commit -m "Delete dead camera.tres and ignore Godot .tmp autosaves

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 10: Manual two-peer acceptance playtest

Headless scripts can't validate live replication (Steam autoload). This is the acceptance gate.

- [ ] **Step 1: Launch a host and a client** (two instances; one hosts, one joins) via the main menu.

- [ ] **Step 2: Independent feeds.** Spawn/have two cameras active. Confirm each display/camera shows its **own** feed — no two cameras sharing one render target. (Pre-change, they shared one.)

- [ ] **Step 3: Stable id across transfer.** View the static `wall_cam` on the display. Grab and drop the hand camera near it. Confirm the display keeps resolving its device (no permanent black screen); at most a one-frame flicker as the device rejoins.

- [ ] **Step 4: Non-device items unaffected.** Grab/throw a ball and a torch. Confirm position/held/activated still sync between peers and nothing errors in the console about `device_identifier`.

- [ ] **Step 5: No synchronizer errors.** Watch both consoles during grabs for `MultiplayerSynchronizer` path/replication errors. Expected: none.

- [ ] **Step 6: If all pass, the branch is ready for review/merge.** If anything fails, capture the console output and debug with superpowers:systematic-debugging before claiming completion.

---

## Self-review notes

- **Spec coverage:** local-to-scene (T3), delete camera.tres + gitignore .tmp (T9), replicated server-resolved identifier with authored-wins/counter (T4, T6), survive transfer via property copy + shared-device registration with no `_exit_tree` leave (T6), VideoDevice._init cleanup (T5), option (a) placement on `Item` guarded by `DeviceItem` (T6). Added T2 (item_type instance retention) — a prerequisite the spec implied but didn't state. Added T1 spike to de-risk Godot behaviors.
- **Post-review corrections (folded in above):** `_item_type_path` reloads on path *difference* not just emptiness (T2); `get_next_identifier` delegates to `generate_identifier` (T4); `_apply_device_identifier` guards against same-id rejoin (T6 Step 4); no `_exit_tree` leave because transfers share the `Device` (T6 Step 6).
- **Ambiguity resolved:** the monotonic counter lives on `DeviceNetwork` (`generate_identifier`), server-only caller.
- **Known limitation (documented, in scope to accept):** runtime-assigned *device* item types (a `DeviceItem` set by a spawner rather than embedded in a scene) would need re-application of `device_identifier` after `_item_type_path` loads on the client. No such item exists today (device items are scene-embedded); revisit if one is added.
