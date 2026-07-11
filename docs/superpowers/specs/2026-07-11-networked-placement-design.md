# Networked placement service design

## Problem

Godot's high-level multiplayer (`MultiplayerSpawner` + `MultiplayerSynchronizer`) does not
replicate **reparenting**: moving a networked node between spawn-paths emits a despawn but no
respawn (godot#88729), and reparenting a node that carries a `MultiplayerSynchronizer` can
break its replication on non-authority peers (godot#86501). The current item system works
around this with a `duplicate + free` transfer, which:

- Duplicates node identity (drove the synchronizer-doubling and shared-`Device` bugs already
  fixed on `refactor/per-instance-devices`).
- Only works for spawner-managed nodes, so statically-placed items don't despawn-replicate.
- Cannot express "an item that is a real child of a moving structure" (a torch on a table
  inside a ship that moves through space).

The game needs true tree-reparenting: items that become real children of holders and of
moving structures, inheriting their parent's transform for free, and that stay correct for
players who **join mid-session (drop-in)**.

## Validated foundation (spike)

A standalone two-peer headless spike (`scratchpad/reparent_spike`) confirmed the make-or-break
assumption: a **coordinated, identical reparent on every peer** (via a `call_local` RPC)
**preserves `MultiplayerSynchronizer` replication** — the client's replicated position kept
tracking the server straight through the reparent. Issue #86501 bites when only the authority
reparents (paths diverge); it does not bite when all peers reparent in lockstep. The design
rests on this.

## Constraints / decisions

- **True tree-reparenting** (not transform-following) — items inherit a moving parent's
  transform by being real children.
- **Drop-in mid-session** — current placement is reconcilable *state*, not a one-shot event.
- **Server-authoritative** — clients send *requests*; the server validates and performs.
- **Structure vs state seam** — the service owns *structure* (parent, identity); each node's
  `MultiplayerSynchronizer` owns *position/continuous state*. The service stores **no
  transform**.

## Approach: a `NetworkPlacement` autoload that owns structure

Replaces `MultiplayerSpawner` for movable nodes. It owns a registry of managed nodes and
replicates only structural changes (spawn, reparent, despawn). Continuous state stays on each
node's existing synchronizer.

### 1. Identity & references

Registry entry per managed node:

```
id          : StringName     # server-assigned, monotonic (DeviceNetwork-style)
source      : { kind: "spawn", scene_path } | { kind: "adopt", adopt_path }
parent_ref  : { anchor, sub_path }
```

No transform field — see §5.

`parent_ref` resolves as `base = (anchor == WORLD ? world_root : registry[anchor].node)`, then
`parent = base.get_node(sub_path)`. This one form covers:

- **World:** `anchor = WORLD, sub_path = ""`.
- **Inside a managed node** (table in a moving ship): `anchor = ship_id, sub_path =
  "Interior/Room3/Table"` — resolves wherever the ship currently is.
- **A player's hand:** `anchor = WORLD, sub_path = "<peer_id>/BodySlots/RightHand/HoldPoint"`
  (players are already named by peer id, so the path is deterministic on every peer).

Managed nodes are addressed by **id** (stable across reparents); non-managed anchors (hands,
ship-interior nodes) by **path** relative to an anchor.

### 2. Registration modes

- **Spawn (runtime-created, "born managed"):** `NetworkPlacement.spawn(scene, parent_ref)`
  instantiates the node and replicates it. Used by item spawners.
- **Lazy adoption (authored items):** an item hand-placed in a scene is *dormant* — pure scene
  content present on every peer, **zero registry state** — until it is first moved. On the
  first validated move, the server registers it: assigns an id, records `source = adopt` with
  the node's current (authored) path, and broadcasts `id -> adopt_path` so every peer maps its
  local copy. Unmoved authored props cost nothing.

Ids are always assigned by the **server**; clients never mint ids, they adopt by the
broadcast mapping. An upfront scan of scenes is explicitly rejected: it pays the registration
cost for props that never move, plus a subtree traversal, with no advantage over lazy.

Marking: items are identified as movable by already being `Item`s (the grab path targets
`Item`s), so no separate marker is needed for the first consumer. A group/marker for
non-`Item` placeables (e.g. ship parts) is deferred with the ships scope.

### 3. Replication & drop-in

Server-authoritative. Every mutation happens on the server, then replicates on two channels:

- **Deltas** to connected peers: `_remote_spawn(id, source, parent_ref)`,
  `_remote_adopt(id, adopt_path, parent_ref)`, `_remote_reparent(id, parent_ref)`,
  `_remote_despawn(id)` (all `rpc`, applied `call_local` on the server too).
- **Full state on join:** the service watches `multiplayer.peer_connected` and pushes the
  whole registry to the newcomer via `rpc_id`, applied **parent-before-child** (topological)
  so nested placements land correctly (ship spawned/instantiated, then its adopted torch
  resolved, then any reparent that moved the torch into a hand).

Position for each managed node arrives via its own `MultiplayerSynchronizer` on the next tick
(continuous, server-authoritative), including for late-joiners — so the service delivers
structure and the synchronizer delivers where-it-is.

### 4. The reparent operation

`NetworkPlacement.reparent(id, new_parent_ref)` (server only) updates the registry and calls
`_remote_reparent.rpc(id, new_parent_ref)`. Each peer resolves the parent and calls
`node.reparent(parent, keep_global_transform = true)`. Keeping the global transform means the
node stays exactly where it was in world space through the reparent (no placement flicker);
the server then sets the desired local position (e.g. a hold-point offset), which the node's
synchronizer replicates like any other position update. Because it is now a real child, "item
on a table in a moving ship" needs zero per-frame work.

### 5. Structure vs state (why no transform in the registry)

If a node's position matters, it is synced by its `MultiplayerSynchronizer` (server-owned); if
it does not matter, we do not care what it is. Either way the service never needs to store a
transform. Storing one would duplicate the synchronizer's job and reintroduce an
atomicity/staleness concern. The reparent's `keep_global_transform = true` removes the only
reason the service might have wanted a transform (avoiding a placement pop). So the registry
is **structure only**.

### 6. Authority & the request path

Clients never move nodes directly. A client sends a **request** ("grab item N into this
hand"); the server **validates** (in reach? grabbable? not already held?) and only then calls
`NetworkPlacement.reparent`. This reuses the existing `NetworkService.server_action` /
`_handle_server_action` node-path RPC helper — the same pattern `player.gd` already uses for
`grab`/`drop`/`throw`.

### 7. Physics & held state

Items stay `RigidBody3D`. Pickup = reparent into the hand + `held = true` (the existing setter
already handles freeze + collision layers) + server sets the hold-point local position. Drop =
reparent to the world anchor (`keep_global_transform = true`, so it stays put) + `held =
false`; throw adds the impulse. Placement (tree position, service) and held (physics, item)
stay separable.

## Migration (and the payoff)

This replaces the `duplicate + free` transfer entirely. Items become **persistent nodes**
spawned once and reparented forever after:

- `item_spawner` calls `NetworkPlacement.spawn(...)` instead of `SpawnHandler.spawn(...)`.
- Slots stop using `move_to_space` and their own `EntitySpawner`; grab/drop call
  `NetworkPlacement.reparent`.
- `item.gd` simplifies: no duplicate-adoption synchronizer guard, no id churn on transfer. The
  device system (`device_identifier`, `DeviceNetwork`) rides along unchanged and *more*
  safely — a persistent item never re-joins the network on pickup, so the shared-`Device`
  transfer subtlety disappears.

The real cost: movable items migrate from `MultiplayerSpawner`-managed to
`NetworkPlacement`-managed. `SpawnHandler`/`move_to_space` are retired for these items.

## Scope

**First slice: items + hands.** Build the service (spawn / lazy-adopt / reparent / despawn +
deltas + drop-in full-state) and migrate the existing item pickup / drop / throw onto it,
retiring `duplicate + free`. **Ships / rooms nesting** is *supported by the reference model*
(`anchor = managed_id, sub_path`) but is not a first consumer — prove the primitive
end-to-end with items you can already test, then ships reuse it unchanged.

## Out of scope

- Client-side prediction / rollback (netfox territory) — server-authoritative without
  prediction is fine for co-op session sizes.
- Ship / room interiors as a consumer (deferred; the reference model already supports them).
- A marker group for non-`Item` placeables (arrives with the ships scope).
- Despawn/cleanup policy beyond "server frees node -> `_remote_despawn` -> peers free + drop
  the registry entry".

## Testing

- **Core mechanic:** already validated by the standalone reparent+sync spike.
- **Drop-in ordering:** headless-testable in isolation like the reparent spike — a spike that
  builds a small registry with nested parents and confirms topological apply on a late-joiner.
- **Two-peer playtest (acceptance):** spawn -> pick up -> drop -> throw; a **late-joiner**
  seeing a held item in the correct hand; an item riding a **moving parent** and staying
  attached; a non-device and a device item both behaving.

## Risks / open questions

- **Despawn races** — freeing a managed node whose children are also managed; define that a
  despawn cascades or is rejected while it has managed children.
- **Adopt-path uniqueness** — relies on authored items sitting at deterministic paths at
  first-move time (true for scene-baked content); document the assumption.
- **Reparent + synchronizer at scale** — the spike used one node; validate a handful of
  simultaneously-synced reparented items in the playtest.
