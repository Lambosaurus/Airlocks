class_name SelfBehavior
extends UseBehavior

# Delivers `interaction` to the user themselves (e.g. a stimpack healing you).
@export var interaction: Interaction
@export var verb: String = "Use"

func resolve(ctx: UseContext) -> Action:
	if not interaction:
		return null
	var interactable := Interactable.of(ctx.user)
	if not interactable:
		return null
	var aspect := interactable.find(interaction)
	if not aspect:
		return null
	var effect := interaction
	var host := ctx.user
	return Action.new(verb, func() -> void: aspect.apply(effect, ctx, host))
