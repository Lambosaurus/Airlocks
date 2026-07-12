class_name ActorType
extends Resource

# Config for an Actor, mirroring ItemType for items. Currently the actor's
# innate bare-hand behavior; health is authored on the actor's Health node.
@export var natural_behavior: UseBehavior

func initialize(_actor: Actor) -> void:
	pass
