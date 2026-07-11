extends Node3D

const PLAYER_SCENE = preload("res://actors/player.tscn")
const HAND_CAMERA_SCENE = preload("res://items/scenes/hand_camera.tscn")

func _ready():
	SpawnHandler.set_global_spawn_space($EntitySpace)
	NetworkPlacement.set_world_root($EntitySpace)

	if multiplayer.is_server():
		NetworkService.player_connected.connect(add_player)
		NetworkService.player_disconnected.connect(remove_player)

		call_deferred("add_player", 1)
		# Spawn networked items at runtime so the MultiplayerSpawner tracks them.
		# Statically-placed items are not spawner-managed, so freeing them on
		# pickup does not replicate and the client keeps a duplicate.
		call_deferred("_spawn_scene_items")

	_configure_test_devices()

func _spawn_scene_items():
	var id := NetworkPlacement.spawn(HAND_CAMERA_SCENE.resource_path, NetworkPlacement.make_world_ref())
	NetworkPlacement.node_of(id).global_position = Vector3(0, 0.7, -1)
	
@onready var router := $DeviceRouter as DeviceRouter
@onready var display_unit := $NetworkedDisplayUnit as NetworkedDisplayUnit
	
func _configure_test_devices():
	# Devices self-join the shared network on spawn; just wire the display up.
	display_unit.connect_to_network(router.network)
	display_unit.current_device_identifier = &"wall_cam"
	
func _toggle_test_display():
	if display_unit.current_device_identifier == 'hand_cam':
		display_unit.current_device_identifier = 'wall_cam'
	else:
		display_unit.current_device_identifier = 'hand_cam'
	
func _process(_delta):
	if Input.is_key_pressed(KEY_ESCAPE):
		get_tree().quit()
	
	if Input.is_key_pressed(KEY_1):
		$EntitySpace/BallSpawner.spawn_items()
	if Input.is_key_pressed(KEY_2):
		$EntitySpace/TorchSpawner.spawn_items()
	if Input.is_key_pressed(KEY_3):
		$EntitySpace/WrenchSpawner.spawn_items()
		
	if multiplayer.is_server() and Input.is_action_just_pressed('toggle'):
		_toggle_test_display()
		
func add_player(id: int): 
	var p = PLAYER_SCENE.instantiate()
	p.add_to_group("Players")
	p.name = str(id) # Name node by peer ID for easy tracking
	$EntitySpace.add_child(p)
	
func remove_player(id: int):
	var player = get_node_or_null(str(id))
	if player:
		player.remove_from_group("Player")
		player.queue_free()
