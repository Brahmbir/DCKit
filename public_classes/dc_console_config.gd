class_name DCConsoleConfig
extends Resource

@export var bg_color: Color = Color("181825")
@export_range(0.5, 3.0, 0.05) var font_scale := 1.0
@export_range(0.5, 3.0, 0.05) var space_scale := 1.0
@export_range(0.5, 3.0, 0.05) var log_font_scale := 1.0


func copy_scales_from(other: DCConsoleConfig) -> void: # kept across console swaps
	font_scale = other.font_scale
	space_scale = other.space_scale
	log_font_scale = other.log_font_scale
