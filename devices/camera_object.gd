extends Node3D

@export var device: VideoDevice

func _ready():
	if not device: device = VideoDevice.new()
	device.feed = $SubViewport
