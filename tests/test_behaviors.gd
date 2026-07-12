extends TestCase

const MeleeScript := preload("res://items/behaviors/melee_behavior.gd")
const SelfScript := preload("res://items/behaviors/self_behavior.gd")
const HealthScript := preload("res://actors/health.gd")

func _target_with_health(max_hp: float) -> Node:
	var target := Node.new()
	var health: Health = HealthScript.new()
	health.max_health = max_hp
	health.current = max_hp
	target.add_child(health)
	return target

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
	check(b.resolve(ctx) == null, "melee is null when target has no receiver")
	ctx.target.free()

func test_melee_label_from_target() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	var s := Strike.new(); s.damage = 2.0
	b.interaction = s
	var target := _target_with_health(10.0)
	var ctx := UseContext.new(); ctx.target = target
	var a := b.resolve(ctx)
	check(a != null, "melee resolves to an affordance")
	eq(a.label, "Hit", "label comes from the target receiver")
	target.free()

func test_melee_execute_applies_strike() -> void:
	var b: MeleeBehavior = MeleeScript.new()
	var s := Strike.new(); s.damage = 2.0
	b.interaction = s
	var target := _target_with_health(10.0)
	var health: Health = target.get_child(0)
	var ctx := UseContext.new(); ctx.target = target
	b.resolve(ctx).execute()
	eq(health.current, 8.0, "execute applies the strike to the target")
	target.free()

func test_self_null_without_user_receiver() -> void:
	var b: SelfBehavior = SelfScript.new()
	b.interaction = Heal.new()
	var ctx := UseContext.new()
	ctx.user = Node.new()
	check(b.resolve(ctx) == null, "self is null when user has no receiver")
	ctx.user.free()

func test_self_heals_user() -> void:
	var b: SelfBehavior = SelfScript.new()
	var heal := Heal.new(); heal.amount = 3.0
	b.interaction = heal
	b.verb = "Heal"
	var user := _target_with_health(10.0)
	var health: Health = user.get_child(0)
	health.current = 4.0
	var ctx := UseContext.new(); ctx.user = user
	var a := b.resolve(ctx)
	eq(a.label, "Heal", "self behavior names its own action")
	a.execute()
	eq(health.current, 7.0, "self execute heals the user")
	user.free()
