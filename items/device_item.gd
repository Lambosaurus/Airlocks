class_name DeviceItem
extends ItemType

const GLOBAL_NETWORK := preload("res://devices/resources/global_network.tres")

@export var device: Device
@export var network: DeviceNetwork  # optional; falls back to the global network

# Join our device to a network when the item is built. The device's authored
# identifier keeps membership consistent across peers (each local_to_scene copy
# carries the same id), so no per-item replication is needed.
func initialize(item: Item):
	super(item)
	if device:
		device.network = network if network else GLOBAL_NETWORK
	return item

func activate():
	pass
