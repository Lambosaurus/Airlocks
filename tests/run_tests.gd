extends SceneTree

# Run with: godot --headless --script res://tests/run_tests.gd
# Add each new suite script to SUITES.
const SUITES: Array[Script] = [
	preload("res://tests/test_smoke.gd"),
	preload("res://tests/test_interactions.gd"),
	preload("res://tests/test_interactable.gd"),
	preload("res://tests/test_health_aspect.gd"),
	preload("res://tests/test_behaviors.gd"),
]

func _initialize() -> void:
	var total := 0
	var failures: Array[String] = []
	for suite_script in SUITES:
		var suite: TestCase = suite_script.new()
		for method in suite.get_method_list():
			var mname := String(method.name)
			if not mname.begins_with("test_"):
				continue
			total += 1
			suite._current = mname
			suite.callv(mname, [])
		failures.append_array(suite.failures)
	print("\n== %d tests run, %d failed ==" % [total, failures.size()])
	for f in failures:
		print("FAIL ", f)
	quit(1 if failures.size() > 0 else 0)
