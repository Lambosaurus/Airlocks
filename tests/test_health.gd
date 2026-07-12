extends TestCase

const HealthScript := preload("res://actors/health.gd")

func _make(max_hp: float) -> Health:
	var h: Health = HealthScript.new()
	h.max_health = max_hp
	h.current = max_hp
	return h

func test_strike_reduces_current() -> void:
	var h := _make(10.0)
	var s := Strike.new(); s.damage = 3.0
	h.receive(s, UseContext.new())
	eq(h.current, 7.0, "strike reduces current by damage")
	h.free()

func test_current_clamps_at_zero() -> void:
	var h := _make(5.0)
	var s := Strike.new(); s.damage = 99.0
	h.receive(s, UseContext.new())
	eq(h.current, 0.0, "current never goes below zero")
	h.free()

func test_died_emits_at_zero() -> void:
	var h := _make(4.0)
	var fired := [false]
	h.died.connect(func() -> void: fired[0] = true)
	var s := Strike.new(); s.damage = 4.0
	h.receive(s, UseContext.new())
	check(fired[0], "died emits when current reaches zero")
	h.free()

func test_heal_increases_current() -> void:
	var h := _make(10.0); h.current = 4.0
	var heal := Heal.new(); heal.amount = 3.0
	h.receive(heal, UseContext.new())
	eq(h.current, 7.0, "heal increases current by amount")
	h.free()

func test_heal_clamps_at_max() -> void:
	var h := _make(10.0); h.current = 9.0
	var heal := Heal.new(); heal.amount = 5.0
	h.receive(heal, UseContext.new())
	eq(h.current, 10.0, "heal never exceeds max_health")
	h.free()

func test_preview_labels() -> void:
	var h := _make(10.0)
	eq(h.preview(Strike.new()), "Hit", "strike label")
	eq(h.preview(Heal.new()), "Heal", "heal label")
	eq(h.preview(Wrench.new()), "", "unhandled interaction is empty")
	h.free()
