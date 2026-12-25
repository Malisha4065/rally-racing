class_name Quality
extends RefCounted
## Graphics presets. The choice is remembered between runs.

enum Level { LOW, MEDIUM, HIGH, ULTRA }

const NAMES := ["Low", "Medium", "High", "Ultra"]
const FILE := "user://settings.cfg"

## scale: render resolution. near / mid / plants: metres where full trees,
## simple trees and undergrowth end. trees: metres where distant trees end.
const PRESETS: Array[Dictionary] = [
	{"scale": 0.5, "msaa": Viewport.MSAA_DISABLED, "ssao": false, "glow": false, "splits": 1,
		"shadow_size": 1024, "shadow_reach": 28.0, "soft": 0, "near": 8.0, "mid": 40.0, "plants": 26.0, "trees": 650.0},
	{"scale": 0.62, "msaa": Viewport.MSAA_DISABLED, "ssao": false, "glow": false, "splits": 2,
		"shadow_size": 2048, "shadow_reach": 60.0, "soft": 1, "near": 12.0, "mid": 48.0, "plants": 34.0, "trees": 900.0},
	{"scale": 1.0, "msaa": Viewport.MSAA_2X, "ssao": true, "glow": true, "splits": 4,
		"shadow_size": 4096, "shadow_reach": 120.0, "soft": 2, "near": 26.0, "mid": 135.0, "plants": 58.0, "trees": 1300.0},
	{"scale": 1.0, "msaa": Viewport.MSAA_4X, "ssao": true, "glow": true, "splits": 4,
		"shadow_size": 8192, "shadow_reach": 190.0, "soft": 3, "near": 42.0, "mid": 200.0, "plants": 78.0, "trees": 1600.0},
]


static func saved() -> Level:
	var file := ConfigFile.new()
	file.load(FILE)
	return clampi(file.get_value("graphics", "quality", Level.MEDIUM), 0, Level.size() - 1) as Level


static func save(level: Level) -> void:
	var file := ConfigFile.new()
	file.load(FILE)
	file.set_value("graphics", "quality", level)
	file.save(FILE)


static func apply(level: Level, view: Viewport, sky: DaySky, terrain: Terrain, forest: Forest) -> void:
	var preset := PRESETS[level]
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if level == Level.MEDIUM \
			else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = preset.scale
	view.fsr_sharpness = 0.9
	view.msaa_3d = preset.msaa
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level == Level.MEDIUM \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	sky.environment.ssao_enabled = preset.ssao
	sky.environment.glow_enabled = preset.glow
	sky.set_shadows(preset.splits, preset.shadow_reach)
	# Shadows that soften with distance cost a lot, so keep them for High and up.
	sky.sun.light_angular_distance = 0.5 if preset.soft >= 2 else 0.0
	RenderingServer.directional_shadow_atlas_set_size(preset.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(preset.soft)
	# Low draws coarser hills further out.
	terrain.split = 0.6 if level == Level.LOW else 1.0
	forest.set_ranges(preset.near, preset.mid, preset.plants, preset.trees)
