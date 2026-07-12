class_name SelfBehavior
extends UseBehavior

# Delivers `interaction` to the user themselves (e.g. a stimpack healing you).
@export var interaction: Interaction
@export var verb: String = "Use"

func resolve(ctx: UseContext) -> Action:
	if not ctx.user or not interaction:
		return null
	var receiver := Receiver.find_for(ctx.user, interaction)
	if not receiver:
		return null
	var effect := interaction
	return Action.new(verb, func() -> void: receiver.receive(effect, ctx))
