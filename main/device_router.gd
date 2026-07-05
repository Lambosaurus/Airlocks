class_name DeviceRouter
extends Node3D

@export var network: DeviceNetwork

func add_device(device: Device):
	network.join(device)
