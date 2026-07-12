class_name Receiver
extends Node

# A component that lets its parent body respond to interactions. Attach one
# (Health, Wrenchable, ...) as a direct child of a target body. Subclasses
# override the two methods; unhandled interactions return "" and are ignored.

# Tooltip label if this receiver handles the interaction, else "" (not handled).
func preview(_interaction: Interaction) -> String:
	return ""

# Apply the interaction. Runs server-side (execution is server-authoritative).
func receive(_interaction: Interaction, _ctx: UseContext) -> void:
	pass

# Find the receiver on `target` that handles `interaction`, or null. Scans the
# body's direct children, where interaction components are attached. `target` is
# validity-checked here so every dispatch path (melee/use/self) is safe against a
# node freed since it was aimed at (e.g. an enemy killed this frame).
static func find_for(target: Node, interaction: Interaction) -> Receiver:
	if not is_instance_valid(target):
		return null
	for child in target.get_children():
		if child is Receiver and (child as Receiver).preview(interaction) != "":
			return child as Receiver
	return null
