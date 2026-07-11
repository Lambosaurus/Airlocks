class_name PlacementSource
extends RefCounted

# How a managed node came to exist: spawned from a scene, or adopted (already
# present in the tree, found by path). A value object — crosses the RPC boundary
# as a plain dict via to_dict/from_dict.

const SPAWN := &"spawn"
const ADOPT := &"adopt"

var kind: StringName
var scene_path: String    # for SPAWN
var adopt_path: NodePath  # for ADOPT

func _init(kind_: StringName, scene_path_: String = "", adopt_path_: NodePath = ^"") -> void:
	kind = kind_
	scene_path = scene_path_
	adopt_path = adopt_path_

static func spawn(scene_path: String) -> PlacementSource:
	return PlacementSource.new(SPAWN, scene_path)

static func adopt(adopt_path: NodePath) -> PlacementSource:
	return PlacementSource.new(ADOPT, "", adopt_path)

func is_spawn() -> bool:
	return kind == SPAWN

func to_dict() -> Dictionary:
	return { "kind": kind, "scene_path": scene_path, "adopt_path": adopt_path }

static func from_dict(d: Dictionary) -> PlacementSource:
	return PlacementSource.new(d["kind"], d["scene_path"], d["adopt_path"])
