class_name NetworkedDisplayUnit
extends Node3D

signal device_changed(device: VideoDevice)

@export var network: DeviceNetwork
@export var current_device_identifier: StringName:
	set(value):
		current_device_identifier = value
		device_changed.emit(current_device)
@export var current_device: VideoDevice:
	set(value):
		if value: current_device_identifier = value.identifier
		device_changed.emit(value)
	get():
		return network.find(current_device_identifier)
	
func connect_to_network(new_network: DeviceNetwork):
	if network: network.device_joined.disconnect(update_device)
	network = new_network
	network.device_joined.connect(update_device)
	if current_device: set_display_feed(current_device)
	
func set_display_feed(device: VideoDevice):
	if device and device.feed:
		$Display.feed = device.feed

func update_device(device: Device, _identifier: StringName):
	if device.identifier == current_device_identifier:
		current_device = device

func _on_device_changed(device):
	set_display_feed(device)
