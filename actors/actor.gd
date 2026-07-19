class_name Actor
extends CharacterBody3D

# Base for living things (Player, Enemy). Mirrors Item/ItemType: an Actor is
# configured by its ActorType and is made damageable by an Interactable child
# carrying a HealthAspect. Health state is server-owned; death fires server-side.
@export var actor_type: ActorType
## Scales melee damage (and throw): heavier implement * stronger actor hits harder.
@export var strength: float = 1.0
## Downward acceleration applied by an actor's movement logic.
@export var gravity: float = 1.0

# The actor's health aspect, if it has an Interactable carrying one.
var health: HealthAspect:
	get():
		var i := Interactable.of(self)
		return i.aspect(&"health") as HealthAspect if i else null

func _ready() -> void:
	if actor_type:
		actor_type.initialize(self)
	if health:
		health.died.connect(_on_died)

# The authority simulates the actor; non-authority peers display its synced
# transform. Player owns itself (client-authoritative); server-driven actors
# (NPCs) are authored server-authoritative.
func _physics_process(_delta: float) -> void:
	if not is_multiplayer_authority():
		return
	apply_gravity()
	move_and_slide()

# Pull the actor toward the floor. Subclasses with their own movement should
# call this before move_and_slide() rather than duplicating it.
func apply_gravity() -> void:
	if not is_on_floor():
		velocity += Vector3.DOWN * gravity

# Server-authoritative actors (NPCs) call this to replicate their transform to
# clients. Player skips it — it carries its own client-authoritative synchronizer.
func init_position_sync() -> void:
	if not multiplayer or not multiplayer.has_multiplayer_peer():
		return
	var sync := MultiplayerSynchronizer.new()
	sync.name = "MovementSynchronizer"
	var config := SceneReplicationConfig.new()
	config.add_property(^":position")
	sync.replication_config = config
	add_child(sync)
	sync.set_multiplayer_authority(1)

# Resolve verb `key` into the first available Action, trying the held item's
# behavior for that verb first, then the actor's default — each of which may be a
# SequenceBehavior offering several candidates. Side-effect-free (preview + exec).
func resolve_verb(key: StringName, ctx: UseContext) -> Action:
	for behavior: UseBehavior in _verb_candidates(key, ctx.implement as Item):
		var action := behavior.resolve(ctx)
		if action:
			return action
	return null

# Candidate behaviors for verb `key`, in priority order: the held item's override
# (if any) then the actor's default (if any).
func _verb_candidates(key: StringName, item: Item) -> Array[UseBehavior]:
	var list: Array[UseBehavior] = []
	if item and item.item_type:
		var b: UseBehavior = item.item_type.use_behaviors.get(key)
		if b:
			list.append(b)
	if actor_type:
		var d: UseBehavior = actor_type.default_behaviors.get(key)
		if d:
			list.append(d)
	return list

# Overridden by subclasses (e.g. Enemy). Runs on the server when HP hits zero.
func _on_died() -> void:
	pass
