class_name PlacementRef
extends RefCounted

# Points at a parent for a managed node: either the world root or another managed
# node (by id), optionally descending a sub-path from there. A value object used in
# code; NodeManager encodes it compactly for the wire (see its op codec).

const WORLD := &"__world__"

var anchor: StringName   # WORLD, or a managed id
var sub_path: NodePath

func _init(anchor_: StringName, sub_path_: NodePath = ^"") -> void:
	anchor = anchor_
	sub_path = sub_path_

func is_world() -> bool:
	return anchor == WORLD
