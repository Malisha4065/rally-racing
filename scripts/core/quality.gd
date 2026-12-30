class_name Quality
extends RefCounted
## Graphics presets. The choice is remembered between runs.

enum Level { LOW, MEDIUM, HIGH, ULTRA }

const NAMES := ["Low", "Medium", "High", "Ultra"]

## Heights to draw the 3D picture at before it is stretched to the window, 0 for
## the window's own. Fixed, so full screen costs little more than a window.
const LINES := [450, 600, 720, 900, 0]
const LINES_NAMES := ["450 lines", "600 lines", "720 lines", "900 lines", "Full"]
const SMOOTHING_NAMES := ["Off", "FXAA", "MSAA 2x", "MSAA 4x"]
const SPRAY_NAMES := ["Off", "Some", "Most", "All"]
const SPRAY := [0.0, 0.4, 0.75, 1.0]  ## Share of the dust and snow from the wheels.
const SHADOW_NAMES := ["Off", "Low", "Medium", "High", "Ultra"]
## size: of the shadow map. It costs far more than how soft or split up it is:
## 4096 took 10 to 20 ms more than 2048 on an MX330. reach: metres.
const SHADOWS: Array[Dictionary] = [
	{"splits": 1, "size": 256, "reach": 0.0, "soft": 0},
	{"splits": 1, "size": 1024, "reach": 28.0, "soft": 0},
	{"splits": 2, "size": 2048, "reach": 60.0, "soft": 0},
	{"splits": 2, "size": 2048, "reach": 120.0, "soft": 1},
	{"splits": 4, "size": 8192, "reach": 190.0, "soft": 3},
]

## Settings a player can change apart from the preset.
const PARTS := ["lines", "shadows", "smoothing", "contact", "spray", "blur"]

## Low and Medium suit a laptop with built-in graphics, High a laptop with a
## small graphics card of its own. Ultra needs a strong one.
## lines, shadows, smoothing and spray are places in the lists above. contact: soft
## shading in corners (SSAO), a fifth of the frame on an MX330. blur: of the road
## close to the chase view.
## near / mid / plants: metres where full trees, simple trees and undergrowth
## end. roadside: the same for undergrowth beside the road. trees: metres where
## distant trees end. flakes and veils: falling and blowing snow. sharpen: 0 to 1, about 1.6 ms on built-in graphics.
const PRESETS: Array[Dictionary] = [
	{"lines": 0, "shadows": 1, "smoothing": 0, "contact": 0, "spray": 1, "blur": 0, "glow": false,
		"near": 8.0, "mid": 40.0, "plants": 26.0, "roadside": 0.0, "trees": 650.0,
		"flakes": 700, "veils": 0},
	{"lines": 1, "shadows": 2, "smoothing": 1, "contact": 0, "spray": 2, "blur": 0, "glow": false,
		"near": 10.0, "mid": 60.0, "plants": 34.0, "roadside": 110.0, "trees": 900.0,
		"flakes": 1500, "veils": 20},
	{"lines": 2, "shadows": 3, "smoothing": 1, "contact": 0, "spray": 2, "blur": 1, "glow": true, "sharpen": 0.5,
		"near": 26.0, "mid": 135.0, "plants": 58.0, "roadside": 160.0, "trees": 1300.0,
		"flakes": 2800, "veils": 40},
	{"lines": 4, "shadows": 4, "smoothing": 3, "contact": 1, "spray": 3, "blur": 1, "glow": true,
		"near": 42.0, "mid": 200.0, "plants": 78.0, "roadside": 240.0, "trees": 1600.0,
		"flakes": 4200, "veils": 60},
]


static func saved() -> Level:
	return clampi(Settings.read("graphics", "quality", Level.MEDIUM), 0, Level.size() - 1) as Level


## Chooses a preset, which puts its own parts back.
static func save(level: Level) -> void:
	Settings.write("graphics", "quality", level)
	for part: String in PARTS:
		Settings.write("graphics", part, -1)


## Changes one part and leaves the rest of the preset alone.
static func save_part(part: String, value: int) -> void:
	Settings.write("graphics", part, value)


## What a part is set to: the player's own choice, or else the preset's.
static func part_of(level: Level, part: String) -> int:
	var most: int = {"lines": LINES.size(), "shadows": SHADOWS.size(), "smoothing": SMOOTHING_NAMES.size(), "contact": 2, "blur": 2, "spray": SPRAY.size()}[part]
	var own: int = Settings.read("graphics", part, -1)
	return own if own >= 0 and own < most else PRESETS[level][part]


## "High", or "High, changed" when a part differs from the preset.
static func title(level: Level) -> String:
	var is_own := PARTS.any(func(part: String) -> bool: return part_of(level, part) != PRESETS[level][part])
	return NAMES[level] + (", changed" if is_own else "")


## Call again when the window changes size.
static func fit_window(level: Level, view: Viewport) -> void:
	view.scaling_3d_scale = render_scale(LINES[part_of(level, "lines")], view.get_window().size.y)


static func render_scale(lines: int, window_height: int) -> float:
	return 1.0 if lines == 0 else clampf(float(lines) / maxi(window_height, 1), 0.25, 1.0)


static func apply(level: Level, view: Viewport, sky: DaySky, terrain: Terrain, forest: Forest) -> void:
	var preset := PRESETS[level]
	# FSR sharpening looks little better here and takes a quarter of the frame
	# on built-in graphics. Drawing more real pixels is the better deal.
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	fit_window(level, view)
	var smoothing := part_of(level, "smoothing")
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][smoothing]
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if smoothing == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	sky.environment.ssao_enabled = part_of(level, "contact") == 1
	sky.environment.glow_enabled = preset.glow
	var shadows := SHADOWS[part_of(level, "shadows")]
	sky.sun.shadow_enabled = shadows.reach > 0.0
	if sky.sun.shadow_enabled:
		sky.set_shadows(shadows.splits, shadows.reach)
	# Shadows that soften with distance are for Ultra only.
	sky.sun.light_angular_distance = 0.5 if shadows.soft >= 2 else 0.0
	RenderingServer.directional_shadow_atlas_set_size(shadows.size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(shadows.soft)
	# Low draws coarser hills further out.
	terrain.split = 0.6 if level == Level.LOW else 1.0
	forest.set_ranges(preset.near, preset.mid, preset.plants, preset.trees, preset.roadside, shadows.reach)
