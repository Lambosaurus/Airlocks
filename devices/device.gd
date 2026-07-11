class_name Device
extends Resource

@export var identifier: StringName:
	set(value):
		if _identifier == value: return
		reconnect(_network, value)
	get(): return _identifier

@export var network: DeviceNetwork:
	set(value):
		if _network == value: return
		reconnect(value, _identifier)
	get(): return _network

# The single place registration changes: leave whatever we're currently joined
# to, then join the target network under the target identifier. Both setters and
# external callers route through here, so leave-old and join-new always pair up.
# Called with no args it re-joins the current network/identifier — a full
# reconnect, e.g. after a spawned device finishes wiring itself up.
func reconnect(target_network: DeviceNetwork = _network, target_identifier: StringName = _identifier):
	if _network:
		_network.leave(_identifier)  # leave() clears _network
	if target_network:
		# join() generates an identifier when target_identifier is empty, and
		# sets our _network and _identifier.
		target_network.join(self, target_identifier)
	else:
		_network = null
		_identifier = target_identifier

var _identifier: StringName
var _network: DeviceNetwork
