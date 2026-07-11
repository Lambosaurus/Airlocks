class_name NetworkedDisplayUnit
extends Node3D

const FEED_OVERLAY := preload("res://devices/feed_overlay.tscn")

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

# Local presentation layer between the raw camera feed and the Display. Each
# display unit builds its own; nothing here is networked.
var _overlay: FeedOverlay

func _ready():
	_overlay = FEED_OVERLAY.instantiate()
	add_child(_overlay)
	
func connect_to_network(new_network: DeviceNetwork):
	if network: network.device_joined.disconnect(update_device)
	network = new_network
	network.device_joined.connect(update_device)
	if current_device: set_display_feed(current_device)
	
func set_display_feed(device: VideoDevice):
	if device and device.feed:
		_overlay.source = device.feed
		_overlay.label_text = String(device.identifier)
		$Display.feed = _overlay

func update_device(device: Device, _identifier: StringName):
	if device.identifier == current_device_identifier:
		current_device = device

func _on_device_changed(device):
	set_display_feed(device)
