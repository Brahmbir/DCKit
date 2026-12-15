class_name DCConsoleConfig
extends Resource

@export var theme := ThemeConfig.new():
	set(v):
		if theme == v:
			return
		if theme:
			theme.changed.disconnect(emit_changed)
		theme = v
		if theme:
			theme.changed.connect(emit_changed)
		emit_changed()


func _init() -> void:
	theme.changed.connect(emit_changed) # the default value skips the setter


class ThemeConfig extends Resource:
	@export_range(0.0, 360.0, 1.0) var hue := 260.0:
		# neutral tint direction
		set(v):
			if not is_equal_approx(hue, v):
				hue = v
				emit_changed()
	@export_range(0.0, 0.05, 0.001) var tint := 0.0:
		# 0 = pure grey (your current look)
		set(v):
			if not is_equal_approx(tint, v):
				tint = v
				emit_changed()
	@export_range(0.0, 360.0, 1.0) var accent_hue := 262.0:
		# prompt, active borders
		set(v):
			if not is_equal_approx(accent_hue, v):
				accent_hue = v
				emit_changed()
	@export_range(0.0, 360.0, 1.0) var success_hue := 150.0:
		# execution, hints
		set(v):
			if not is_equal_approx(success_hue, v):
				success_hue = v
				emit_changed()
	@export_range(0.3, 1.0, 0.01) var opacity := 0.93:
		# console panel alpha
		set(v):
			if not is_equal_approx(opacity, v):
				opacity = v
				emit_changed()
	@export var dark := true:
		set(v):
			if dark != v:
				dark = v
				emit_changed()
