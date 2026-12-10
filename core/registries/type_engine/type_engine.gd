# type_engine.gd
# Turns a DCType definition into a working constructor. The signatures are the single source of
# truth: the info-panel hints and the runtime handler are both generated from them.
#
# Inbuilt types describe themselves with define({...}); developers use DCType's fluent API.
# Both end up as a DCType, which the registry finalizes (fills in hints, generates the handler).
#
# Part kinds: number, integer, of (another registered type, by name), constant, custom.
# `build` receives the converted values and may return DCResult.fail(...) for cross-part rules.
extends "./inbuilt/inbuilt_base.gd"

const DCFloat = preload("./float_part.gd")
const DCInt = preload("./int_part.gd")

# Types Godot converts between on its own (type_convert); a part of one type accepts the family.
const FAMILIES := [
	[TYPE_INT, TYPE_FLOAT, TYPE_BOOL],
	[TYPE_VECTOR2, TYPE_VECTOR2I],
	[TYPE_VECTOR3, TYPE_VECTOR3I],
	[TYPE_VECTOR4, TYPE_VECTOR4I],
	[TYPE_RECT2, TYPE_RECT2I],
]


static func accepted_types(target: int) -> Array:
	for family in FAMILIES:
		if target in family:
			var out: Array = [target]
			for t in family:
				if t != target:
					out.append(t)
			return out
	return [target]


## Converts `value` to `target` when Godot can do it without guessing, else null.
static func coerce(value: Variant, target: int) -> Variant:
	var t := typeof(value)
	if t == target:
		return value
	if t in accepted_types(target):
		return type_convert(value, target)
	return _convert(value, target)


## Conversions between related composite types that Godot offers as constructors.
static func _convert(value: Variant, target: int) -> Variant:
	match [target, typeof(value)]:
		[TYPE_QUATERNION, TYPE_BASIS]:
			return Quaternion(value as Basis)
		[TYPE_BASIS, TYPE_QUATERNION]:
			return Basis(value as Quaternion)
		[TYPE_TRANSFORM3D, TYPE_PROJECTION]:
			return Transform3D(value as Projection)
		[TYPE_PROJECTION, TYPE_TRANSFORM3D]:
			return Projection(value as Transform3D)
	return null


#region Helpers for the inbuilt type files (thin wrappers over the public DCType API)
static func part_float(p_name: String, p_desc := "") -> DCType.Part:
	return DCType.Part.number(p_name, p_desc)


static func part_int(p_name: String, p_desc := "") -> DCType.Part:
	return DCType.Part.integer(p_name, p_desc)


## `p_accepts` overrides the hint's accepted-type list (default: the type's conversion family).
static func part_of(
	p_type: int,
	p_type_name: String,
	p_name: String,
	p_desc := "",
	p_accepts: Variant = null,
) -> DCType.Part:
	var p := DCType.Part.of(p_type_name, p_name, p_desc)
	p.target_type = p_type
	if p_accepts != null:
		p.accepts(p_accepts)
	return p


static func part_const() -> DCType.Part:
	return DCType.Part.constant()


static func part_custom(
	p_name: String,
	p_type_hint: String,
	p_desc: String,
	p_extract: Callable,
	p_expected: String,
	p_accepts: Array = [],
	p_validate := Callable(),
	p_suggest: Variant = null,
	p_why := Callable(),
) -> DCType.Part:
	var p := DCType.Part.custom(p_name, p_type_hint, p_desc, p_extract, p_expected)
	p.accepts(p_accepts)
	if p_validate.is_valid():
		p.validate(p_validate)
	if p_suggest != null:
		p.suggest(p_suggest)
	if p_why.is_valid():
		p.explain_with(p_why)
	return p


## `p_variadic`: the last part repeats; `p_build` then receives ONE Array holding every value.
static func signature(
	p_desc: String,
	p_parts: Array,
	p_build: Callable,
	p_variadic := false,
) -> Dictionary:
	return { "desc": p_desc, "parts": p_parts, "build": p_build, "variadic": p_variadic }
#endregion


## Builds the DCType for an inbuilt type from its definition Dictionary.
static func define(def: Dictionary) -> DCType:
	var t := DCType.new(
		def.name,
		def.get("description", ""),
		PackedStringArray(def.get("aliases", [])),
	)
	t.returns(def.returns)
	var consts: Dictionary = def.get("constants", { })
	for key in consts:
		t.constant(key, consts[key])
	for s: Dictionary in def.signatures:
		if s.get("variadic", false):
			t.variadic_signature(s.desc, s.parts, s.build)
		else:
			t.signature(s.desc, s.parts, s.build)
	return t


#region Registration (called by the registry)
## Fills in hints and parsing for parts the author only named (number, integer, constant, of).
static func finalize(def: DCType, resolver: Callable) -> void:
	var names: Array = def.constants.keys()
	names.sort()
	for s: DCType.Signature in def.signatures:
		for p: DCType.Part in s.parts:
			_finalize_part(p, names, resolver)


## The constructor function for a type without a raw handler.
static func make_handler(def: DCType, resolver: Callable) -> Callable:
	var type_name := def.name
	var sigs := def.signatures
	var consts := def.constants
	return func(parts: Array) -> Variant:
		return _run(type_name, sigs, consts, parts, resolver)


static func _finalize_part(p: DCType.Part, const_names: Array, resolver: Callable) -> void:
	match p.kind:
		"number":
			_copy_hint(p, DCFloat.part_hint(p.name, p.description))
		"integer":
			_copy_hint(p, DCInt.part_hint(p.name, p.description))
		"constant":
			_copy_hint(p, const_part(const_names))
		"of":
			if not p.accepts_set:
				var target := _target_of(p, resolver)
				p.accepted_types = accepted_types(target) if target >= 0 else []


static func _copy_hint(p: DCType.Part, h: DCType.Part) -> void:
	p.type_hint = h.type_hint
	if p.description.is_empty():
		p.description = h.description
	p.validator = h.validator
	p.accepted_types = h.accepted_types
	p.spec = h.spec


## The Variant type a part of kind "of" converts to; -1 when the named type is unknown.
static func _target_of(part: DCType.Part, resolver: Callable) -> int:
	if part.target_type >= 0:
		return part.target_type
	if not resolver.is_valid():
		return -1
	var named = resolver.call(part.type_name)
	return named.return_type if named != null else -1
#endregion


#region Running a type
static func _extract(
	part: DCType.Part,
	val: DCResult,
	consts: Dictionary,
	resolver: Callable,
) -> Variant:
	match part.kind:
		"number":
			return DCFloat.extract(val)
		"integer":
			return DCInt.extract(val)
		"custom":
			return part.extract.call(val)
		"of":
			var target := _target_of(part, resolver)
			if target < 0:
				return null
			var converted = coerce(val.value, target)
			# Typed text such as Later(1): numbers are read the way the Float and Int types read them.
			if converted == null and val.value is String:
				if target == TYPE_FLOAT:
					return DCFloat.extract(val)
				if target == TYPE_INT:
					return DCInt.extract(val)
			return converted
		"constant":
			# A constant name must be typed by the user, not produced by another node.
			if val.literal:
				return consts.get(str(val.value).to_upper().strip_edges())
	return null


static func _run(
	type_name: String,
	sigs: Array,
	consts: Dictionary,
	parts: Array,
	resolver: Callable,
) -> Variant:
	var candidates: Array = []
	for s: DCType.Signature in sigs:
		if s.parts.size() == parts.size() or (s.variadic and parts.size() >= s.parts.size()):
			candidates.append(s)

	if candidates.is_empty():
		var arities: Array = []
		for s: DCType.Signature in sigs:
			if not arities.has(s.parts.size()):
				arities.append(s.parts.size())
		arities.sort()
		return DCResult.fail(
			"%s: expected %s parts — got %d." % [type_name, _join_or(arities), parts.size()],
		)

	var first_failure := ""
	for s: DCType.Signature in candidates:
		var values: Array = []
		var failure := ""
		for i in parts.size():
			var part: DCType.Part = s.parts[mini(i, s.parts.size() - 1)]
			var v = _extract(part, parts[i], consts, resolver)
			if v == null:
				failure = _part_error(type_name, part, parts[i], consts, resolver)
				break
			values.append(v)
		if failure.is_empty():
			return s.build.call(values) if s.variadic else s.build.callv(values)
		if first_failure.is_empty():
			first_failure = failure

	if candidates.size() == 1:
		return DCResult.fail(first_failure)

	var usages: Array = []
	for s: DCType.Signature in candidates:
		usages.append(s.usage(type_name))
	var got: Array = []
	for p in parts:
		got.append(val_label(p))
	return DCResult.fail(
		"%s: no form matches — expected %s, got (%s)."
		% [type_name, " or ".join(usages), ", ".join(got)],
	)


static func _part_error(
	type_name: String,
	part: DCType.Part,
	val: DCResult,
	consts: Dictionary,
	resolver: Callable,
) -> String:
	var expected := ""
	match part.kind:
		"number", "integer":
			expected = "a number"
		"of":
			if _target_of(part, resolver) < 0:
				var known: bool = resolver.is_valid() and resolver.call(part.type_name) != null
				var why := "declares no return type" if known else "is not registered"
				return "%s part '%s': type '%s' %s." % [type_name, part.name, part.type_name, why]
			expected = "a %s" % part.type_name
		"custom":
			expected = part.expected
		_:
			var names: Array = consts.keys()
			names.sort()
			expected = "a constant name (%s)" % ", ".join(names)
	var message := "%s part '%s': expected %s, got %s" % [
		type_name,
		part.name,
		expected,
		val_label(val),
	]
	if part.kind == "custom" and part.why.is_valid():
		var why: String = part.why.call(val)
		if not why.is_empty():
			message += " — %s" % why
	return message + "."


static func _join_or(items: Array) -> String:
	var texts: Array = items.map(
		func(i):
			return str(i),
	)
	if texts.size() == 1:
		return texts[0]
	if texts.size() == 2:
		return "%s or %s" % texts
	return "%s, or %s" % [", ".join(texts.slice(0, -1)), texts[-1]]
#endregion
