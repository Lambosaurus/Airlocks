extends CanvasLayer

# Shows the current action's label over the aimed target, or near the crosshair
# for target-less actions (self/toggle). Only the authority player drives it.
@onready var label: Label = $Label

func show_action(text: String, target: Node, world_point: Variant) -> void:
	label.text = text
	label.visible = true
	var cam := get_viewport().get_camera_3d()
	if cam and target and world_point is Vector3 and not cam.is_position_behind(world_point):
		label.position = cam.unproject_position(world_point) + Vector2(12, -12)
	else:
		label.position = get_viewport().get_visible_rect().size / 2.0 + Vector2(16, 0)

func hide_action() -> void:
	label.visible = false
