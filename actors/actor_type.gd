class_name ActorType
extends Resource

@export var max_health: float = 10
@export var current_health: float = 10

# Config for an Actor, mirroring ItemType for items. Default behaviors keyed by
# verb (&"use" -> grab, &"melee" -> strength swing, ...) provide the baked-in,
# universal actions; a held item overrides a verb by listing the same key.
# Health is authored on the actor's Health node.
@export_group("Behavior")
@export var default_behaviors: Dictionary[StringName, UseBehavior] = {}


func initialize(actor: Actor) -> void:
	if actor.health:
		actor.health.max_health = max_health
		actor.health.current = current_health
