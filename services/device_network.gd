class_name DeviceNetwork
extends Resource

@export var network_devices: Dictionary[StringName, Device] = {}

signal device_joined(device: Device, identifier: StringName)
signal device_left(device: Device, identifier: StringName)

func get_next_identifier():
	return &"device_" + str(len(network_devices))

var _next_generated_id: int = 0

# Monotonic, stable across leave/rejoin. Server-only caller.
func generate_identifier() -> StringName:
	var id := &"device_" + str(_next_generated_id)
	_next_generated_id += 1
	return id

func join(device: Device, identifier: StringName = device.identifier if device.identifier else get_next_identifier()) -> StringName:
	network_devices.set(identifier, device)
	device._identifier = identifier
	device._network = self
	device_joined.emit(device, identifier)
	
	return identifier
	
func leave(identifier: StringName) -> bool:
	var device = network_devices.get(identifier)
	if not device: return false
	
	device._network = null
	device_left.emit(device, identifier)
	return network_devices.erase(identifier)
	
func find(identifier: StringName) -> Device:
	return network_devices.get(identifier)

func get_first_device_identifier():
	return network_devices.keys().front()
	
func get_first_device():
	return network_devices.values().front()
