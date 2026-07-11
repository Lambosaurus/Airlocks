class_name Slot
extends Node3D

var assigned: Item
@export_node_path("Item") var _assigned_path: NodePath:
	set(value):
		assigned = get_node_or_null(value) if value else null
	get():
		if not assigned: return NodePath()
		return assigned.get_path()

@export var hold_point: Node3D

# Placement is the server's responsibility.
func _enter_tree():
	set_multiplayer_authority(1)

# This item's placement id, adopting it lazily if it's an authored node that is
# not managed yet.
func _placement_id(item: Item) -> StringName:
	var id := NetworkPlacement.id_of(item)
	if id == &"":
		id = NetworkPlacement.adopt(item, NetworkPlacement.make_world_ref())
	return id

func add_to_slot(body: Item):
	if not multiplayer.is_server(): return
	if assigned: return

	var id := _placement_id(body)
	var hand_ref := NetworkPlacement.make_world_ref(NetworkPlacement.world_root.get_path_to(hold_point))
	NetworkPlacement.reparent_to(id, hand_ref)

	body.mesh.set_layer_mask_value(12, false)
	if body.hold_point and body.hold_point != body:
		body.position = -body.hold_point.position
		body.rotation = body.hold_point.rotation
	else:
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
	body.held = true
	assigned = body
	return assigned

func take_from_slot():
	if not multiplayer.is_server(): return
	if not assigned: return

	var id := NetworkPlacement.id_of(assigned)
	NetworkPlacement.reparent_to(id, NetworkPlacement.make_world_ref())
	assigned.held = false
	var removed = assigned
	assigned = null
	return removed

func is_assigned():
	return !!assigned
