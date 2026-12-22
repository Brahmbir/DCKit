class_name DCConsoleConfig
extends Resource

enum Mode {
	DARK,
	LIGHT,
	SYSTEM,
}
enum Neutral {
	GRAY,
	SLATE,
	STONE,
} # pure / cool / warm greys
enum Level {
	LOW,
	NORMAL,
	HIGH,
}

@export_group("Theme")
@export var mode := Mode.DARK:
	set(v):
		if v == mode:
			return
		mode = v
		emit_changed()
@export var primary := Color("4d88ff"):
	## brand colour: selection, focus, active rows, hovers
	set(v):
		if v == primary:
			return
		primary = v
		emit_changed()
@export var neutral := Neutral.GRAY:
	## tint of backgrounds, borders and text
	set(v):
		if v == neutral:
			return
		neutral = v
		emit_changed()
@export var contrast := Level.NORMAL:
	set(v):
		if v == contrast:
			return
		contrast = v
		emit_changed()
@export_range(0, 100, 1, "suffix:%") var opacity := 75:
	## console background only; every layer above stays solid
	set(v):
		if v == opacity:
			return
		opacity = v
		emit_changed()
@export var borders := Level.NORMAL:
	set(v):
		if v == borders:
			return
		borders = v
		emit_changed()

@export_group("Status")
@export var success := Color("50fa7b"):
	set(v):
		if v == success:
			return
		success = v
		emit_changed()
@export var warning := Color("f59e0b"):
	set(v):
		if v == warning:
			return
		warning = v
		emit_changed()
@export var danger := Color("f28b82"):
	set(v):
		if v == danger:
			return
		danger = v
		emit_changed()
@export var info := Color("3b82f6"):
	set(v):
		if v == info:
			return
		info = v
		emit_changed()

@export_group("Font")
@export var font: Font = null:
	## null = default
	set(v):
		if v == font:
			return
		font = v
		emit_changed()

@export_group("Advanced")
@export var overrides: Dictionary = { }:
	## role name -> Color, applied last, e.g. { "surface": Color.BLACK }
	set(v):
		overrides = v.duplicate() if v != null else { } # later edits to the caller's dictionary must not leak in
		emit_changed()
