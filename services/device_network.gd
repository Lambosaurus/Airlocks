class_name DeviceNetwork
extends Node

@export var network_devices: Dictionary[StringName, Device] = {}

signal device_joined(device: Device, identifier: StringName)
signal device_left(device: Device, identifier: StringName)

func get_next_identifier():
	return &"device_" + str(len(network_devices))

func join(device: Device, identifier: StringName = get_next_identifier()) -> StringName:
	network_devices.set(identifier, device)
	device.identifier = identifier
	device.network = self
	device_joined.emit(device, identifier)
	
	return identifier
	
func leave(identifier: StringName) -> bool:
	var device = network_devices.get(network_devices)
	if not device: return false
	
	device.identifier = null
	device.network = null
	device_left.emit(device, identifier)
	return network_devices.erase(identifier)
	
func find(identifier: StringName) -> Device:
	return network_devices.get(identifier)

func get_first_device_identifier():
	return network_devices.keys().front()
	
func get_first_device():
	return network_devices.values().front()
