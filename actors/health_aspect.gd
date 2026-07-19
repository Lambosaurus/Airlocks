class_name HealthAspect
extends Aspect

# Networked hit points as an aspect. resource_local_to_scene so each body gets its
# own `current`; the Interactable replicates `current` (server-authoritative).
# apply() runs server-side and emits died once — the host body turns that into a
# networked despawn (a resource can't RPC itself).
signal died

@export var max_health: float = 10.0
## Leave at 0 to start at full health; setup() fills it from max_health. Authored
## positive values (a partially-damaged spawn) are kept.
@export var current: float = 0.0
var _dead: bool = false

func _init() -> void:
	# Each body instance needs its own current, so default to per-instance copies.
	resource_local_to_scene = true

func key() -> StringName:
	return &"health"

func setup(_host: Node) -> void:
	if current <= 0.0:
		current = max_health

func label(interaction: Interaction) -> String:
	if interaction is Strike:
		return "Hit"
	if interaction is Heal:
		return "Heal"
	return ""

func apply(interaction: Interaction, _ctx: UseContext, _host: Node) -> void:
	if interaction is Strike:
		_set_current(current - (interaction as Strike).damage)
	elif interaction is Heal:
		_set_current(current + (interaction as Heal).amount)

func _set_current(value: float) -> void:
	current = clampf(value, 0.0, max_health)
	# Fire death once, so a target struck again in its dying frame can't re-run
	# despawn handling.
	if current <= 0.0 and not _dead:
		_dead = true
		died.emit()

func sync_paths() -> Array[StringName]:
	return [&"current"]
