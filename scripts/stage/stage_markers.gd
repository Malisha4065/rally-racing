class_name StageMarkers
extends Node3D
## Start and finish arches, and boards beside the road at each split.

const NAVY := Color("16325c")
const ORANGE := Color("f0742b")
const LEG := Vector3(0.75, 4.3, 0.75)

var _path: StagePath


func _init(path: StagePath) -> void:
	_path = path
	_add_arch(path.start_distance() + 3.2, "START", NAVY)
	_add_arch(path.finish_distance(), "FINISH", ORANGE)
	for i in StageRun.SPLITS.size():
		var at := lerpf(path.start_distance(), path.finish_distance(), StageRun.SPLITS[i])
		for side: int in [-1, 1]:
			_add_board(at, side, "SPLIT %d" % (i + 1))


func _add_arch(distance: float, title: String, color: Color) -> void:
	var pose := _path.pose(distance)
	var flat := Basis.looking_at(Vector3(-pose.basis.z.x, 0, -pose.basis.z.z).normalized())
	var reach := _path.def.half_width + 1.35
	var top := pose.origin.y + LEG.y
	for side: int in [-1, 1]:
		var foot := pose.origin + flat.x * reach * side
		var ground := _path.ground(foot.x, foot.z).x - 0.3
		var height := top - ground
		_add_box(Transform3D(flat, Vector3(foot.x, ground + height * 0.5, foot.z)), Vector3(LEG.x, height, LEG.z), color, true)
	var beam := Transform3D(flat, Vector3(pose.origin.x, top + 0.35, pose.origin.z))
	_add_box(beam, Vector3(reach * 2.0 + LEG.x, 0.95, LEG.z), color, false)
	for back: float in [0.0, PI]:
		var face := beam * Transform3D(Basis(Vector3.UP, back), Vector3.ZERO)
		_add_text(face.translated_local(Vector3(0, 0.0, LEG.z * 0.5 + 0.02)), title, 150)
		for side: int in [-1, 1]:
			_add_text(face.translated_local(Vector3(reach * side, -2.3, LEG.z * 0.5 + 0.02)) * Transform3D(
					Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), "NORTHERN GRAVEL CUP", 52)


func _add_board(distance: float, side: int, title: String) -> void:
	var pose := _path.pose(distance)
	var flat := Basis.looking_at(Vector3(-pose.basis.z.x, 0, -pose.basis.z.z).normalized())
	var foot := pose.origin + flat.x * (_path.def.half_width + 1.3) * side
	foot.y = _path.ground(foot.x, foot.z).x
	_add_box(Transform3D(flat, foot + Vector3.UP * 0.5), Vector3(0.07, 1.2, 0.07), Color(0.75, 0.75, 0.75), false)
	var board := Transform3D(flat, foot + Vector3.UP * 1.35)
	_add_box(board, Vector3(1.15, 0.62, 0.04), Color("d8b21e"), false)
	_add_text(board.translated_local(Vector3(0, 0, 0.03)), title, 58, Color(0.05, 0.05, 0.05))


func _add_box(at: Transform3D, size: Vector3, color: Color, solid: bool) -> void:
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.55
	box.mesh.material = material
	box.transform = at
	add_child(box)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = Forest.TRUNK_LAYER
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
		body.add_child(shape)
		body.transform = at
		add_child(body)


func _add_text(at: Transform3D, words: String, size: int, color := Color.WHITE) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = size
	label.pixel_size = 0.0052
	label.outline_size = 0
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.transform = at
	add_child(label)
