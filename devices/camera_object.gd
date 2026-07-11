extends Node3D

const GLOBAL_NETWORK := preload("res://devices/resources/global_network.tres")

@export var device: VideoDevice
@export var device_name: StringName = &"wall_cam"

func _ready():
	if not device: device = VideoDevice.new()
	device.feed = $SubViewport as DisplayFeed
	device.network = GLOBAL_NETWORK
	device.identifier = device_name  # auto-joins via Device setter
