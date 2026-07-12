extends StaticBody3D

# Demo interactable: goes translucent when its Wrenchable is disconnected.
@export var mesh: GeometryInstance3D
@onready var _wrenchable: Wrenchable = $Wrenchable

func _ready() -> void:
	_wrenchable.disconnected.connect(_on_disconnected)

func _on_disconnected() -> void:
	if mesh:
		mesh.transparency = 0.6
