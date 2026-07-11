extends Node3D

const PLAYER_SCENE = preload("res://actors/player.tscn")
const GLOBAL_NETWORK = preload("res://devices/resources/global_network.tres")

func _ready():
	NetworkPlacement.set_world_root($EntitySpace)

	if multiplayer.is_server():
		NetworkService.player_connected.connect(add_player)
		NetworkService.player_disconnected.connect(remove_player)

		call_deferred("add_player", 1)

	_configure_test_devices()
	
@onready var display_unit := $NetworkedDisplayUnit as NetworkedDisplayUnit
@onready var _device_cycler := GLOBAL_NETWORK.iterator()
	
func _configure_test_devices():
	# Devices self-join the shared network on spawn; just wire the display up.
	display_unit.connect_to_network(GLOBAL_NETWORK)
	display_unit.current_device_identifier = &"wall_cam"
	
func _cycle_display():
	var device = _device_cycler.next()
	if device:
		display_unit.current_device_identifier = device.identifier
	
func _process(_delta):
	if Input.is_key_pressed(KEY_ESCAPE):
		get_tree().quit()
	
	if Input.is_key_pressed(KEY_1):
		$EntitySpace/BallSpawner.spawn_items()
	if Input.is_key_pressed(KEY_2):
		$EntitySpace/TorchSpawner.spawn_items()
	if Input.is_key_pressed(KEY_3):
		$EntitySpace/WrenchSpawner.spawn_items()
	if Input.is_key_pressed(KEY_4):
		$EntitySpace/HandCamSpawner.spawn_items()
		
	if multiplayer.is_server() and Input.is_action_just_pressed('toggle'):
		_cycle_display()
		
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
