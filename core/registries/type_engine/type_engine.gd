# type_engine.gd
# Builds a ConstructorDef from a declarative definition. The signatures are the single source
# of truth: the info-panel hints AND the runtime handler are both generated from them.
#
# Definition (Dictionary):
#   name, description, aliases, constants (NAME → value)
#   signatures: [ signature(desc, [parts], build) ]   — tried in order within the same arity
#
# Part kinds: part_float, part_int, part_of (another Variant type), part_const (literal constant name),
# part_custom (own parsing). See README.md in this folder.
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


#region Definition helpers
static func part_float(p_name: String, p_desc := "") -> Dictionary:
	return { "kind": "float", "name": p_name, "desc": p_desc }


static func part_int(p_name: String, p_desc := "") -> Dictionary:
	return { "kind": "int", "name": p_name, "desc": p_desc }


## `p_accepts` overrides the hint's accepted-type list (default: the type's conversion family; [] = none).
static func part_of(
	p_type: int,
	p_type_name: String,
	p_name: String,
	p_desc := "",
	p_accepts: Variant = null,
) -> Dictionary:
	return {
		"kind": "of",
		"type": p_type,
		"type_name": p_type_name,
		"name": p_name,
		"desc": p_desc,
		"accepts": p_accepts if p_accepts != null else accepted_types(p_type),
	}


## A part with its own parsing: `p_extract` takes the DCResult and returns the value or null.
## `p_expected` completes "expected …" in errors; validate / suggest feed the info panel.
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
) -> Dictionary:
	return {
		"kind": "custom",
		"name": p_name,
		"type_hint": p_type_hint,
		"desc": p_desc,
		"extract": p_extract,
		"expected": p_expected,
		"accepts": p_accepts,
		"validate": p_validate,
		"suggest": p_suggest,
		"why": p_why,
	}


static func part_const() -> Dictionary:
	return { "kind": "const", "name": "name" }


## `p_variadic`: the last part repeats; `p_build` then receives ONE Array holding every value.
static func signature(
	p_desc: String,
	p_parts: Array,
	p_build: Callable,
	p_variadic := false,
) -> Dictionary:
	return { "desc": p_desc, "parts": p_parts, "build": p_build, "variadic": p_variadic }
#endregion


static func define(def: Dictionary) -> _DCKitNS.Registries.ConstructorDef:
	var type_name: String = def.name
	var consts: Dictionary = def.get("constants", { })
	var const_names: Array = consts.keys()
	const_names.sort()
	var sigs: Array = []
	var hints: Array = []
	for s: Dictionary in def.signatures:
		var hint_parts: Array = []
		for p: Dictionary in s.parts:
			hint_parts.append(_hint(p, const_names))
		var hint := _DCKitNS.Registries.ConstructorDef.TypeSignature.new(s.desc, hint_parts)
		hints.append(hint)
		sigs.append(
			{
				"parts": s.parts,
				"build": s.build,
				"variadic": s.get("variadic", false),
				"hint": hint,
			}
		)

	var handler := func(parts: Array) -> Variant:
		return _run(type_name, sigs, consts, parts)

	return _DCKitNS.Registries.ConstructorDef.new(
		type_name,
		handler,
		def.get("description", ""),
		hints,
		PackedStringArray(def.get("aliases", [])),
	)


static func _hint(
	part: Dictionary,
	const_names: Array,
) -> _DCKitNS.Registries.ConstructorDef.PartHint:
	match part.kind:
		"float":
			return DCFloat.part_hint(part.name, part.desc)
		"int":
			return DCInt.part_hint(part.name, part.desc)
		"of":
			return (
				_DCKitNS
				.Registries
				.ConstructorDef
				.PartHint
				.new(part.name, "<%s>" % part.type_name, part.desc)
				.accepts(part.accepts)
			)
		"custom":
			var hint := (
				_DCKitNS
				.Registries
				.ConstructorDef
				.PartHint
				.new(part.name, part.type_hint, part.desc)
				.accepts(part.accepts)
			)
			if part.validate.is_valid():
				hint.validate(part.validate)
			if part.suggest != null:
				hint.suggest(part.suggest)
			return hint
	return const_part(const_names)


static func _extract(part: Dictionary, val: DCResult, consts: Dictionary) -> Variant:
	match part.kind:
		"float":
			return DCFloat.extract(val)
		"int":
			return DCInt.extract(val)
		"custom":
			return part.extract.call(val)
		"of":
			return coerce(val.value, part.type)
		"const":
			# A constant name must be typed by the user, not produced by another node.
			if val.literal:
				return consts.get(str(val.value).to_upper().strip_edges())
	return null


static func _run(type_name: String, sigs: Array, consts: Dictionary, parts: Array) -> Variant:
	var candidates: Array = []
	for s: Dictionary in sigs:
		if s.parts.size() == parts.size() or (s.variadic and parts.size() >= s.parts.size()):
			candidates.append(s)

	if candidates.is_empty():
		var arities: Array = []
		for s: Dictionary in sigs:
			if not arities.has(s.parts.size()):
				arities.append(s.parts.size())
		arities.sort()
		return DCResult.fail(
			"%s: expected %s parts — got %d." % [type_name, _join_or(arities), parts.size()],
		)

	var first_failure := ""
	for s: Dictionary in candidates:
		var values: Array = []
		var failure := ""
		for i in parts.size():
			var part: Dictionary = s.parts[mini(i, s.parts.size() - 1)]
			var v = _extract(part, parts[i], consts)
			if v == null:
				failure = _part_error(type_name, part, parts[i], consts)
				break
			values.append(v)
		if failure.is_empty():
			return s.build.call(values) if s.variadic else s.build.callv(values)
		if first_failure.is_empty():
			first_failure = failure

	if candidates.size() == 1:
		return DCResult.fail(first_failure)

	var usages: Array = []
	for s: Dictionary in candidates:
		usages.append(s.hint.usage(type_name))
	var got: Array = []
	for p in parts:
		got.append(val_label(p))
	return DCResult.fail(
		"%s: no form matches — expected %s, got (%s)."
		% [type_name, " or ".join(usages), ", ".join(got)],
	)


static func _part_error(
	type_name: String,
	part: Dictionary,
	val: DCResult,
	consts: Dictionary,
) -> String:
	var expected := ""
	match part.kind:
		"float", "int":
			expected = "a number"
		"of":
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
