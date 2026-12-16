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

@export var mode: ConsoleMode = ConsoleMode.DOCK:
	set(v):
		if mode != v:
			mode = v
			emit_changed()
@export var edge: WindowEdge = WindowEdge.BOTTOM:
	set(v):
		if edge != v:
			edge = v
			emit_changed()
@export var canvas_layer: int = RenderingServer.CANVAS_ITEM_Z_MAX:
	set(v):
		if canvas_layer != v:
			canvas_layer = v
			emit_changed()
@export var is_mobile: bool = false:
	set(v):
		if is_mobile != v:
			is_mobile = v
			emit_changed()

@export_range(0.5, 3.0, 0.05) var font_scale := 1.0:
	set(v):
		v = clampf(v, 0.5, 3.0)
		if not is_equal_approx(font_scale, v):
			font_scale = v
			emit_changed()
@export_range(0.5, 3.0, 0.05) var space_scale := 1.0:
	set(v):
		v = clampf(v, 0.5, 3.0)
		if not is_equal_approx(space_scale, v):
			space_scale = v
			emit_changed()
@export_range(0.5, 3.0, 0.05) var log_font_scale := 1.0:
	set(v):
		v = clampf(v, 0.5, 3.0)
		if not is_equal_approx(log_font_scale, v):
			log_font_scale = v
			emit_changed()

@export var console: Resource:
	# any console resource
	set(v):
		if console == v:
			return
		if console:
			console.changed.disconnect(emit_changed)
		console = v
		if console:
			console.changed.connect(emit_changed)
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
