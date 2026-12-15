class_name DCConsoleConfig
extends Resource

enum ThemeMode {
	DARK,
	LIGHT,
	SYSTEM,
}
enum Level {
	LOW,
	NORMAL,
	HIGH,
}
enum Saturation {
	MUTED,
	NORMAL,
	VIBRANT,
}
enum Temperature {
	NEUTRAL,
	COOL,
	WARM,
}
enum FontSize {
	SMALL,
	NORMAL,
	LARGE,
}

const _AUTO := [
	"text_primary",
	"text_secondary",
	"text_muted",
	"accent_hover",
	"accent_pressed",
	"accent_background",
	"selection",
]

@export_group("General")
@export var theme_mode: ThemeMode = ThemeMode.SYSTEM:
	set(v):
		if theme_mode != v:
			theme_mode = v
			emit_changed()
@export var accent_color := Color("4d88ff"):
	set(v):
		if accent_color != v:
			accent_color = v
			emit_changed() # Blue
@export var contrast: Level = Level.NORMAL:
	set(v):
		if contrast != v:
			contrast = v
			emit_changed()
@export var saturation: Saturation = Saturation.NORMAL:
	set(v):
		if saturation != v:
			saturation = v
			emit_changed()

@export_group("Background & Appearance")
@export_range(0, 100, 1, "suffix:%") var panel_opacity := 90:
	set(v):
		if panel_opacity != v:
			panel_opacity = v
			emit_changed()
@export var background_temperature: Temperature = Temperature.NEUTRAL:
	set(v):
		if background_temperature != v:
			background_temperature = v
			emit_changed()
@export_range(0, 100, 1, "suffix:%") var surface_opacity := 95:
	set(v):
		if surface_opacity != v:
			surface_opacity = v
			emit_changed()
@export var border_visibility: Level = Level.NORMAL:
	set(v):
		if border_visibility != v:
			border_visibility = v
			emit_changed()

@export_group("Typography")
@export var text_primary := AutoColor.new():
	set(v):
		text_primary = _adopt(text_primary, v)
@export var text_secondary := AutoColor.new():
	set(v):
		text_secondary = _adopt(text_secondary, v)
@export var text_muted := AutoColor.new():
	set(v):
		text_muted = _adopt(text_muted, v)
@export var font_size: FontSize = FontSize.NORMAL:
	set(v):
		if font_size != v:
			font_size = v
			emit_changed()
@export var font_family: Font = null:
	set(v):
		if font_family != v:
			font_family = v
			emit_changed() # null = Default

@export_group("Accent Colours")
@export var accent_hover := AutoColor.new():
	set(v):
		accent_hover = _adopt(accent_hover, v)
@export var accent_pressed := AutoColor.new():
	set(v):
		accent_pressed = _adopt(accent_pressed, v)
@export var accent_background := AutoColor.new():
	set(v):
		accent_background = _adopt(accent_background, v)
@export var selection := AutoColor.new():
	set(v):
		selection = _adopt(selection, v)

@export_group("Semantic Colours")
@export var success_color := Color("50fa7b"):
	set(v):
		if success_color != v:
			success_color = v
			emit_changed() # Green
@export var warning_color := Color("f59e0b"):
	set(v):
		if warning_color != v:
			warning_color = v
			emit_changed() # Amber
@export var error_color := Color("f28b82"):
	set(v):
		if error_color != v:
			error_color = v
			emit_changed() # Red
@export var info_color := Color("3b82f6"):
	set(v):
		if info_color != v:
			info_color = v
			emit_changed() # Blue
@export var debug_color := Color("9ca3af"):
	set(v):
		if debug_color != v:
			debug_color = v
			emit_changed() # Grey


func _init() -> void:
	for n in _AUTO: # default values skip their setters
		get(n).changed.connect(emit_changed)


func _adopt(old: AutoColor, new: AutoColor) -> AutoColor:
	if old:
		old.changed.disconnect(emit_changed)
	if new:
		new.changed.connect(emit_changed)
	emit_changed()
	return new


## "Auto" = derived from the theme; "Custom" = your colour.
class AutoColor extends Resource:
	@export var custom := false:
		set(v):
			if custom != v:
				custom = v
				emit_changed()
	@export var color := Color.WHITE:
		set(v):
			if color != v:
				color = v
				emit_changed()


	func use(c: Color) -> void:
		color = c
		custom = true


	func auto() -> void:
		custom = false


	static func pick(ac: AutoColor, fallback: Color) -> Color:
		return ac.color if ac and ac.custom else fallback
