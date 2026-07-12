class_name Affordance
extends RefCounted

# The result of resolving a behavior against a context: a tooltip label plus a
# closure that applies the effect. resolve() builds it without side effects; the
# label drives tooltip/outline, execute() runs server-side on button press.
var label: String
var _action: Callable

func _init(label_: String, action: Callable) -> void:
	label = label_
	_action = action

func execute() -> void:
	if _action.is_valid():
		_action.call()
