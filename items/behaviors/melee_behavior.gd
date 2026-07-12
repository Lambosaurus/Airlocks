class_name MeleeBehavior
extends UseBehavior

# Delivers an interaction to the aimed-at target, if that target can receive it.
@export var interaction: Interaction

func resolve(ctx: UseContext) -> Action:
	var effect := _interaction_for(ctx)
	if not effect:
		return null
	var interactable := Interactable.of(ctx.target)
	if not interactable:
		return null
	var aspect := interactable.find(effect)
	if not aspect:
		return null
	var host := ctx.target
	return Action.new(
		aspect.label(effect),
		func() -> void: aspect.apply(effect, ctx, host))

# The interaction to deliver. Base returns the authored `interaction`; subclasses
# override to compute it from context (e.g. strength-scaled melee).
func _interaction_for(_ctx: UseContext) -> Interaction:
	return interaction
