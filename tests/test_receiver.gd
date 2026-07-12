extends TestCase

# A stub receiver that only handles Strike, for isolation.
class StrikeReceiver extends Receiver:
	func preview(interaction: Interaction) -> String:
		return "Hit" if interaction is Strike else ""

func test_find_for_returns_matching_child() -> void:
	var target := Node.new()
	var recv := StrikeReceiver.new()
	target.add_child(recv)
	eq(Receiver.find_for(target, Strike.new()), recv, "finds the receiver that handles strike")
	target.free()

func test_find_for_null_when_unhandled() -> void:
	var target := Node.new()
	target.add_child(StrikeReceiver.new())
	check(Receiver.find_for(target, Wrench.new()) == null, "null when no child handles it")
	target.free()

func test_find_for_null_target() -> void:
	check(Receiver.find_for(null, Strike.new()) == null, "null target is safe")
