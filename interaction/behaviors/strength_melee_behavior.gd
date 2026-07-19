class_name StrengthMeleeBehavior
extends MeleeBehavior

# Baked-in universal melee: a Strike scaled by the implement's mass and the
# user's strength (heavier item + stronger actor = harder hit). Bare-handed
# (no implement) falls back to `unarmed_mass`.
@export var unarmed_mass: float = 1.0

func _interaction_for(ctx: UseContext) -> Interaction:
	var user := ctx.user as Actor
	var strength: float = user.strength if user else 1.0
	var body := ctx.implement as RigidBody3D
	var mass: float = body.mass if body else unarmed_mass
	var strike := Strike.new()
	strike.damage = mass * strength
	return strike
