class_name WrenchAspect
extends Aspect

# Stateless reception for the Wrench interaction. apply() runs server-side and
# emits `disconnected`; the host body fans that out to peers via RPC.
signal disconnected

func key() -> StringName:
	return &"wrench"

func label(interaction: Interaction) -> String:
	return "Disconnect" if interaction is Wrench else ""

func apply(interaction: Interaction, _ctx: UseContext, _host: Node) -> void:
	if interaction is Wrench:
		disconnected.emit()
