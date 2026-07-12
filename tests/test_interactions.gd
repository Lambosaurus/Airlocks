extends TestCase

func test_strike_carries_damage() -> void:
	var s := Strike.new()
	s.damage = 4.0
	eq(s.damage, 4.0, "strike stores damage")

func test_heal_carries_amount() -> void:
	var h := Heal.new()
	h.amount = 2.5
	eq(h.amount, 2.5, "heal stores amount")

func test_affordance_execute_runs_action() -> void:
	var flag := [false]
	var a := Affordance.new("Do it", func() -> void: flag[0] = true)
	eq(a.label, "Do it", "affordance keeps its label")
	a.execute()
	check(flag[0], "execute invokes the action")
