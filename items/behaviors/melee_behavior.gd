class_name MeleeBehavior
extends UseBehavior

# Delivers an interaction to the aimed-at target, if that target can receive it.
@export var interaction: Interaction

func resolve(ctx: UseContext) -> Affordance:
	var effect := _interaction_for(ctx)
	if not ctx.target or not effect:
		return null
	var receiver := Receiver.find_for(ctx.target, effect)
	if not receiver:
		return null
	return Affordance.new(
		receiver.preview(effect),
		func() -> void: receiver.receive(effect, ctx))

# The interaction to deliver. Base returns the authored `interaction`; subclasses
# override to compute it from context (e.g. strength-scaled melee).
func _interaction_for(_ctx: UseContext) -> Interaction:
	return interaction
