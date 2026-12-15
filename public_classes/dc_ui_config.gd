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
@export var is_mobile: bool = false

@export var console: DCConsoleConfig


func duplicate_clean() -> DCUIConfig:
	return duplicate(true) as DCUIConfig
