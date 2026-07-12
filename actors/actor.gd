class_name Actor
extends CharacterBody3D

# Base for living things (Player, Enemy). Mirrors Item/ItemType: an Actor is
# configured by its ActorType and may carry a Health receiver child named
# "Health". Health is server-owned; death fires server-side.
@export var actor_type: ActorType
@onready var health: Health = get_node_or_null("Health")

func _ready() -> void:
	if actor_type:
		actor_type.initialize(self)
	if health:
		health.died.connect(_on_died)

# Overridden by subclasses (e.g. Enemy). Runs on the server when HP hits zero.
func _on_died() -> void:
	pass
