class_name Actor
extends CharacterBody3D

# Base for living things (Player, Enemy). Mirrors Item/ItemType: an Actor is
# configured by its ActorType and may carry a Health receiver child named
# "Health". Health is server-owned; death fires server-side.
@export var actor_type: ActorType
## Scales melee damage (and throw): heavier implement * stronger actor hits harder.
@export var strength: float = 1.0
## Downward acceleration applied by an actor's movement logic.
@export var gravity: float = 1.0
@onready var health: Health = get_node_or_null("Health")

func _ready() -> void:
	if actor_type:
		actor_type.initialize(self)
	if health:
		health.died.connect(_on_died)

# Resolve the behavior for verb `key` given the item held in the acting hand
# (item may be null for a bare hand): the item's override, else the actor default.
func behavior_for(key: StringName, item: Item) -> UseBehavior:
	if item and item.item_type:
		var b: UseBehavior = item.item_type.use_behaviors.get(key)
		if b:
			return b
	if actor_type:
		var d: UseBehavior = actor_type.default_behaviors.get(key)
		return d
	return null

# Overridden by subclasses (e.g. Enemy). Runs on the server when HP hits zero.
func _on_died() -> void:
	pass
