class_name Item
extends RigidBody3D

signal item_activated(state: bool)

@export_category("Configuration")
@export var item_type: ItemType: # Property getter/setter
	set(value):
		if value: _item_type_path = value.resource_path
	get():
		return _item_type
@export var _item_type_path: String: # Store resource path for synchronizer
	set(value):
		_item_type_path = value
		if not value: return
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

@export_group("Physical 3D")
@export var mesh: MeshInstance3D

@export var hold_point: Node3D = self

var _initialized = false
@onready var synchronizer := MultiplayerSynchronizer.new()

func init_type():
	if _initialized or not item_type: return
	
	item_type.initialize(self)
	_initialized = true
	
func init_synchronizer():
	var replication_config = SceneReplicationConfig.new()
	replication_config.add_property(^":position")
	replication_config.add_property(^":held")
	#replication_config.property_set_replication_mode(^":held", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":_item_type_path")
	#replication_config.property_set_replication_mode(^":_item_type_path", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":rotation")
	replication_config.add_property(^":activated")
	#replication_config.property_set_replication_mode(^":activated", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	
	synchronizer.replication_config = replication_config
	add_child(synchronizer)
	
func _ready():
	init_type()
	init_synchronizer()
	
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
