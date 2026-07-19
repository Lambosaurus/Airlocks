extends TestCase

const HealthAspectScript := preload("res://interaction/aspects/health_aspect.gd")

func _make(max_hp: float) -> HealthAspect:
	var h: HealthAspect = HealthAspectScript.new()
	h.max_health = max_hp
	h.current = max_hp
	return h

func test_strike_reduces_current() -> void:
	var h := _make(10.0)
	var s := Strike.new(); s.damage = 3.0
	h.apply(s, UseContext.new(), null)
	eq(h.current, 7.0, "strike reduces current by damage")

func test_current_clamps_at_zero() -> void:
	var h := _make(5.0)
	var s := Strike.new(); s.damage = 99.0
	h.apply(s, UseContext.new(), null)
	eq(h.current, 0.0, "current never goes below zero")

func test_died_emits_once_at_zero() -> void:
	var h := _make(4.0)
	var count := [0]
	h.died.connect(func() -> void: count[0] += 1)
	var s := Strike.new(); s.damage = 4.0
	h.apply(s, UseContext.new(), null)
	# A second strike in the dying frame must not re-fire death.
	h.apply(s, UseContext.new(), null)
	eq(count[0], 1, "died emits exactly once")

func test_heal_increases_current() -> void:
	var h := _make(10.0); h.current = 4.0
	var heal := Heal.new(); heal.amount = 3.0
	h.apply(heal, UseContext.new(), null)
	eq(h.current, 7.0, "heal increases current by amount")

func test_heal_clamps_at_max() -> void:
	var h := _make(10.0); h.current = 9.0
	var heal := Heal.new(); heal.amount = 5.0
	h.apply(heal, UseContext.new(), null)
	eq(h.current, 10.0, "heal never exceeds max_health")

func test_key_and_labels() -> void:
	var h := _make(10.0)
	eq(h.key(), &"health", "health aspect key")
	eq(h.label(Strike.new()), "Hit", "strike label")
	eq(h.label(Heal.new()), "Heal", "heal label")
	eq(h.label(Wrench.new()), "", "unhandled interaction is empty")

func test_sync_paths() -> void:
	var h := _make(10.0)
	eq(h.sync_paths(), [&"current"], "health syncs its current value")

func test_setup_defaults_current_from_max() -> void:
	var h: HealthAspect = HealthAspectScript.new()
	h.max_health = 7.0
	h.current = 0.0
	h.setup(null)
	eq(h.current, 7.0, "setup fills current from max when left at 0")

func test_setup_keeps_authored_partial_current() -> void:
	var h := _make(10.0); h.current = 4.0
	h.setup(null)
	eq(h.current, 4.0, "setup keeps an authored partial current")
