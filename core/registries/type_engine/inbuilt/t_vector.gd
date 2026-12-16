# Vector2/3/4 and their integer twins, built from one table:
#   Vector3()            → Vector3.ZERO          Vector3(UP)         → a named constant
#   Vector3(v)           → another Vector3/3i    Vector3(x, y, z)    → components
extends "../type_authoring.gd"

# [Variant type, its float/int twin, components, integer?]
const _KINDS := [
	[TYPE_VECTOR2, TYPE_VECTOR2I, 2, false],
	[TYPE_VECTOR2I, TYPE_VECTOR2, 2, true],
	[TYPE_VECTOR3, TYPE_VECTOR3I, 3, false],
	[TYPE_VECTOR3I, TYPE_VECTOR3, 3, true],
	[TYPE_VECTOR4, TYPE_VECTOR4I, 4, false],
	[TYPE_VECTOR4I, TYPE_VECTOR4, 4, true],
]
const _AXES := ["x", "y", "z", "w"]
const _AXIS_DESC := {
	2: ["Horizontal axis — right (+), left (−)", "Vertical axis — down (+), up (−)"],
	3: ["Right (+), left (−)", "Up (+), down (−)", "Back (+), forward (−)"],
	4: ["X component", "Y component", "Z component", "W component"],
}
# The float constants; the int twins convert them (and skip INF and the MODEL_* ones).
const _CONSTANTS := {
	2: {
		"ZERO": Vector2.ZERO,
		"ONE": Vector2.ONE,
		"INF": Vector2.INF,
		"LEFT": Vector2.LEFT,
		"RIGHT": Vector2.RIGHT,
		"UP": Vector2.UP,
		"DOWN": Vector2.DOWN,
	},
	3: {
		"ZERO": Vector3.ZERO,
		"ONE": Vector3.ONE,
		"INF": Vector3.INF,
		"LEFT": Vector3.LEFT,
		"RIGHT": Vector3.RIGHT,
		"UP": Vector3.UP,
		"DOWN": Vector3.DOWN,
		"FORWARD": Vector3.FORWARD,
		"BACK": Vector3.BACK,
		"MODEL_LEFT": Vector3.MODEL_LEFT,
		"MODEL_RIGHT": Vector3.MODEL_RIGHT,
		"MODEL_TOP": Vector3.MODEL_TOP,
		"MODEL_BOTTOM": Vector3.MODEL_BOTTOM,
		"MODEL_FRONT": Vector3.MODEL_FRONT,
		"MODEL_REAR": Vector3.MODEL_REAR,
	},
	4: { "ZERO": Vector4.ZERO, "ONE": Vector4.ONE, "INF": Vector4.INF },
}


static func create_all() -> Array[DCType]:
	var out: Array[DCType] = []
	for k in _KINDS:
		out.append(_create(k[0], k[1], k[2], k[3]))
	return out


static func _create(type: int, twin: int, dims: int, whole: bool) -> DCType:
	var type_name := type_string(type)
	var base := "Vector%d" % dims
	var axes: Array = _AXES.slice(0, dims)
	var def := math_type(
		type_name,
		type,
		_describe(axes, whole),
		func(v):
			return _components(v, dims),
		_constants(type, dims, whole),
		PackedStringArray(["vec%d%s" % [dims, "i" if whole else ""]]),
	)
	zero_form(
		def,
		"Zero vector — %s(%s)"
		% [
			type_name,
			", ".join(
				axes.map(
					func(_a):
						return "0",
				)
			),
		],
	)
	constant_form(def)
	var existing := "Existing %s or %s" % [type_name, type_string(twin)]
	same_form(
		def,
		"Convert %s/%si" % [base, base],
		part_of(
			type,
			"value",
			existing.replace(" or ", " or integer-valued ") if whole else existing,
			[type, twin],
		),
	)
	var parts: Array = []
	for i in dims:
		parts.append(
			(
				part_int(axes[i], _AXIS_DESC[dims][i])
				if whole
				else part_float(axes[i], _AXIS_DESC[dims][i])
			)
		)
	return def.signature("%s components" % "".join(axes).to_upper(), parts, _builder(type, dims))


static func _describe(axes: Array, whole: bool) -> String:
	var tags := axes.map(
		func(a):
			return "[b]%s[/b]" % a,
	)
	var listed := (
		" and ".join(tags)
		if tags.size() == 2
		else "%s, and %s" % [", ".join(tags.slice(0, -1)), tags[-1]]
	)
	return "A %dD vector with %s %s components." % [
		axes.size(),
		listed,
		"int" if whole else "float",
	]


static func _constants(type: int, dims: int, whole: bool) -> Dictionary:
	var out := { }
	for n in _CONSTANTS[dims]:
		if not whole or not (n == "INF" or n.begins_with("MODEL_")):
			out[n] = type_convert(_CONSTANTS[dims][n], type)
	return out


# The build function needs exactly one argument per part, so one lambda per size.
static func _builder(type: int, dims: int) -> Callable:
	match dims:
		2:
			return func(x, y):
				return _make(type, [x, y])
		3:
			return func(x, y, z):
				return _make(type, [x, y, z])
	return func(x, y, z, w):
		return _make(type, [x, y, z, w])


static func _make(type: int, components: Array) -> Variant:
	var v: Variant = type_convert(null, type)
	for i in components.size():
		v[i] = components[i]
	return v


static func _components(v: Variant, dims: int) -> Array:
	var out: Array = []
	for i in dims:
		out.append(v[i])
	return out
