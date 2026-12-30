class_name WheelBlur
extends MeshInstance3D
## Smears the spokes and tread of a wheel that turns too fast for the eye.

const SIDES := 48
const STARTS := 16.0  ## rad/s
const FULL := 52.0

var _shown := 0.0


func _init(spec: CarSpec, look: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := spec.wheel_width * 0.5
	var radius := spec.wheel_radius + 0.003
	_ring(tool, Vector2(-half, radius), Vector2(half, radius), 1.0)
	_ring(tool, Vector2(spec.rim_face, spec.rim_radius * 0.3), Vector2(spec.rim_face, spec.rim_radius), 0.0)
	mesh = tool.commit()
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A band round the axle between two places: x = along the axle, y = out from it.
func _ring(tool: SurfaceTool, from: Vector2, to: Vector2, is_tread: float) -> void:
	for i in SIDES:
		var spots := []
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var angle := TAU * (i + corner.y) / SIDES
			var spot := from.lerp(to, corner.x)
			var out := Vector3(0.0, cos(angle), sin(angle))
			spots.append([Vector3(spot.x, 0, 0) + out * spot.y, out if is_tread > 0.5 else Vector3.RIGHT, Vector2(corner.x, corner.y)])
		# Godot shows the side from which the corners run clockwise.
		var facing: Vector3 = (spots[1][0] - spots[0][0]).cross(spots[2][0] - spots[0][0])
		if facing.dot(spots[0][1]) > 0.0:
			for k in [0, 3]:
				var swap: Array = spots[k + 1]
				spots[k + 1] = spots[k + 2]
				spots[k + 2] = swap
		for spot in spots:
			tool.set_normal(spot[1])
			tool.set_uv(spot[2])
			tool.set_uv2(Vector2(is_tread, 0.0))
			tool.add_vertex(spot[0])


func show_spin(spin: float) -> void:
	var wanted := smoothstep(STARTS, FULL, absf(spin))
	if absf(wanted - _shown) > 0.01 or (wanted == 0.0 and _shown > 0.0):
		_shown = wanted
		set_instance_shader_parameter("blur", wanted)
