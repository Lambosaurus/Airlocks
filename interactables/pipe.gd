extends StaticBody3D

# Demo interactable: goes translucent when its wrench aspect is disconnected.
# apply() runs server-side; _disconnect.rpc() fans the visual out to every peer.
@export var mesh: GeometryInstance3D

func _ready() -> void:
	var interactable := Interactable.of(self)
	var wrench := interactable.aspect(&"wrench") as WrenchAspect if interactable else null
	if wrench:
		wrench.disconnected.connect(_on_disconnected)

func _on_disconnected() -> void:
	_disconnect.rpc()

@rpc("call_local", "reliable")
func _disconnect() -> void:
	if mesh:
		mesh.transparency = 0.6
