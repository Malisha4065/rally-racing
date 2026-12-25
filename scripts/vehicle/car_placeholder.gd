class_name CarPlaceholder
extends Node3D
## Simple stand-in body and wheels until the Blender model exists.


func _init(car: Car) -> void:
	var spec := car.spec
	var size := spec.body_size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.75, 0.12, 0.06)
	paint.metallic = 0.3
	paint.roughness = 0.35
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.03, 0.04, 0.05)
	glass.roughness = 0.1
	_add_box(Vector3(size.x, size.y * 0.42, size.z), Vector3(0, size.y * 0.43, 0), paint)
	_add_box(Vector3(size.x * 0.8, size.y * 0.32, size.z * 0.48), Vector3(0, size.y * 0.8, 0.25), glass)
	_add_box(Vector3(size.x * 0.78, 0.04, size.z * 0.4), Vector3(0, size.y * 0.97, 0.25), paint)
	_add_box(Vector3(size.x * 0.9, 0.04, 0.35), Vector3(0, size.y * 1.05, size.z * 0.46), paint)

	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.04, 0.04, 0.04)
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(0.85, 0.85, 0.82)
	for wheel in car.wheels:
		var holder := Node3D.new()
		var tyre := CylinderMesh.new()
		tyre.top_radius = spec.wheel_radius
		tyre.bottom_radius = spec.wheel_radius
		tyre.height = spec.wheel_width
		_add_mesh(holder, tyre, Vector3.ZERO, rubber).rotation.z = PI / 2
		var spokes := BoxMesh.new()
		spokes.size = Vector3(spec.wheel_width + 0.02, spec.wheel_radius * 1.3, 0.09)
		_add_mesh(holder, spokes, Vector3.ZERO, rim)
		wheel.visual = holder
		add_child(holder)


func _add_box(size: Vector3, at: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add_mesh(self, box, at, material)


func _add_mesh(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, material: Material) -> MeshInstance3D:
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
