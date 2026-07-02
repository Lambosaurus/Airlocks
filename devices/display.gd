extends Node3D

@export var width = 0.3
@export var height = 0.2

@export var feed: SubViewport:
	set(value):
		feed = value
		update_viewport_texture()
@onready var mesh := $Panel as MeshInstance3D

var material = StandardMaterial3D.new()

func _ready():
	mesh.material_override = material

func update_viewport_texture():
	material.emission_enabled = true
	#material.emission = Color.WHITE
	material.albedo_texture = feed.get_texture()
