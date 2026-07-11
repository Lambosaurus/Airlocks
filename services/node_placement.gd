class_name NodePlacement
extends RefCounted

# One managed node's record in the NodeManager registry: its id, the node itself,
# how it came to exist (source), and where it currently hangs (parent_ref).
# Internal state — only the wire form (to_dict, node omitted) crosses the network.

var id: StringName
var node: Node
var source: PlacementSource
var parent_ref: PlacementRef

func _init(id_: StringName, node_: Node, source_: PlacementSource, parent_ref_: PlacementRef) -> void:
	id = id_
	node = node_
	source = source_
	parent_ref = parent_ref_

# Snapshot wire form. node is omitted — the receiver rebuilds it from source
# (spawn instantiates the scene, adopt finds the node by path).
func to_dict() -> Dictionary:
	return { "id": id, "source": source.to_dict(), "parent_ref": parent_ref.to_dict() }
