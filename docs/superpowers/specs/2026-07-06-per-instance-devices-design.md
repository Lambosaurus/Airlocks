# Per-instance devices design

## Problem

`ItemType` is a shared, immutable template (mesh, mass, shape) — correct as shared.
`DeviceItem extends ItemType` adds a `device: Device`, but a `Device` is *per-instance
runtime state*: its feed (`SubViewport`), its network membership, and its identifier.

Because items load their type via `load(path)` (which returns Godot's cached, shared
resource) and because embedded sub-resources are shared by reference across all instances
of a scene, every camera item currently shares **one** `VideoDevice`, **one** feed, and
**one** identifier. Spawn two cameras and they fight over the same device and render target.

Secondary smell: `VideoDevice._init()` creates a `SubViewport` that is immediately orphaned,
since `camera_object.gd` / `hand_camera.gd` overwrite `.feed` right after.

## Constraints

- Not all items have devices — `DeviceItem` is the "this item kind has a device" marker,
  and plain `ItemType` items must be unaffected. (Keep the `DeviceItem` subclass.)
- Multiplayer: a device's identifier must be identical on server and all clients.
- Transfer lifecycle: `SpawnHandler.move_to_space()` destroys and rebuilds an item on every
  grab/drop (`duplicate()` + `queue_free()`). A device's identity must survive that so a
  `NetworkedDisplayUnit` pointing at it keeps working.
- Must support **both**: a small set of individually-named devices (e.g. `"wall_cam"`),
  and many identical device-items spawned dynamically.

## Approach

Two independent pieces: **per-instance state** (local-to-scene) and **stable identity**
(replicated, server-resolved).

### 1. Per-instance state via `resource_local_to_scene`

Mark the embedded device sub-resources in the device-carrying scenes
(`hand_camera.tscn`, `camera_object.tscn`) `resource_local_to_scene = true`. Godot then
hands each scene instance its own unique copy of the `DeviceItem` + `VideoDevice`, so feed
and device state are per-instance automatically. No factory / `build_device()` code needed.

Delete the now-dead `items/resources/camera.tres` (nothing references it; only stale
`.tscn*.tmp` editor autosaves do). Ensure `*.tmp` is gitignored.

Clean up `VideoDevice._init()` so it no longer creates an orphaned `SubViewport` — the feed
is always assigned externally by the owning scene.

### 2. Stable identity via a replicated, server-resolved `device_identifier`

The identifier moves out of the shared resource and becomes replicated item state.

- Add a synced `device_identifier: StringName` to the device-carrying item, included in the
  item's `SceneReplicationConfig` alongside `held` / `activated`.
- **Resolution rule (server, at first spawn):**
  - If the embedded device resource has an authored, non-empty name → use it verbatim.
    (Small known set; author guarantees uniqueness.)
  - If blank → the server generates a unique id from a **monotonic counter** on
    `DeviceNetwork` (`generate_identifier()`, server-only caller). The legacy
    `get_next_identifier()` delegates to it so both share one counter and namespace (its
    old dict-length basis was not stable across leave/rejoin and could collide). (Many
    identical dynamic items.)
- The resolved value replicates to clients, so every peer's local-to-scene device joins the
  `DeviceNetwork` under the same id.
- It is a plain property on the item, so `duplicate()` carries it through a transfer.
- Applying the id is **idempotent**: `_apply_device_identifier()` only reassigns
  `Device.identifier` when it actually changes. `device_identifier` is synced continuously,
  so its setter fires every tick on clients — without the guard the device would leave+rejoin
  (and spam `device_left`/`device_joined`) every tick.

**Transfer subtlety (shared Device).** `SpawnHandler.move_to_space` duplicates the item, and
`node.duplicate()` makes the duplicate **share** the original's `Device` resource (verified).
So the item deliberately does **not** leave the network on `_exit_tree`: the freed original
would erase the registration the live duplicate is still using. Registry entries are
ref-counted (the `DeviceNetwork` dictionary keeps the `Device` alive) and reused by id, so no
exit-leave is needed. On clients a transfer is a fresh despawn+respawn, and the fresh
instance's device (blank id) rejoins under the replicated id, replacing any stale entry.

This reuses existing wiring: `NetworkedDisplayUnit` listens to `device_joined`, so a client's
rebuilt camera fires `device_joined` under the same id and the display re-resolves the feed
(one-frame flicker at worst). This works only because the id is stable — which is exactly
what this scheme guarantees.

### 3. Where the "resolve id + join network" logic lives — option (a)

On the `Item` base, guarded by `if item_type is DeviceItem`. Chosen for least churn now.
Trade-off accepted: the base class carries a small amount of device-aware code. If more
device types accumulate, revisit extracting a dedicated `DeviceCarrier` child node (option b).

## Data flow (grab a hand-camera being viewed on a display)

1. Server: player grabs camera → `SpawnHandler.move_to_space` duplicates the item (carrying
   `device_identifier`), frees the original. The duplicate **shares** the original's `Device`.
2. Duplicate enters the slot's spawn space → `_ready` → `_apply_device_identifier()` sees the
   shared device already registered under the same id (idempotent guard) → no-op. The freed
   original does **not** leave (no `_exit_tree` leave), so the registration is preserved.
3. `MultiplayerSpawner` replicates the despawn+spawn to clients, which instantiate fresh
   scenes with their own local-to-scene devices (blank id); those rejoin under the replicated
   `device_identifier`, replacing the stale entry → `device_joined`.
4. `NetworkedDisplayUnit.update_device` (bound to `device_joined`) re-resolves the feed on
   clients.

## Out of scope

- Reworking the `SpawnHandler` duplicate+rebuild transfer model (validated as correct for the
  per-space `MultiplayerSpawner` design).
- Device types beyond `VideoDevice`.
- Display-unit selection UX (menus / discovery) — it keeps selecting by identifier.

## Testing / verification

- Headless parse-check all touched scripts.
- Two-peer playtest: spawn two cameras → confirm independent feeds (no shared render target);
  view one on a display, grab/drop it → confirm the feed re-resolves and `device_identifier`
  stays stable; confirm a plain (non-device) item is unaffected.
