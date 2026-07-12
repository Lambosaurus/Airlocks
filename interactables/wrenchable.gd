class_name Wrenchable
extends Receiver

# Reception for the Wrench interaction. The apply runs server-side, then
# _disconnect.rpc() (call_local) notifies every peer so visuals stay in sync.
signal disconnected

func preview(interaction: Interaction) -> String:
	if interaction is Wrench:
		return "Disconnect"
	return ""

func receive(interaction: Interaction, _ctx: UseContext) -> void:
	if interaction is Wrench:
		_disconnect.rpc()

@rpc("call_local", "reliable")
func _disconnect() -> void:
	disconnected.emit()
