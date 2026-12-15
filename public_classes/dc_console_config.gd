class_name DCConsoleConfig
extends Resource

@export var bg_color: Color = Color("181825"):
	set(v):
		if bg_color != v:
			bg_color = v
			emit_changed()

@export var accent: Color = Color("89b4fa"):
	set(v):
		if accent != v:
			accent = v
			emit_changed()
@export var show_line_numbers: bool = true:
	set(v):
		if show_line_numbers != v:
			show_line_numbers = v
			emit_changed()
# Console's share of the screen. x: left/right dock, y: top/bottom dock.
@export var default_split_ratio: Vector2 = Vector2(0.45, 0.65):
	set(v):
		if default_split_ratio != v:
			default_split_ratio = v
			emit_changed()
@export var min_split_ratio: Vector2 = Vector2(0.30, 0.35):
	set(v):
		if min_split_ratio != v:
			min_split_ratio = v
			emit_changed()
