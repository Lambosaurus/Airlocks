extends RemoteTransform3D

@export var target: Node3D
@export var offset: Vector3 = Vector3(0, 0, 0)

func _process(_delta: float) -> void:
	if target:
		# Match position while maintaining your desired offset distance
		global_position = target.global_position + offset
