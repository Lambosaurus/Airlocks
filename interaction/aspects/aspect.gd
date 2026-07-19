class_name Aspect
extends Resource

# A facet of an entity that can respond to interactions (health, wrenchable, ...).
# Aspects live in an Interactable's `aspects` list. A stateful aspect (e.g.
# HealthAspect) should be resource_local_to_scene so each body instance gets its
# own state, and must declare that state in sync_paths() so the Interactable
# replicates it.

# Stable id for this aspect type. Keys it in the Interactable AND anchors its sync
# paths, so the dict key and the replicated path come from one source and can't
# drift. Override per aspect (e.g. &"health").
func key() -> StringName:
	return &""

# Called once by the Interactable on ready, with the body node as `host`. Lets an
# aspect finish initializing per-instance state that can't be authored (a
# resource has no _ready) — e.g. defaulting current health from max.
func setup(_host: Node) -> void:
	pass

# Tooltip label if this aspect handles `interaction`, else "" (not handled).
func label(_interaction: Interaction) -> String:
	return ""

# Apply the interaction's effect. Runs server-side (execution is authoritative).
# `host` is the body node, for aspects that need scene context / to fan out via
# RPC through their host; simple aspects ignore it.
func apply(_interaction: Interaction, _ctx: UseContext, _host: Node) -> void:
	pass

# Property names (relative to this aspect) whose values must replicate. Stateless
# aspects return []. The Interactable composes full sync paths from these.
func sync_paths() -> Array[StringName]:
	return []
