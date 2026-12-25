class_name Sharpen
extends CanvasLayer
## Sharpens the 3D picture after it is stretched to the window. The HUD and the
## menus are drawn on top and stay as they are.

var strength := 0.0  ## 0 to 1.
var _cover := ColorRect.new()
var _material := ShaderMaterial.new()


func _init() -> void:
	layer = -1
	_material.shader = load("res://shaders/sharpen.gdshader")
	_cover.material = _material
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)


## scale: height of the 3D picture compared with the window.
func fit(scale_: float) -> void:
	# A picture drawn at full size needs no help.
	visible = strength > 0.0 and scale_ < 0.99
	_material.set_shader_parameter("strength", strength)
	_material.set_shader_parameter("spread", clampf(1.0 / scale_, 1.0, 2.0))
