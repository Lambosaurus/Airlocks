class_name DeviceNetworkIterator
extends RefCounted

# Cycles through the devices currently on a DeviceNetwork. Keeps its own cursor
# by identifier (not index), so it stays valid as devices join and leave.

var _network: DeviceNetwork
var _current: StringName = &""

func _init(network: DeviceNetwork) -> void:
	_network = network

# Advance to and return the next device, wrapping around. Returns null if the
# network has no devices.
func next() -> Device:
	var keys: Array = _network.network_devices.keys()
	if keys.is_empty():
		_current = &""
		return null
	var idx: int = keys.find(_current)  # -1 when current is absent -> starts at 0
	_current = keys[(idx + 1) % keys.size()]
	return _network.network_devices[_current]

func current() -> Device:
	return _network.network_devices.get(_current)

func current_identifier() -> StringName:
	return _current
