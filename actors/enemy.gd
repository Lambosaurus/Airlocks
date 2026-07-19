class_name Enemy
extends Actor

# A stationary target: takes damage via its Interactable's HealthAspect and dies.
# No AI yet.
# The enemy is instanced identically on all peers, so die.rpc() (call_local)
# frees it everywhere when the server-side death fires.
@export var mesh: GeometryInstance3D

func _ready() -> void:
	super()
	# Server simulates the enemy's fall/movement; replicate its position so
	# clients see it rest on the floor rather than float at its authored spot.
	init_position_sync()

func _on_died() -> void:
	die.rpc()

@rpc("call_local", "reliable")
func die() -> void:
	queue_free()
