class_name Device
extends Node

@export var identifier: StringName
@export var network: DeviceNetwork

func _ready():
	if identifier and network: join_network(network)

func join_network(_network: DeviceNetwork):
	network = _network
	network.join(self, identifier)
