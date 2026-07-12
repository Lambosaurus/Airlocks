class_name TestCase
extends RefCounted

# Minimal assertion base for the headless runner. Suites extend this and define
# test_* methods; failures are collected (not fatal) so every test still runs.
var failures: Array[String] = []
var _current: String = ""

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append("%s: %s" % [_current, message])

func eq(actual: Variant, expected: Variant, message: String = "") -> void:
	check(actual == expected, "%s (got %s, expected %s)" % [message, actual, expected])
