class_name GrabBehavior
extends UseBehavior

# The bare-hand default: pick up a grabbable Item you're aiming at. The slot's
# add_to_slot is server-only, so this only does work during server execution.
func resolve(ctx: UseContext) -> Affordance:
	var item := ctx.target as Item
	if not item or item.held or not ctx.hand:
		return null
	var hand := ctx.hand as Slot
	if hand.assigned:
		return null  # need a free hand to receive the item
	return Affordance.new("Grab", func() -> void: hand.add_to_slot(item))
