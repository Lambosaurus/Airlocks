class_name Interactable
extends Node

# Makes its parent body a target for interactions. Holds Aspects (health,
# wrenchable, ...) authored in the inspector as a plain list; at runtime it keys
# them by aspect.key() and builds a MultiplayerSynchronizer from the paths each
# aspect declares in sync_paths(), so adding a stateful aspect needs no sync
# wiring. Dispatch scans the aspects for the one handling a given interaction.
@export var aspects: Array[Aspect] = []

var _by_key: Dictionary[StringName, Aspect] = {}
var _sync: MultiplayerSynchronizer

func _ready() -> void:
	_index_aspects()
	var host := get_parent()
	for a: Aspect in _by_key.values():
		a.setup(host)
	_rebuild_sync()

func _index_aspects() -> void:
	_by_key.clear()
	for a: Aspect in aspects:
		if a:
			_by_key[a.key()] = a

# The aspect that handles `interaction`, or null.
func find(interaction: Interaction) -> Aspect:
	for a: Aspect in _by_key.values():
		if a.label(interaction) != "":
			return a
	return null

# The aspect registered under `key`, or null.
func aspect(key: StringName) -> Aspect:
	var a: Aspect = _by_key.get(key)
	return a

# Add an aspect at runtime and refresh sync. Only the local/server side is handled
# here; replicating a newly-added aspect to already-connected clients (instantiate
# + rebuild their config, ordered before the first sync) is a future extension.
func add_aspect(a: Aspect) -> void:
	if not a:
		return
	aspects.append(a)
	_by_key[a.key()] = a
	_rebuild_sync()

# The Interactable component on `target` (a direct child), or null. Validity-
# checked so a node freed since it was aimed at can't crash dispatch.
static func of(target: Node) -> Interactable:
	if not is_instance_valid(target):
		return null
	for child in target.get_children():
		if child is Interactable:
			return child
	return null

# Server-authoritative synchronizer covering every aspect's declared sync paths,
# addressed through the runtime dict (dict-key paths replicate; array-index paths
# do not). Each path is validated with get_indexed so a bad one is skipped rather
# than spamming the synchronizer. Kept a method (not inline) so add_aspect can
# rebuild.
func _rebuild_sync() -> void:
	if not multiplayer or not multiplayer.has_multiplayer_peer():
		return
	if is_instance_valid(_sync):
		_sync.queue_free()
		_sync = null
	var config := SceneReplicationConfig.new()
	var has_any := false
	for key: StringName in _by_key:
		var a: Aspect = _by_key[key]
		for sub: StringName in a.sync_paths():
			var prop := "_by_key:%s:%s" % [key, sub]
			if get_indexed(NodePath(prop)) == null:
				push_warning("Interactable: unsyncable aspect path '%s'" % prop)
				continue
			config.add_property(NodePath(".:" + prop))
			has_any = true
	if not has_any:
		return
	_sync = MultiplayerSynchronizer.new()
	_sync.name = "AspectSync"
	_sync.replication_config = config
	add_child(_sync)
	_sync.set_multiplayer_authority(1)
