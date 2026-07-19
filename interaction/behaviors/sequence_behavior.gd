class_name SequenceBehavior
extends UseBehavior

# Composite: holds an ordered list of behaviors and resolves to the first one
# that can act in the given context. Lets a single verb offer several candidate
# actions (e.g. a player's "use" = grab a held item, else activate a door).
@export var behaviors: Array[UseBehavior] = []

func resolve(ctx: UseContext) -> Action:
	for b: UseBehavior in behaviors:
		if not b:
			continue
		var action := b.resolve(ctx)
		if action:
			return action
	return null
