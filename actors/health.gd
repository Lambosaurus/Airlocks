class_name Health
extends Receiver

# Networked hit points. Server owns the value; a dedicated synchronizer
# replicates `current` to every peer even though the parent actor may be
# client-authoritative for movement.
signal died

@export var max_health: float = 10.0
var current: float = 0.0
var _dead: bool = false

func _ready() -> void:
	if current == 0.0:
		current = max_health
	_init_synchronizer()

func preview(interaction: Interaction) -> String:
	if interaction is Strike:
		return "Hit"
	if interaction is Heal:
		return "Heal"
	return ""

func receive(interaction: Interaction, _ctx: UseContext) -> void:
	if interaction is Strike:
		_set_current(current - (interaction as Strike).damage)
	elif interaction is Heal:
		_set_current(current + (interaction as Heal).amount)

func _set_current(value: float) -> void:
	current = clampf(value, 0.0, max_health)
	# Fire death once, so a target hit again in its dying frame doesn't re-run
	# death handling (a second die.rpc()/queue_free on a node already freeing).
	if current <= 0.0 and not _dead:
		_dead = true
		died.emit()

func _init_synchronizer() -> void:
	if not multiplayer or not multiplayer.has_multiplayer_peer():
		return
	var sync := MultiplayerSynchronizer.new()
	sync.name = "HealthSynchronizer"
	var config := SceneReplicationConfig.new()
	config.add_property(^":current")
	sync.replication_config = config
	add_child(sync)
	sync.set_multiplayer_authority(1)
