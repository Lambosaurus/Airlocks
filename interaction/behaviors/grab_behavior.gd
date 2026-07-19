class_name GrabBehavior
extends UseBehavior

# The bare-hand default: pick up a grabbable Item you're aiming at. If the hand is
# already holding something, swap — drop the current item, then grab the new one.
# The slot ops are server-only, so this only does work during server execution.
func resolve(ctx: UseContext) -> Action:
	var item := ctx.target as Item
	if not item or item.held or not ctx.hand:
		return null
	var hand := ctx.hand as Slot
	var label := "Swap" if hand.assigned else "Grab"
	return Action.new(label, func() -> void: _grab(hand, item))

func _grab(hand: Slot, item: Item) -> void:
	if hand.assigned:
		var dropped: Item = hand.take_from_slot()
		if dropped:
			dropped.global_position = hand.global_position
	hand.add_to_slot(item)
