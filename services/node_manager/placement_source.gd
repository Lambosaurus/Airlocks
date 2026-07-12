class_name PlacementSource
extends RefCounted

# How a managed node came to exist: spawned from a scene, or adopted (already
# present in the tree, found by path). A value object used in code; NodeManager
# encodes it compactly for the wire (see its op codec).

const SPAWN := &"spawn"
const ADOPT := &"adopt"

var kind: StringName
var scene_path: String       # for SPAWN
var adopt_path: NodePath     # for ADOPT
var spawn_data: Dictionary   # for SPAWN: property -> value, applied to the new node

func _init(kind_: StringName, scene_path_: String = "", adopt_path_: NodePath = ^"", spawn_data_: Dictionary = {}) -> void:
	kind = kind_
	scene_path = scene_path_
	adopt_path = adopt_path_
	spawn_data = spawn_data_

# spawn_data carries spawn-once properties (e.g. an item's type path) that used to
# ride the built-in spawner; they are set on the node before it enters the tree, so
# they never touch the continuous synchronizer.
static func spawn(scene_path: String, spawn_data: Dictionary = {}) -> PlacementSource:
	return PlacementSource.new(SPAWN, scene_path, ^"", spawn_data)

static func adopt(adopt_path: NodePath) -> PlacementSource:
	return PlacementSource.new(ADOPT, "", adopt_path)

func is_spawn() -> bool:
	return kind == SPAWN

func to_dict() -> Dictionary:
	return { "kind": kind, "scene_path": scene_path, "adopt_path": adopt_path, "spawn_data": spawn_data }

static func from_dict(d: Dictionary) -> PlacementSource:
	return PlacementSource.new(d["kind"], d["scene_path"], d["adopt_path"], d["spawn_data"])
