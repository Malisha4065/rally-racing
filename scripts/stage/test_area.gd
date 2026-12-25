class_name TestArea
extends Node3D
## Flat ground with a jump and bumps, for tuning cars.


func _init(surface := Surface.Type.GRAVEL) -> void:
	var material := StandardMaterial3D.new()
	var checks := GradientTexture2D.new()
	checks.gradient = Gradient.new()
	checks.gradient.colors = [Color(0.36, 0.31, 0.25), Color(0.44, 0.38, 0.31)]
	checks.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	checks.gradient.offsets = [0.0, 0.5]
	material.albedo_texture = checks
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.1
	_add_box(Vector3(12000, 2, 12000), Vector3(0, -1, 0), 0.0, material)
	_add_box(Vector3(8, 1, 14), Vector3(30, 0.1, -120), 7.0, material)
	for i in 12:
		_add_box(Vector3(8, 0.3, 0.9), Vector3(-30, -0.06, -60 - i * 6), 0.0, material)
	set_meta("surface", surface)


func _add_box(size: Vector3, at: Vector3, pitch: float, material: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation_degrees.x = pitch
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.mesh.material = material
	body.add_child(mesh)
	add_child(body)
