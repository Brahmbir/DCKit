class_name DCUIConfig
extends Resource

enum ConsoleMode {
	DOCK,
	WINDOW,
}
enum WindowEdge {
	LEFT,
	RIGHT,
	TOP,
	BOTTOM,
}

@export var mode: ConsoleMode = ConsoleMode.DOCK
@export var edge: WindowEdge = WindowEdge.BOTTOM
@export var canvas_layer: int = 1
@export var bg_color: Color = Color("181825")
@export var is_mobile: bool = false

@export_range(0.5, 3.0, 0.05) var font_scale: float = 1.0
@export_range(0.5, 3.0, 0.05) var space_scale: float = 1.0
@export_range(0.5, 3.0, 0.05) var log_font_scale: float = 1.0


func duplicate_clean() -> DCUIConfig:
	return duplicate(true) as DCUIConfig


class SurfaceColors extends RefCounted: # idea on how to implement it
	var background: Color = Color("181825")
	var surface: Color = Color("1e1e2e")
	var border: Color = Color("313244")
	var accent: Color = Color("89b4fa")
