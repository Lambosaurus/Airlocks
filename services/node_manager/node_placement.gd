class_name NodePlacement
extends RefCounted

# One managed node's record in the NodeManager registry: its id, the node itself,
# how it came to exist (source), and where it currently hangs (parent_ref).
# Internal server state only — NodeManager derives the compact wire form (see its
# op codec); the node reference never crosses the network.

var id: StringName
var node: Node
var source: PlacementSource
var parent_ref: PlacementRef

func _init(id_: StringName, node_: Node, source_: PlacementSource, parent_ref_: PlacementRef) -> void:
	id = id_
	node = node_
	source = source_
	parent_ref = parent_ref_
