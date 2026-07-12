class_name MeleeBehavior
extends UseBehavior

# Delivers `interaction` to the aimed-at target, if that target can receive it.
@export var interaction: Interaction

func resolve(ctx: UseContext) -> Affordance:
	if not ctx.target or not interaction:
		return null
	var receiver := Receiver.find_for(ctx.target, interaction)
	if not receiver:
		return null
	var effect := interaction
	return Affordance.new(
		receiver.preview(interaction),
		func() -> void: receiver.receive(effect, ctx))
