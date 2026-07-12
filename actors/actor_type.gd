class_name ActorType
extends Resource

# Config for an Actor, mirroring ItemType for items. Default behaviors keyed by
# verb (&"use" -> grab, &"melee" -> strength swing, ...) provide the baked-in,
# universal actions; a held item overrides a verb by listing the same key.
# Health is authored on the actor's Health node.
@export var default_behaviors: Dictionary[StringName, UseBehavior] = {}

func initialize(_actor: Actor) -> void:
	pass
