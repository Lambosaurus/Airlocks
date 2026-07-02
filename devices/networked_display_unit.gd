extends Node3D

signal device_changed(device: VideoDevice)

@export var network: DeviceNetwork
@export var current_device_identifier: StringName:
	set(value):
		current_device_identifier = value
		current_device = network.find(value)
@export var current_device: VideoDevice:
	set(value):
		current_device = value
		device_changed.emit(value)
		
func _ready():
	if not current_device: current_device_identifier = network.get_first_device_identifier()
	
func set_display_feed(device: VideoDevice):
	$Display.feed = device.feed

func _on_device_changed(device):
	set_display_feed(device)
