class_name PlacementRef
extends RefCounted

# Points at a parent for a managed node: either the world root or another managed
# node (by id), optionally descending a sub-path from there. A value object —
# crosses the RPC boundary as a plain dict via to_dict/from_dict.

const WORLD := &"__world__"

var anchor: StringName   # WORLD, or a managed id
var sub_path: NodePath

func _init(anchor_: StringName, sub_path_: NodePath = ^"") -> void:
	anchor = anchor_
	sub_path = sub_path_

func is_world() -> bool:
	return anchor == WORLD

func to_dict() -> Dictionary:
	return { "anchor": anchor, "sub_path": sub_path }

static func from_dict(d: Dictionary) -> PlacementRef:
	return PlacementRef.new(d["anchor"], d["sub_path"])
