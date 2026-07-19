extends TestCase

const MeleeScript := preload("res://interaction/behaviors/melee_behavior.gd")
const SelfScript := preload("res://interaction/behaviors/self_behavior.gd")
const GrabScript := preload("res://interaction/behaviors/grab_behavior.gd")
const RangedScript := preload("res://interaction/behaviors/ranged_behavior.gd")
const StrengthMeleeScript := preload("res://interaction/behaviors/strength_melee_behavior.gd")
const ActorScript := preload("res://actors/actor.gd")
const ItemScript := preload("res://items/scenes/item.gd")
const SlotScript := preload("res://items/slots/slot.gd")
const InteractableScript := preload("res://interaction/interactable.gd")
const HealthAspectScript := preload("res://interaction/aspects/health_aspect.gd")
const SequenceScript := preload("res://interaction/behaviors/sequence_behavior.gd")
const ItemTypeScript := preload("res://items/item_type.gd")
const ActorTypeScript := preload("res://actors/actor_type.gd")

# Stub behaviors for composition/fallback tests.
class NullBehavior extends UseBehavior:
	func resolve(_ctx: UseContext) -> Action:
		return null

class FixedBehavior extends UseBehavior:
	var lbl: String = "fixed"
	func resolve(_ctx: UseContext) -> Action:
		return Action.new(lbl, func() -> void: pass)

# A body Node made damageable by an Interactable child carrying a HealthAspect.
# Not added to a SceneTree, so index the aspects manually (no _ready fires).
func _target_with_health(max_hp: float) -> Node:
	var target := Node.new()
	var interactable = InteractableScript.new()
	var health: HealthAspect = HealthAspectScript.new()
	health.max_health = max_hp
	health.current = max_hp
	interactable.aspects = [health] as Array[Aspect]
	target.add_child(interactable)
	interactable._index_aspects()
	return target

func _health_of(body: Node) -> HealthAspect:
	return Interactable.of(body).aspect(&"health") as HealthAspect

func test_melee_null_without_target() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	b.interaction = Strike.new()
	var ctx := UseContext.new()
	check(b.resolve(ctx) == null, "melee is null with no target")

func test_melee_null_when_target_cannot_receive() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	b.interaction = Strike.new()
	var ctx := UseContext.new()
	ctx.target = Node.new()
	check(b.resolve(ctx) == null, "melee is null when target has no interactable")
	ctx.target.free()

func test_melee_label_from_target() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	var s := Strike.new(); s.damage = 2.0
	b.interaction = s
	var target := _target_with_health(10.0)
	var ctx := UseContext.new(); ctx.target = target
	var a := b.resolve(ctx)
	check(a != null, "melee resolves to an action")
	eq(a.label, "Hit", "label comes from the target aspect")
	target.free()

func test_melee_execute_applies_strike() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	var s := Strike.new(); s.damage = 2.0
	b.interaction = s
	var target := _target_with_health(10.0)
	var health := _health_of(target)
	var ctx := UseContext.new(); ctx.target = target
	b.resolve(ctx).execute()
	eq(health.current, 8.0, "execute applies the strike to the target")
	target.free()

func test_self_null_without_user_receiver() -> void:
	var b: SelfBehavior = SelfScript.new()
	b.interaction = Heal.new()
	var ctx := UseContext.new()
	ctx.user = Node.new()
	check(b.resolve(ctx) == null, "self is null when user has no interactable")
	ctx.user.free()

func test_self_heals_user() -> void:
	var b: SelfBehavior = SelfScript.new()
	var heal := Heal.new(); heal.amount = 3.0
	b.interaction = heal
	b.verb = "Heal"
	var user := _target_with_health(10.0)
	var health := _health_of(user)
	health.current = 4.0
	var ctx := UseContext.new(); ctx.user = user
	var a := b.resolve(ctx)
	eq(a.label, "Heal", "self behavior names its own action")
	a.execute()
	eq(health.current, 7.0, "self execute heals the user")
	user.free()

func test_grab_null_when_target_not_item() -> void:
	var b: GrabBehavior = GrabScript.new()
	var ctx := UseContext.new()
	ctx.target = Node.new()
	ctx.hand = SlotScript.new()
	check(b.resolve(ctx) == null, "grab is null when target is not an item")
	ctx.target.free(); ctx.hand.free()

func test_grab_resolves_for_free_item() -> void:
	var b: GrabBehavior = GrabScript.new()
	var item = ItemScript.new()
	var hand = SlotScript.new()
	var ctx := UseContext.new()
	ctx.target = item
	ctx.hand = hand
	var a := b.resolve(ctx)
	check(a != null, "grab resolves for a free item")
	eq(a.label, "Grab", "grab label")
	item.free(); hand.free()

func test_grab_swaps_when_hand_occupied() -> void:
	var b: GrabBehavior = GrabScript.new()
	var item = ItemScript.new()
	var held = ItemScript.new()
	var hand = SlotScript.new()
	hand.assigned = held
	var ctx := UseContext.new()
	ctx.target = item
	ctx.hand = hand
	var a := b.resolve(ctx)
	check(a != null, "grab resolves (as a swap) when the hand already holds something")
	eq(a.label, "Swap", "occupied hand labels the action Swap")
	item.free(); held.free(); hand.free()

func test_strength_melee_scales_damage() -> void:
	var b: StrengthMeleeBehavior = StrengthMeleeScript.new()
	var user: Actor = ActorScript.new()
	user.strength = 2.0
	var implement := RigidBody3D.new()
	implement.mass = 3.0
	var target := _target_with_health(20.0)
	var health := _health_of(target)
	var ctx := UseContext.new()
	ctx.user = user
	ctx.implement = implement
	ctx.target = target
	var a := b.resolve(ctx)
	check(a != null, "strength melee resolves against a damageable target")
	eq(a.label, "Hit", "melee strike is labelled by the target")
	a.execute()
	eq(health.current, 14.0, "damage = mass * strength = 6")
	user.free(); implement.free(); target.free()

func test_strength_melee_unarmed_uses_fallback_mass() -> void:
	var b: StrengthMeleeBehavior = StrengthMeleeScript.new()
	b.unarmed_mass = 2.0
	var user: Actor = ActorScript.new()
	user.strength = 3.0
	var target := _target_with_health(20.0)
	var health := _health_of(target)
	var ctx := UseContext.new()
	ctx.user = user
	ctx.implement = null
	ctx.target = target
	b.resolve(ctx).execute()
	eq(health.current, 14.0, "unarmed damage = unarmed_mass * strength = 6")
	user.free(); target.free()

func test_ranged_resolves_without_target() -> void:
	var b: RangedBehavior = RangedScript.new()
	b.interaction = Strike.new()
	b.verb = "Fire"
	var a := b.resolve(UseContext.new())
	check(a != null, "ranged resolves regardless of target")
	eq(a.label, "Fire", "ranged names its own action")

func test_sequence_returns_first_resolvable() -> void:
	var seq: SequenceBehavior = SequenceScript.new()
	var second := FixedBehavior.new(); second.lbl = "second"
	seq.behaviors = [NullBehavior.new(), second] as Array[UseBehavior]
	var a := seq.resolve(UseContext.new())
	check(a != null, "sequence resolves when a later behavior can act")
	eq(a.label, "second", "sequence returns the first non-null action")

func test_sequence_null_when_none_resolve() -> void:
	var seq: SequenceBehavior = SequenceScript.new()
	seq.behaviors = [NullBehavior.new(), NullBehavior.new()] as Array[UseBehavior]
	check(seq.resolve(UseContext.new()) == null, "sequence null when nothing resolves")

func test_sequence_skips_null_entries() -> void:
	var seq: SequenceBehavior = SequenceScript.new()
	var b := FixedBehavior.new(); b.lbl = "x"
	seq.behaviors = [null, b] as Array[UseBehavior]
	eq(seq.resolve(UseContext.new()).label, "x", "null entries are skipped")

func _actor_with_default(verb: StringName, behavior: UseBehavior) -> Actor:
	var user: Actor = ActorScript.new()
	var at: ActorType = ActorTypeScript.new()
	at.default_behaviors = {verb: behavior} as Dictionary[StringName, UseBehavior]
	user.actor_type = at
	return user

func _item_with_use(behavior: UseBehavior) -> Item:
	var item: Item = ItemScript.new()
	var it: ItemType = ItemTypeScript.new()
	it.use_behaviors = {&"use": behavior} as Dictionary[StringName, UseBehavior]
	item.item_type = it
	return item

func test_resolve_verb_uses_actor_default_bare_hand() -> void:
	var d := FixedBehavior.new(); d.lbl = "actor"
	var user := _actor_with_default(&"use", d)
	var ctx := UseContext.new(); ctx.user = user; ctx.implement = null
	eq(user.resolve_verb(&"use", ctx).label, "actor", "bare hand uses actor default")
	user.free()

func test_resolve_verb_prefers_item_over_actor() -> void:
	var d := FixedBehavior.new(); d.lbl = "actor"
	var user := _actor_with_default(&"use", d)
	var item_b := FixedBehavior.new(); item_b.lbl = "item"
	var item := _item_with_use(item_b)
	var ctx := UseContext.new(); ctx.user = user; ctx.implement = item
	eq(user.resolve_verb(&"use", ctx).label, "item", "held item's behavior wins over actor default")
	item.free(); user.free()

func test_resolve_verb_falls_back_when_item_cannot_act() -> void:
	var d := FixedBehavior.new(); d.lbl = "actor"
	var user := _actor_with_default(&"use", d)
	var item := _item_with_use(NullBehavior.new())
	var ctx := UseContext.new(); ctx.user = user; ctx.implement = item
	eq(user.resolve_verb(&"use", ctx).label, "actor", "falls back to actor default when item can't act")
	item.free(); user.free()
