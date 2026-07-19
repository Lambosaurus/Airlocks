class_name Item
extends RigidBody3D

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
		held = value
		_apply_freeze()
		if value:
			set_collision_layer_value(9, false)
			# Held items are never outlined. Clear the highlight here so it runs on
			# every peer: the pointer resolves outlines locally on the holder, so a
			# remote peer needs this to drop a highlight the item had when grabbed.
			if mesh: mesh.set_layer_mask_value(12, false)
		else:
			set_collision_layer_value(9, true)
@export var activated = false

@export_group("Physical 3D")
@export var mesh: MeshInstance3D

@export var hold_point: Node3D = self

var _initialized = false
var synchronizer: MultiplayerSynchronizer

# The authority (server) simulates the body; every other peer just displays the
# server's synced transform. Freeze it on non-authority peers so local physics
# (gravity, accumulated velocity — velocity is never synced) can't fight the
# per-frame position/rotation sync and cause jitter, even for resting items.
func _apply_freeze():
	freeze = held or not is_multiplayer_authority()

func init_type():
	if _initialized or not item_type: return

	item_type.initialize(self)
	_initialized = true

func init_synchronizer():
	# Items are persistent (NodeManager reparents them; they are never
	# duplicated), so each spawns exactly one synchronizer at a stable path.
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "ItemSynchronizer"

	# position/rotation move continuously (synced every tick); held/activated change
	# rarely (synced on change). The item type is spawn-once data carried in the
	# NodeManager spawn payload, so it stays off the synchronizer entirely.
	var replication_config = SceneReplicationConfig.new()
	replication_config.add_property(^":position")
	replication_config.add_property(^":rotation")
	replication_config.add_property(^":held")
	replication_config.property_set_replication_mode(^":held", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":activated")
	replication_config.property_set_replication_mode(^":activated", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)

	synchronizer.replication_config = replication_config
	add_child(synchronizer)
	
func _ready():
	init_type()
	init_synchronizer()
	# Default freeze_mode (STATIC): a frozen body rigidly follows its parent's
	# transform. KINEMATIC makes it an animated mover that derives velocity from
	# transform deltas and sweeps collisions — which vibrates a held item, since it
	# hangs under a client-authoritative hand whose transform arrives in network jumps.
	_apply_freeze()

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
