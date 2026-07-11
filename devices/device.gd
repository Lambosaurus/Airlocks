class_name Device
extends Resource

@export var identifier: StringName:
	set(value):
		if _identifier == value: return
		if _network:
			# Re-register under the new id. Capture the network first: leave()
			# clears _network as a side effect, and join() restores it.
			var net := _network
			net.leave(_identifier)
			_identifier = value
			net.join(self, value)
		else:
			_identifier = value
	get(): return _identifier

@export var network: DeviceNetwork:
	set(value):
		if _network:
			_network.leave(_identifier)
		_network = value
		reconnect()
	get(): return _network

# Register on the current network under the current identifier, if both are set.
func reconnect():
	if _network and not String(_identifier).is_empty():
		_network.join(self, _identifier)

var _identifier: StringName
var _network: DeviceNetwork
