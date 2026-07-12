extends RayCast3D

@export var distance: float = 1
@export var camera: Camera3D

signal detected(body: PhysicsBody3D)

var current_collider: PhysicsBody3D
var current_point: Variant
var current_direction: Vector3
@export var current_global_direction: Vector3

var _outlined: GeometryInstance3D

# current_collider, but null if it was freed since the raycast last ran (e.g. an
# enemy we just killed). Consumers should read this, not the raw field, so a
# stale reference can't reach get_children()/get() on a freed instance.
func get_valid_collider() -> PhysicsBody3D:
	return current_collider if is_instance_valid(current_collider) else null

func _process(_delta):
	if not is_multiplayer_authority(): return

	current_direction = -camera.transform.basis.z
	current_global_direction = -camera.global_transform.basis.z
	target_position = current_direction * distance
	enabled = true

	if is_colliding():
		current_collider = get_collider()
		current_point = get_collision_point()
		detected.emit(current_collider, current_point)
	else:
		current_collider = null
		current_point = null

# Outline `collider` if it exposes a `mesh` (GeometryInstance3D), clearing any
# previously outlined mesh. Driven by the player from the resolved affordance,
# replacing the old collision-layer-9 rule.
func set_outline(collider: Node) -> void:
	var mesh: GeometryInstance3D = collider.get("mesh") if collider else null
	if mesh == _outlined:
		return
	if _outlined and is_instance_valid(_outlined):
		_outlined.set_layer_mask_value(12, false)
	_outlined = mesh
	if _outlined:
		_outlined.set_layer_mask_value(12, true)
