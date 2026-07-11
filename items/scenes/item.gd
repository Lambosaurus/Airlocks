class_name Item
extends RigidBody3D

const GLOBAL_NETWORK := preload("res://devices/resources/global_network.tres")

signal item_activated(state: bool)

@export_category("Configuration")
@export var item_type: ItemType: # Property getter/setter
	set(value):
		_item_type = value
		if value: _item_type_path = value.resource_path
	get():
		return _item_type
@export var _item_type_path: String: # Store resource path for synchronizer
	set(value):
		_item_type_path = value
		# Load from the path only when it names a different resource than we
		# already hold. Scene-embedded / local-to-scene types have an empty
		# path and are set directly by the item_type setter; runtime-assigned
		# shared types (e.g. spawners) must still override on clients.
		if value and (not _item_type or _item_type.resource_path != value):
			_item_type = load(value)

var _item_type: ItemType # private item variable to detach resource name sync
		
@export_category("Properties")
@export var held = false:
	set(value):
		freeze = value
		held = value
		if value:
			set_collision_layer_value(9, false)
		else:
			set_collision_layer_value(9, true)
@export var activated = false

# Replicated so every peer's device joins the network under the same id.
# Resolved once on the server (authored name wins, else a generated id).
@export var device_identifier: StringName:
	set(value):
		device_identifier = value
		_apply_device_identifier()

@export_group("Physical 3D")
@export var mesh: MeshInstance3D

@export var hold_point: Node3D = self

var _initialized = false
var synchronizer: MultiplayerSynchronizer

func init_type():
	if _initialized or not item_type: return

	item_type.initialize(self)
	_initialized = true

func _is_device_item() -> bool:
	return item_type is DeviceItem and item_type.device != null

func _resolve_device_identifier() -> StringName:
	var authored: StringName = item_type.device.identifier
	if not String(authored).is_empty():
		return authored
	return GLOBAL_NETWORK.generate_identifier()

func _apply_device_identifier():
	if not _is_device_item(): return
	var dev: Device = item_type.device
	if dev.network != GLOBAL_NETWORK:
		dev.network = GLOBAL_NETWORK
	# Guard against re-joining under the same id. device_identifier is synced
	# continuously, so its setter fires every tick on clients; without this the
	# Device would leave+rejoin (and spam device_left/device_joined) every tick.
	if not String(device_identifier).is_empty() and dev.identifier != device_identifier:
		dev.identifier = device_identifier
	
func init_synchronizer():
	# Items are transferred between spaces via duplicate() (see SpawnHandler),
	# which copies this runtime-added synchronizer along with the node. Adopt an
	# existing one instead of adding a second that would desync against clients
	# (which receive a fresh scene instance with only one synchronizer).
	for child in get_children():
		if child is MultiplayerSynchronizer:
			synchronizer = child
			return

	synchronizer = MultiplayerSynchronizer.new()
	# Explicit name so server (may be a duplicate) and client (fresh instance)
	# resolve the synchronizer at the same node path.
	synchronizer.name = "ItemSynchronizer"

	var replication_config = SceneReplicationConfig.new()
	replication_config.add_property(^":position")
	replication_config.add_property(^":held")
	#replication_config.property_set_replication_mode(^":held", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":_item_type_path")
	#replication_config.property_set_replication_mode(^":_item_type_path", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":rotation")
	replication_config.add_property(^":activated")
	replication_config.add_property(^":device_identifier")
	#replication_config.property_set_replication_mode(^":activated", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)

	synchronizer.replication_config = replication_config
	add_child(synchronizer)
	
func _ready():
	init_type()
	init_synchronizer()
	if _is_device_item():
		if multiplayer.is_server() and String(device_identifier).is_empty():
			# Setting the property runs _apply_device_identifier() via its setter
			# and replicates to clients.
			device_identifier = _resolve_device_identifier()
		else:
			# Client, or an id already present: ensure the device is joined.
			_apply_device_identifier()

# NOTE: intentionally no _exit_tree leave. Transfers (SpawnHandler.move_to_space)
# duplicate the item, and the duplicate SHARES this item's Device resource. A
# freed original leaving the network would erase the registration the live
# duplicate is still using. Entries are ref-counted and reused by id on rejoin.

@rpc("call_local", "any_peer")
func activate():
	activated = true
	item_activated.emit(true)
	
@rpc("call_local", "any_peer")
func deactivate():
	activated = false
	item_activated.emit(false)

@rpc("call_local", "any_peer")
func toggle_activate():
	activated = !activated
	item_activated.emit(activated)
