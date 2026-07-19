extends Node

# Headless test runner. Run as a SCENE (not --script) so project autoloads
# (NodeManager, NetworkService, ...) are registered and scripts that reference
# them — e.g. slot.gd — compile and instantiate:
#   godot --headless res://tests/run_tests.tscn
# Add each new suite script to SUITES.
const SUITES: Array[Script] = [
	preload("res://tests/test_smoke.gd"),
	preload("res://tests/test_interactions.gd"),
	preload("res://tests/test_interactable.gd"),
	preload("res://tests/test_health_aspect.gd"),
	preload("res://tests/test_behaviors.gd"),
]

func _ready() -> void:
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
	get_tree().quit(1 if failures.size() > 0 else 0)
