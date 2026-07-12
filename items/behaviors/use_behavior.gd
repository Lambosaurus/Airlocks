class_name UseBehavior
extends Resource

# Base for an implement's use behavior. resolve() reports what the behavior would
# do in the given context WITHOUT side effects: an Affordance, or null if nothing
# can be done. Only Affordance.execute() (server-side) mutates state.
func resolve(_ctx: UseContext) -> Affordance:
	return null
