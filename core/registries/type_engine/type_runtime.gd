# type_runtime.gd — runs a type: the generated constructor handler picks the signature that fits
# the parts, converts each part and calls the signature's `build`. `build` may return
# DCResult.fail(...) for cross-part rules.
extends RefCounted

const _Base = preload("./inbuilt/inbuilt_base.gd")
const _Convert = preload("./type_convert.gd")
const DCFloat = preload("./float_part.gd")
const DCInt = preload("./int_part.gd")


## The constructor function for a type without a raw handler.
static func make_handler(def: DCType, resolver: Callable) -> Callable:
	var type_name := def.name
	var sigs := def.signatures
	var consts := def.constants
	return func(parts: Array) -> Variant:
		return _run(type_name, sigs, consts, parts, resolver)


static func _extract(
	part: DCType.Part,
	val: DCResult,
	consts: Dictionary,
	resolver: Callable,
) -> Variant:
	match part.kind:
		DCType.Part.Kind.NUMBER:
			return DCFloat.extract(val)
		DCType.Part.Kind.INTEGER:
			return DCInt.extract(val)
		DCType.Part.Kind.CUSTOM:
			return part.extract.call(val)
		DCType.Part.Kind.OF:
			var target := _Convert.target_of(part, resolver)
			if target < 0:
				return null
			var converted = _Convert.coerce(val.value, target)
			# Typed text such as Later(1): numbers are read the way the Float and Int types read them.
			if converted == null and val.value is String:
				if target == TYPE_FLOAT:
					return DCFloat.extract(val)
				if target == TYPE_INT:
					return DCInt.extract(val)
			return converted
		DCType.Part.Kind.CONSTANT:
			# A constant name must be typed by the user, not produced by another node.
			if val.is_literal():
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
		if s.accepts_arity(parts.size()):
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
		for i in parts.size() if not s.parts.is_empty() else 0:
			var part: DCType.Part = s.parts[mini(i, s.parts.size() - 1)]
			var v = _extract(part, parts[i], consts, resolver)
			if v == null and not (part.nullable and parts[i].success and parts[i].value == null):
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
		got.append(_Base.val_label(p))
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
		DCType.Part.Kind.NUMBER, DCType.Part.Kind.INTEGER:
			expected = "a number"
		DCType.Part.Kind.OF:
			if _Convert.target_of(part, resolver) < 0:
				var known: bool = resolver.is_valid() and resolver.call(part.type_name) != null
				var why := "declares no return type" if known else "is not registered"
				return "%s part '%s': type '%s' %s." % [type_name, part.name, part.type_name, why]
			expected = "a %s" % part.type_name
		DCType.Part.Kind.CUSTOM:
			expected = part.expected
		_:
			var names: Array = consts.keys()
			names.sort()
			expected = "a constant name (%s)" % ", ".join(names)
	var message := "%s part '%s': expected %s, got %s" % [
		type_name,
		part.name,
		expected,
		_Base.val_label(val),
	]
	if part.kind == DCType.Part.Kind.CUSTOM and part.why.is_valid():
		var why = part.why.call(val) # author callback: ignore anything but a non-empty String
		if why is String and not why.is_empty():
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
