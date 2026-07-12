class_name Action
extends RefCounted

# The concrete thing that happens if the player activates now: a tooltip label
# plus a closure that applies the effect. A behavior's resolve() builds it without
# side effects; the label drives tooltip/outline, execute() runs server-side on
# button press.
var label: String
var _action: Callable

func _init(label_: String, action: Callable) -> void:
	label = label_
	_action = action

func execute() -> void:
	if _action.is_valid():
		_action.call()
