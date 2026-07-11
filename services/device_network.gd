class_name DeviceNetwork
extends Resource

@export var network_devices: Dictionary[StringName, Device] = {}

signal device_joined(device: Device, identifier: StringName)
signal device_left(device: Device, identifier: StringName)

var _next_generated_id: int = 0

# Assigns a unique id to a device that has no authored identifier (e.g. a
# dynamically spawned device). Monotonic and stable across leave/rejoin.
func generate_identifier() -> StringName:
	var id := &"device_" + str(_next_generated_id)
	_next_generated_id += 1
	return id

# Used by join() when a device joins without an identifier of its own.
func get_next_identifier():
	return generate_identifier()

func join(device: Device, identifier: StringName = &"") -> StringName:
	# No identifier given: reuse the device's authored one, or generate a new
	# one for a spawned/id-less device.
	if not identifier:
		identifier = device.identifier if device.identifier else get_next_identifier()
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

# Cursor for cycling through the network's devices (e.g. a display switching feeds).
func iterator() -> DeviceNetworkIterator:
	return DeviceNetworkIterator.new(self)
