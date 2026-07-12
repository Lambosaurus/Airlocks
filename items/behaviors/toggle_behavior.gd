class_name ToggleBehavior
extends UseBehavior

# Flip the held item's own activated state (torch on/off). Needs no target.
# Setting `activated` server-side replicates through the item's synchronizer.
@export var on_label: String = "Turn on"
@export var off_label: String = "Turn off"

func resolve(ctx: UseContext) -> Affordance:
	var item := ctx.implement as Item
	if not item:
		return null
	var label := off_label if item.activated else on_label
	return Affordance.new(label, func() -> void: item.toggle_activate())
