# Rect2 and Rect2i:  Rect2()  ·  Rect2(rect)  ·  Rect2(position, size)  ·  Rect2(x, y, w, h)
extends "../type_authoring.gd"


static func create_all() -> Array[DCType]:
	return [_create(TYPE_RECT2, TYPE_VECTOR2, false), _create(TYPE_RECT2I, TYPE_VECTOR2I, true)]


static func _create(type: int, vec: int, whole: bool) -> DCType:
	var type_name := type_string(type)
	var vec_name := type_string(vec)
	var def := math_type(
		type_name,
		type,
		(
			"A 2D axis-aligned rectangle defined by a [b]position[/b] and [b]size[/b] %s.\n"
			+ "[color=gray]Negative size is valid — call [b].abs()[/b] to normalise.[/color]"
		)
		% vec_name,
		func(v):
			return [v.position.x, v.position.y, v.size.x, v.size.y],
	)
	zero_form(def, "Zero rectangle — %s(%s.ZERO, %s.ZERO)" % [type_name, vec_name, vec_name])
	same_form(
		def,
		"Convert Rect2/Rect2i",
		part_of(
			type,
			"from",
			"Existing Rect2i or integer-valued Rect2." if whole else "Existing Rect2 or Rect2i.",
			[TYPE_RECT2, TYPE_RECT2I],
		),
	)
	def.signature(
		"Position + size as %s" % vec_name,
		[
			part_of(vec, "position", "Top-left corner of the rectangle."),
			part_of(vec, "size", "Width and height of the rectangle."),
		],
		func(p, s):
			return Rect2i(p, s) if whole else Rect2(p, s),
	)
	var flat: Callable = part_int if whole else part_float
	return def.signature(
		"Flat %s — position (x, y) + size (w, h)" % ("integers" if whole else "floats"),
		[
			flat.call("x", "Position X — left edge."),
			flat.call("y", "Position Y — top edge."),
			flat.call("w", "Width  (size X)."),
			flat.call("h", "Height (size Y)."),
		],
		func(x, y, w, h):
			return Rect2i(x, y, w, h) if whole else Rect2(x, y, w, h),
	)
