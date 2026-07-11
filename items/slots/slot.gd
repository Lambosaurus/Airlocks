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

# The placement ref that puts an item at this slot's hold point.
var hold_ref: PlacementRef:
	get(): return NodeManager.get_world_ref(NodeManager.get_world_path(hold_point))

# Placement is the server's responsibility.
func _enter_tree():
	set_multiplayer_authority(1)

func add_to_slot(body: Item):
	if not multiplayer.is_server(): return
	if assigned: return

	var id := NodeManager.ensure_id(body)
	NodeManager.reparent_to(id, hold_ref)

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

	var id := NodeManager.id_of(assigned)
	NodeManager.reparent_to(id, NodeManager.get_world_ref())
	assigned.held = false
	var removed = assigned
	assigned = null
	return removed

func is_assigned():
	return !!assigned
