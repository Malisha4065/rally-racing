class_name Quality
extends RefCounted
## Graphics presets. The choice is remembered between runs.

enum Level { LOW, MEDIUM, HIGH, ULTRA }

const NAMES := ["Low", "Medium", "High", "Ultra"]

## Low and Medium suit a laptop with built-in graphics, High a laptop with a
## small graphics card of its own. Ultra needs a strong one.
## lines: height of the 3D picture before it is stretched to the window, 0 for
## the window's own. Fixed, so full screen costs little more than a window. near / mid / plants: metres where full trees,
## simple trees and undergrowth end. roadside: the same for undergrowth beside
## the road. sharpen: 0 to 1, about 1.6 ms on built-in graphics. trees: metres where distant trees end.
const PRESETS: Array[Dictionary] = [
	{"lines": 450, "msaa": Viewport.MSAA_DISABLED, "ssao": false, "glow": false, "splits": 1,
		"shadow_size": 1024, "shadow_reach": 28.0, "soft": 0, "near": 8.0, "mid": 40.0, "plants": 26.0, "trees": 650.0},
	{"lines": 600, "msaa": Viewport.MSAA_DISABLED, "ssao": false, "glow": false, "splits": 2,
		"shadow_size": 2048, "shadow_reach": 60.0, "soft": 0, "near": 10.0, "mid": 60.0, "plants": 34.0, "roadside": 110.0, "trees": 900.0},
	# All the detail, without the extras that cost most on an MX330: 1080 lines
	# took a third of the frame, SSAO a fifth and MSAA a sixth. A 4096 shadow map
	# took 10 to 20 ms more than a 2048 one, however soft or split up.
	{"lines": 720, "msaa": Viewport.MSAA_DISABLED, "ssao": false, "glow": true, "splits": 2,
		"shadow_size": 2048, "shadow_reach": 120.0, "soft": 1, "sharpen": 0.5, "near": 26.0, "mid": 135.0, "plants": 58.0, "roadside": 160.0, "trees": 1300.0},
	{"lines": 0, "msaa": Viewport.MSAA_4X, "ssao": true, "glow": true, "splits": 4,
		"shadow_size": 8192, "shadow_reach": 190.0, "soft": 3, "near": 42.0, "mid": 200.0, "plants": 78.0, "roadside": 240.0, "trees": 1600.0},
]


static func saved() -> Level:
	return clampi(Settings.read("graphics", "quality", Level.MEDIUM), 0, Level.size() - 1) as Level


static func save(level: Level) -> void:
	Settings.write("graphics", "quality", level)


## Call again when the window changes size.
static func fit_window(level: Level, view: Viewport) -> void:
	view.scaling_3d_scale = render_scale(level, view.get_window().size.y)


static func render_scale(level: Level, window_height: int) -> float:
	var lines: int = PRESETS[level].lines
	return 1.0 if lines == 0 else clampf(float(lines) / maxi(window_height, 1), 0.25, 1.0)


static func apply(level: Level, view: Viewport, sky: DaySky, terrain: Terrain, forest: Forest) -> void:
	var preset := PRESETS[level]
	# FSR sharpening looks little better here and takes a quarter of the frame
	# on built-in graphics. Drawing more real pixels is the better deal.
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	fit_window(level, view)
	view.msaa_3d = preset.msaa
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level in [Level.MEDIUM, Level.HIGH] \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	sky.environment.ssao_enabled = preset.ssao
	sky.environment.glow_enabled = preset.glow
	sky.set_shadows(preset.splits, preset.shadow_reach)
	# Shadows that soften with distance are for Ultra only.
	sky.sun.light_angular_distance = 0.5 if preset.soft >= 2 else 0.0
	RenderingServer.directional_shadow_atlas_set_size(preset.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(preset.soft)
	# Low draws coarser hills further out.
	terrain.split = 0.6 if level == Level.LOW else 1.0
	forest.set_ranges(preset.near, preset.mid, preset.plants, preset.trees, preset.get("roadside", 0.0),
			preset.shadow_reach)
