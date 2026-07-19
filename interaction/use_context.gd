class_name UseContext
extends RefCounted

# Transient per-activation state. Built fresh each time (client for preview,
# server for execution); never authored or saved.
var user: Node = null       # the Actor performing the action
var hand: Node = null       # the active hand Slot (may be null)
var implement: Node = null  # the held Item, or null for bare-hand/natural use
var target: Node = null     # the aimed-at body, or null
var aim_point: Vector3 = Vector3.ZERO
