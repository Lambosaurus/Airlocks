# NodeManager

Server-authoritative manager for **where managed nodes live in the scene tree**.
It owns a registry of managed nodes and replicates the four structural operations
— **spawn, adopt, reparent, despawn** — to every peer. Only *hierarchy* is managed
here; continuous state (an item's position/rotation) rides each node's own
`MultiplayerSynchronizer`, not this service.

`NodeManager` is an autoload (`res://services/node_manager/node_manager.gd`),
registered as the global `NodeManager`. It is written dependency-free so it can run
in a standalone test harness.

## Files

| File | Role |
|------|------|
| `node_manager.gd` | The service: registry, server API, batched/compact replication, join snapshot. |
| `node_placement.gd` | `NodePlacement` — one registry row (server-side record of a managed node). |
| `placement_source.gd` | `PlacementSource` — *how* a node came to exist (spawned vs adopted). |
| `placement_ref.gd` | `PlacementRef` — *where* a node hangs (which parent). |

The three data classes compose like this: the registry is `_entries: id → NodePlacement`,
and each `NodePlacement` bundles a `PlacementSource` (*what this node is / how to
recreate it*) with a `PlacementRef` (*where it currently lives*).

## Data model

### `NodePlacement` — one row in the registry (server-side, per managed node)

| Field | Holds | Used for |
|---|---|---|
| `id: StringName` | Stable managed id, `"entity_N"` | Key in `_entries`; set as the node's `name` so paths line up across peers; referenced by reparent/despawn and as a parent `anchor`. On the wire it's just the integer `N`. |
| `node: Node` | The live node in the tree | The payoff of the registry — powers `node_of(id)`, `id_of(node)`, reparent, and free. **Server-only, never serialized** (each peer rebuilds its own node from `source`). |
| `source: PlacementSource` | How the node came to exist | Lets a joining peer **recreate** it when applying a snapshot. |
| `parent_ref: PlacementRef` | Where it currently hangs | Updated on every reparent; feeds snapshot building and tells a peer where to place the node. |

So `source` = *identity/origin*, `parent_ref` = *current location* — together, everything
needed to reconstruct the node on another peer.

### `PlacementSource` — how a node came to exist

Discriminated by `kind` (`SPAWN` or `ADOPT`):

| Field | Holds | Used for |
|---|---|---|
| `kind: StringName` | `SPAWN` or `ADOPT` | Decides which fields below matter and how a peer *materializes* the node. |
| `scene_path: String` | (SPAWN) `res://…tscn` | `load()` + `instantiate()` on each peer to create the node. |
| `adopt_path: NodePath` | (ADOPT) path from world root | For nodes **already authored in the scene** on every peer — found by path instead of instantiated. |
| `spawn_data: Dictionary` | (SPAWN) `property → value` | Applied to the fresh node *before* it enters the tree (e.g. `_item_type_path`). Spawn-once data that would otherwise ride the continuous synchronizer. |

Constructors: `PlacementSource.spawn(scene_path, spawn_data)`, `PlacementSource.adopt(adopt_path)`.

### `PlacementRef` — which parent a node hangs under

| Field | Holds | Used for |
|---|---|---|
| `anchor: StringName` | `WORLD`, or another managed `id` | The base parent: the world root, or *another managed node* (so nodes can nest under managed anchors). |
| `sub_path: NodePath` | Optional descent from the anchor | Points at a specific child under the anchor — e.g. a slot's hold-point. |

`_resolve_parent()` turns a ref into a concrete `Node`: pick the base (`world_root`
or the anchor entry's node), then descend `sub_path` if present. Examples: a dropped
item is `anchor=WORLD, sub_path=""`; an item in a slot is `anchor=WORLD, sub_path=".../Slot/Hold"`.

## Server API (server only)

`spawn(scene_path, parent_ref, spawn_data={})`, `adopt(node, parent_ref)`,
`reparent_to(id, new_parent_ref)`, `despawn(id)`, plus `ensure_id(node)` (adopt-on-demand).
Each **applies locally immediately** (so the server has the node right away), then
**enqueues** the op for replication. Helpers `get_world_ref(sub_path)` /
`get_managed_ref(anchor_id, sub_path)` build refs; `node_of`/`id_of` cross-reference.

## Replication — batched + compact

The reason this service does its own wire encoding rather than a fat RPC per op:

- **Batching.** Ops issued in a frame are coalesced by `call_deferred` into **one**
  reliable RPC (`_remote_ops`) at frame end. A flood of per-item spawns otherwise
  saturates ENet's reliable channel by *packet count*, which starves the unreliable
  position sync (measured: throttle collapse and visible jitter). One packet/frame
  instead of one-per-spawn is the primary fix.
- **Compact codec.** A batch on the wire is `[string_table, ops]`:
  - `string_table` — every distinct string the ops need (scene paths, sub-paths,
    spawn-data keys/values) interned once; ops reference it by integer index (a
    "sid"). So 500 spawns of the same scene carry the path text once.
  - `ops` — positional arrays. Element 0 is the `Op` enum, which doubles as the wire
    op code. Ids travel as their integer (the `entity_` prefix is stripped/rebuilt).
    Parent = `[kind, anchor_int, sub_sid]`; spawn_data = flat `[k_sid, v_sid, …]`.
  - `string_index` is the encode-side reverse map (`string → index`) used to dedupe
    while building the table; the decoder only needs the table.

  This is ~88 B/op vs ~324 B for the old dict-per-op form.

## Join (drop-in snapshot)

When a peer connects it's queued in `_pending_joiners` and served at the next flush.
The snapshot is the whole registry encoded with the **same** codec, in topological
order (parent before child), applied on the joiner in frame-sized chunks
(`SNAPSHOT_CHUNK`) to avoid a load stall. Two ordering hazards are handled so an op
is delivered to a joiner *either* in its snapshot *or* as a live delta, never both or
neither:

- The snapshot is captured **at flush time** (after the frame's ops), and joiners are
  **excluded** from that flush's live broadcast — the ops are already in their snapshot.
- A client **buffers** live `_remote_ops` in `_deferred_ops` while `not is_loaded`,
  draining them in order once the chunked snapshot finishes — so a live op never
  references a node the snapshot hasn't spawned yet.

`is_loaded` / the `loaded` signal fire once initial state is in place (immediately on
the server, after the first snapshot on a client). `peer_loaded(peer_id)` fires
server-side once a given peer is ready, used to gate per-peer work (e.g. spawning that
peer's player).

## Diagnostics

`res://tools/net_monitor.gd` (enabled via `NET_DEBUG` in `main.gd`) logs per-second
item count, spawn rate, and ENet rtt/loss/throttle per peer — the tool used to confirm
the packet-count bottleneck above.
