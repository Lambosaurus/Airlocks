class_name RangedBehavior
extends UseBehavior

# Emitted delivery (guns): fires `interaction` into the world along the aim.
# Scaffolded to prove the third delivery mode; projectile spawning is not yet
# implemented, so execute() currently just logs.
@export var interaction: Interaction
@export var verb: String = "Fire"

func resolve(_ctx: UseContext) -> Affordance:
	if not interaction:
		return null
	return Affordance.new(verb, func() -> void: _fire())

func _fire() -> void:
	push_warning("RangedBehavior fired (projectile not yet implemented)")
