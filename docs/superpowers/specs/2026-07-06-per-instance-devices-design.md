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
  - If blank → the server generates a unique id from a **monotonic counter** owned by the
    spawning authority (not `DeviceNetwork.get_next_identifier()`, whose dict-length basis is
    not stable across leave/rejoin). (Many identical dynamic items.)
- The resolved value replicates to clients, so every peer's local-to-scene device joins the
  `DeviceNetwork` under the same id.
- It is a plain property on the item, so `duplicate()` carries it through a transfer; the
  rebuilt item rejoins the network under the same id.

This reuses existing wiring: `NetworkedDisplayUnit` already listens to `device_joined`, so
when a grabbed camera is destroyed and rebuilt, its device rejoins under the same id,
`device_joined` fires, and the display re-resolves it (one-frame flicker at worst). This only
works because the id is stable — which is exactly what this scheme guarantees.

### 3. Where the "resolve id + join network" logic lives — option (a)

On the `Item` base, guarded by `if item_type is DeviceItem`. Chosen for least churn now.
Trade-off accepted: the base class carries a small amount of device-aware code. If more
device types accumulate, revisit extracting a dedicated `DeviceCarrier` child node (option b).

## Data flow (grab a hand-camera being viewed on a display)

1. Server: player grabs camera → `SpawnHandler.move_to_space` duplicates the item (carrying
   `device_identifier`), frees the original.
2. Original freed → its device leaves the network → `device_left`.
3. Duplicate enters the slot's spawn space → `_ready` → local-to-scene device joins under the
   carried `device_identifier` → `device_joined`.
4. `MultiplayerSpawner` replicates the despawn+spawn to clients, which instantiate fresh
   scenes; their local-to-scene devices join under the replicated `device_identifier`.
5. `NetworkedDisplayUnit.update_device` (bound to `device_joined`) re-resolves the feed.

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
