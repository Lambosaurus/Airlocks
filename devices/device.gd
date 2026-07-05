class_name Device
extends Resource

@export var identifier: StringName:
	set(value):
		if _network: 
			_network.leave(_identifier)
			_identifier = _network.join(self, value)
		else: _identifier = value
	get(): return _identifier

@export var network: DeviceNetwork:
	set(value):
		if _network: 
			_network.leave(_identifier)
		_network = value
		if _identifier and _network: _network.join(self, _identifier)
	get(): return _network

func reconnect():
	if network: network.join(self, identifier)
			
var _identifier: StringName
var _network: DeviceNetwork
