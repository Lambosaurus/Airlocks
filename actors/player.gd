class_name Player
extends Actor

@export var speed = 10.0
@export var jump_strength = 10

const INPUT_MAP: Dictionary[String, Vector3] = {
	"left": Vector3.LEFT,
	"right": Vector3.RIGHT,
	"forward": Vector3.FORWARD,
	"back": Vector3.BACK
}

@export var camera_mouse_sensitivity: float = 0.005
@export var camera_min_pitch: float = -1.5 # Looking down limit in radians (~ -85 deg)
@export var camera_max_pitch: float = 1.5  # Looking up limit in radians (~ 85 deg)

@onready var head_camera: Camera3D = $Head/HeadCam
@onready var third_person_camera: Camera3D = $ThirdPersonCamera
@onready var current_camera:
	get(): return get_viewport().get_camera_3d()

@export var strength = 1.0
@export var gravity = 1

@onready var pointer = $Head/Pointer
@onready var action_tooltip = $ActionTooltip
@onready var facing:
	get():
		return pointer.current_global_direction
@onready var throw_vector:
	get():
		return facing * strength

@onready var outline_viewport : SubViewport = $OutlineViewport
@onready var outline_camera : Camera3D = $OutlineViewport/Camera3D

@onready var hand_animation_map = {
	$BodySlots/LeftHand: "left_hand_action",
	$BodySlots/RightHand: "right_hand_action"
}

func sync_outline_viewport() -> void:
	var viewport := get_viewport()

	if outline_viewport.size != viewport.size:
		outline_viewport.size = viewport.size

	if current_camera:
		outline_camera.fov = current_camera.fov
		outline_camera.global_transform = current_camera.global_transform

var id: int:
	get():
		return str(name).to_int()

func _process(_delta):
	if is_multiplayer_authority():
		handle_light_toggle()
		handle_input()
		sync_outline_viewport()
		_update_aim_feedback()

# Resolve the primary hand's action against the aimed target and feed the result
# to the outline and tooltip. One query, three consumers (see design doc).
func _update_aim_feedback() -> void:
	var hand: Slot = $BodySlots/RightHand
	var target: PhysicsBody3D = pointer.current_collider
	var behavior := _active_behavior(hand)
	var affordance: Affordance = null
	if behavior:
		affordance = behavior.resolve(_build_context(hand, target))
	# Outline only when there is a physical target (self/toggle actions have none).
	pointer.set_outline(target if affordance and target else null)
	if action_tooltip:
		if affordance:
			action_tooltip.show_action(affordance.label, target, pointer.current_point)
		else:
			action_tooltip.hide_action()

func _physics_process(_delta):
	if is_multiplayer_authority():
		process_movement()
		move_and_slide()

func handle_input():
	if Input.is_action_just_pressed("action_primary"):
		var item := pointer.current_collider as PhysicsBody3D
		activate_hand($BodySlots/RightHand, item)

	if Input.is_action_just_pressed("action_secondary"):
		var item := pointer.current_collider as PhysicsBody3D
		activate_hand($BodySlots/LeftHand, item)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity += Vector3.UP * jump_strength

	if Input.is_action_just_pressed("camera_toggle"):
		if head_camera.current:
			third_person_camera.current = true
		else: head_camera.current = true

	if Input.is_action_just_pressed("detach_cursor"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func activate_hand(hand: Slot, target: PhysicsBody3D) -> void:
	# Throw stays a dedicated gesture, independent of the interaction system.
	if Input.is_action_pressed("throw") and hand.assigned:
		$AnimationPlayer.play(hand_animation_map[hand])
		NetworkService.server_action(self, throw, hand)
		return
	var behavior := _active_behavior(hand)
	if not behavior:
		return
	var ctx := _build_context(hand, target)
	if behavior.resolve(ctx) == null:
		return  # no action available in this context
	NetworkService.server_action(self, perform_use, hand, target, ctx.aim_point)

# The behavior driving this hand: the held item's primary behavior, or the
# actor's bare-hand natural behavior when the hand is empty.
func _active_behavior(hand: Slot) -> UseBehavior:
	if hand.assigned:
		var type := hand.assigned.item_type
		if type and not type.use_behaviors.is_empty():
			return type.use_behaviors[0]
		return null
	return actor_type.natural_behavior if actor_type else null

func _build_context(hand: Slot, target: PhysicsBody3D) -> UseContext:
	var ctx := UseContext.new()
	ctx.user = self
	ctx.hand = hand
	ctx.implement = hand.assigned
	ctx.target = target
	ctx.aim_point = pointer.current_point if pointer.current_point is Vector3 else Vector3.ZERO
	return ctx

# Server-side: re-resolve authoritatively and apply the effect.
func perform_use(hand: Slot, target: PhysicsBody3D, aim_point: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var behavior := _active_behavior(hand)
	if not behavior:
		return
	var ctx := UseContext.new()
	ctx.user = self
	ctx.hand = hand
	ctx.implement = hand.assigned
	ctx.target = target
	ctx.aim_point = aim_point
	var affordance := behavior.resolve(ctx)
	if affordance:
		affordance.execute()

func drop(hand: Slot):
	var item = hand.assigned
	if not item: return
	hand.take_from_slot()
	item.global_position = hand.global_position
	return item

func throw(hand: Slot):
	var item = drop(hand)
	if item:
		item.apply_impulse(throw_vector)

func get_motion_input():
	var direction = Vector3.ZERO
	for action in INPUT_MAP.keys():
		if Input.is_action_pressed(action):
			direction += INPUT_MAP[action]

	return (transform.basis * direction).normalized()


func process_movement():
	if is_on_floor():
		var movement_direction = get_motion_input()
		if movement_direction != Vector3.ZERO:
			velocity.x = movement_direction.x * speed
			velocity.z = movement_direction.z * speed
		else:
			velocity.x = move_toward(velocity.x, 0, 3)
			velocity.z = move_toward(velocity.z, 0, 3)
	else:
		velocity += Vector3.DOWN * gravity

func handle_light_toggle():
	if Input.is_action_just_pressed("light_toggle"):
		$Head/SpotLight3D.visible = !$Head/SpotLight3D.visible

func _enter_tree():
	# Client-authoritative movement: each player owns its own node. Deliberate
	# for now — co-op means no anti-cheat need, and local movement stays
	# responsive (no input round-trip). The cost is a mixed-authority seam
	# against the server-owned physics world (items, and eventually moving
	# ships). Revisit when players need to ride moving ships: doing that well is
	# server-authoritative players + client-side prediction (netfox), which is
	# one combined decision, not two. See device/placement design docs.
	set_multiplayer_authority(id)

func _ready() -> void:
	super()
	if is_multiplayer_authority():
		# Lock and hide the mouse cursor for first-person style
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		head_camera.current = true
	else:
		# Remove player specific viewports
		outline_viewport.queue_free()
		$Outline.queue_free()
		$ActionTooltip.queue_free()

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority(): return
	# Check if the mouse is moving
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Rotate horizontally (Y-axis)
		rotate_y(-event.relative.x * camera_mouse_sensitivity)

		# Rotate vertically (X-axis) and clamp it so the camera doesn't flip
		current_camera.rotate_x(-event.relative.y * camera_mouse_sensitivity)
		current_camera.rotation.x = clamp(current_camera.rotation.x, camera_min_pitch, camera_max_pitch)
		$BodySlots.rotation = current_camera.rotation

