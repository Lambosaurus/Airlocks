extends TestCase

const InteractableScript := preload("res://interaction/interactable.gd")
const HealthAspectScript := preload("res://interaction/aspects/health_aspect.gd")
const WrenchAspectScript := preload("res://interaction/aspects/wrench_aspect.gd")

# Build a body Node with an Interactable child holding the given aspects. The
# Interactable indexes on _ready, so add it to a tree-less parent and call
# _index_aspects directly (no SceneTree needed for dispatch tests).
func _make(aspects: Array[Aspect]) -> Node:
	var body := Node.new()
	var interactable = InteractableScript.new()
	interactable.aspects = aspects
	body.add_child(interactable)
	interactable._index_aspects()
	return body

func test_of_finds_child_interactable() -> void:
	var body := _make([])
	check(Interactable.of(body) != null, "of() finds the Interactable child")
	body.free()

func test_of_null_for_freed_target() -> void:
	check(Interactable.of(null) == null, "of(null) is safe")

func test_find_returns_handling_aspect() -> void:
	var health: HealthAspect = HealthAspectScript.new()
	var body := _make([health])
	var found := Interactable.of(body).find(Strike.new())
	eq(found, health, "find returns the aspect that handles strike")
	body.free()

func test_find_null_when_unhandled() -> void:
	var body := _make([WrenchAspectScript.new()])
	check(Interactable.of(body).find(Strike.new()) == null, "null when no aspect handles it")
	body.free()

func test_aspect_lookup_by_key() -> void:
	var wrench: WrenchAspect = WrenchAspectScript.new()
	var body := _make([wrench])
	eq(Interactable.of(body).aspect(&"wrench"), wrench, "aspect() keys by aspect.key()")
	check(Interactable.of(body).aspect(&"missing") == null, "aspect() null for absent key")
	body.free()

func test_add_aspect_registers_it() -> void:
	var body := _make([])
	var interactable := Interactable.of(body)
	var health: HealthAspect = HealthAspectScript.new()
	interactable.add_aspect(health)
	eq(interactable.aspect(&"health"), health, "add_aspect registers under its key")
	body.free()
