class_name StageDef
extends Resource
## Recipe for a stage. The same recipe always builds the same road.

@export var display_name := "Hollow Pines"
@export var location := "Pine forest"
@export var seed_value := 4065
@export var length := 10000.0
@export var reversed := false

@export_group("Road")
@export var half_width := 3.1
@export var road_surface := Surface.Type.GRAVEL
@export var verge_surface := Surface.Type.GRASS
## 0 = flowing and fast, 1 = tight and technical.
@export_range(0.0, 1.0) var twistiness := 0.4
@export var crest_spacing := 260.0

@export_group("Terrain")
@export var hill_height := 60.0
@export var hill_size := 1100.0
@export var max_gradient := 0.13
