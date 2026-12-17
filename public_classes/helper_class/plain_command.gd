## Adapts a plain function into a (ctx) -> DCResult handler.
## Resolves args, coerces to the function's declared types, wraps the return in DCResult.ok.
## The declared types are read once, here, and frozen: Godot silently rejects a mistyped call (returning 0, ""
## or null), so what reaches the function is decided by this snapshot, not by the editable param hints.
## The same snapshot becomes the command's rules (DCDefinition.rules) and, through Spec.hint_of(), each param's hint.
extends RefCounted

const Spec := preload("./spec_base.gd")
const Keywords := preload("./keywords.gd")
const Utils = preload("../../utils/utils.gd")


## Why `fn` can't be registered: "" when it can.
## - A lambda (or any callable without a named method) has no readable parameter types.
## - An Object argument (Node, Resource, any class) can't be checked reliably: Godot reports an inner class or
##   a preloaded script as its native base, and rejects a wrong one silently. Those use a (ctx) handler.
static func refusal(fn: Callable) -> String:
	if not fn.is_valid():
		return "the callable is not valid."
	var info := _method_info(fn)
	if info.is_empty():
		return "its parameter types can't be read (lambda or anonymous function). Register a named, typed method instead."
	var margs: Array = info.get("args", [])
	var obj := fn.get_object()
	for i in mini(fn.get_argument_count(), margs.size()):
		if _takes_object(margs[i], obj):
			return (
				"argument '%s' takes an Object (a Node, Resource or class). Register this command with "
				+ "register_def() and a (ctx) handler, and validate the object there."
			) % margs[i].get("name", "arg%d" % i)
	return ""


## Returns null (after an error) when the function is refused, see refusal().
static func build(p_name: String, fn: Callable, p_description: String) -> DCDefinition:
	var why := refusal(fn)
	if not why.is_empty():
		Utils.error("DCDefinition.build('%s')" % p_name, "refused: %s" % why)
		return null
	var info := _method_info(fn)
	var returns_nothing := _returns_nothing(info)
	var margs: Array = info.get("args", [])
	var count := fn.get_argument_count()

	var unbound_defaults := maxi(
		0,
		info.get("default_args", []).size() - fn.get_bound_arguments_count(),
	)
	var required: int = count - unbound_defaults

	var names: Array[String] = []
	var types: Array[int] = []
	var sigs: Array[Dictionary] = [] # frozen signature specs: type / items / fields / enum / bounds
	var key_sigs: Array[Dictionary] = []
	var params: Array[DCDefinition.Param] = []
	var rules: Array[Dictionary] = [] # what this handler enforces, read from the signature
	var obj := fn.get_object()
	for i in count:
		var meta: Dictionary = margs[i] if i < margs.size() else { }
		names.append(meta.get("name", "arg%d" % i))
		types.append(meta.get("type", TYPE_NIL))
		var p := DCDefinition.Param.new(names[i])
		var sig := Spec.from_property(meta, obj)
		var found := _detect_enum(obj, meta)
		if not found.is_empty():
			sig["enum"] = found
		sigs.append(sig)
		p.hint = Spec.hint_of(sig) # an enum's names are offered as completions
		key_sigs.append(Spec.key_of(meta, obj))
		params.append(p)
		rules.append(Spec.rules_of(sig))
	var holder: Array = [null] # filled with the definition below; def.params is read live

	var handler := func(ctx: DCContext) -> DCResult:
		if not fn.is_valid():
			return DCResult.fail("The owner of this command no longer exists.")
		var def: DCDefinition = holder[0]
		if def.params.size() != count:
			return DCResult.fail(
				"params of '%s' were modified (expected %d, found %d)."
				% [def.name, count, def.params.size()]
			)
		var given := ctx.arg_count()
		if given < required or given > count:
			var expected := str(count) if required == count else "%d-%d" % [required, count]
			return DCResult.fail("expected %s argument(s), got %d." % [expected, given])
		var values: Array = []
		for i in given:
			var r: DCResult = await ctx.arg(i)
			if not r.success:
				return r
			var p: DCDefinition.Param = def.params[i]
			var labels: Dictionary = def.rules[i].get("enum", { })
			var c := _fit(_lookup(r.value, labels), types[i], sigs[i], key_sigs[i])
			if not c.success:
				var hint := (
					""
					if labels.is_empty()
					else " Try: %s." % ", ".join(PackedStringArray(labels.keys()))
				)
				return DCResult.fail("argument %d (%s): %s%s" % [i, p.name, c.message, hint])
			values.append(c.value)

		var ret = await fn.callv(values)
		if ret is DCResult:
			return ret
		if returns_nothing and ret == null:
			return DCResult.say("Success") # an untyped method looks like -> void, so a returned value wins
		return DCResult.ok(ret, "Success" if ret == null else "")

	var def := DCDefinition.new(p_name, handler, p_description, params)
	def._fixed_arity = true
	def._rules = rules
	holder[0] = def
	return def


# Object argument, or a typed Array / Dictionary whose element is an object.
static func _takes_object(meta: Dictionary, obj: Object) -> bool:
	var type: int = meta.get("type", TYPE_NIL)
	if type == TYPE_OBJECT:
		return true
	var hs: String = meta.get("hint_string", "")
	if type == TYPE_ARRAY and meta.get("hint", 0) == PROPERTY_HINT_ARRAY_TYPE:
		return _object_element(hs, obj)
	if type == TYPE_DICTIONARY and meta.get("hint", 0) == PROPERTY_HINT_DICTIONARY_TYPE:
		for part in hs.split(";"):
			if _object_element(part, obj):
				return true
	return false


# An element hint that is neither a built-in type, an enum nor Variant names a class.
static func _object_element(hs: String, obj: Object) -> bool:
	if hs.is_empty() or hs == "Variant":
		return false
	if hs.contains(":"): # "TYPE/HINT:string" form
		return int(hs.get_slice("/", 0)) == TYPE_OBJECT
	return Spec.type_from_name(hs) <= TYPE_NIL and Spec.enum_by_path(hs, obj).is_empty()


# Converts `v` to exactly what the function declares and checks it, or says why it can't. Variant passes.
static func _fit(v: Variant, type: int, sig: Dictionary, key_sig: Dictionary) -> DCResult:
	if type == TYPE_NIL:
		return DCResult.ok(v)
	var c := _coerce(v, type, sig, key_sig)
	if not c.success:
		return c
	var out = c.value
	if typeof(out) != type:
		return DCResult.fail("expected %s, got %s." % [type_string(type), type_string(typeof(out))])
	if type == TYPE_ARRAY:
		var item_t: int = sig.get("items", { }).get("type", TYPE_NIL)
		if item_t > TYPE_NIL and not (out.is_typed() and out.get_typed_builtin() == item_t):
			return DCResult.fail("could not build an Array[%s]." % type_string(item_t))
	return DCResult.ok(out)


static func _lookup(v: Variant, enum_map: Dictionary) -> Variant:
	if enum_map.is_empty() or not (v is String or v is int or v is float or v is bool):
		return v
	var s: String = str(v).strip_edges() # a bare 1 or true still names the key "1" / "true"
	for k in enum_map:
		if String(k).nocasecmp_to(s) == 0:
			var val = enum_map[k]
			return val.call() if val is Callable else val
	return v


static func _returns_nothing(info: Dictionary) -> bool:
	var r: Dictionary = info.get("return", { })
	return (
		not r.is_empty() and r.get("type", TYPE_NIL) == TYPE_NIL
		and (r.get("usage", 0) & PROPERTY_USAGE_NIL_IS_VARIANT) == 0
	)


static func _method_info(fn: Callable) -> Dictionary:
	var obj := fn.get_object()
	if obj == null:
		return { }
	var method := fn.get_method()
	for m in obj.get_method_list():
		if m.name == method:
			return m
	return { } # lambdas land here


static func _coerce(v: Variant, type: int, sig := { }, key_sig := { }) -> DCResult:
	var raw = v
	if raw == null and type != TYPE_NIL and type != TYPE_OBJECT:
		return DCResult.fail("expected %s, got null." % type_string(type))
	match type:
		TYPE_NIL, TYPE_OBJECT:
			return DCResult.ok(raw)
		TYPE_FLOAT:
			if raw is float or raw is int:
				return DCResult.ok(float(raw))
			if raw is String:
				var special = Spec.parse_special(raw)
				if special != null:
					return DCResult.ok(special)
				if raw.is_valid_float():
					return DCResult.ok(raw.to_float())
		TYPE_INT:
			var why := Spec.range_error(DCResult.ok(raw))
			if not why.is_empty():
				return DCResult.fail("expected int, but the value %s." % why)
			if raw is int:
				return DCResult.ok(raw)
			if raw is float and is_equal_approx(raw, roundf(raw)):
				return DCResult.ok(int(raw))
			if raw is String and raw.is_valid_int():
				return DCResult.ok(raw.to_int())
			if raw is String and raw.is_valid_hex_number(true):
				return DCResult.ok(raw.hex_to_int())
		TYPE_COLOR:
			if raw is Color:
				return DCResult.ok(raw)
			if raw is String and Color.html_is_valid(raw):
				return DCResult.ok(Color.html(raw))
		TYPE_BOOL:
			if raw is bool:
				return DCResult.ok(raw)
			if raw is int:
				return DCResult.ok(raw != 0)
			if raw is String:
				var word: String = raw.strip_edges().to_lower()
				if word == "1" or word == "0":
					return DCResult.ok(word == "1")
				var truth: Variant = Keywords.bool_of(word)
				if truth != null:
					return DCResult.ok(truth)
		TYPE_STRING:
			return DCResult.ok(v if v is String else var_to_str(v))
		TYPE_STRING_NAME:
			return DCResult.ok(StringName(v if v is String else var_to_str(v)))
		TYPE_NODE_PATH:
			if raw is NodePath:
				return DCResult.ok(raw)
			if raw is String or raw is StringName:
				return DCResult.ok(NodePath(raw))
		TYPE_ARRAY:
			var list = Spec.as_array(raw) # a packed array is read as its elements
			if list != null:
				return _coerce_array(list, sig)
		TYPE_DICTIONARY:
			if raw is Dictionary:
				return _coerce_dictionary(raw, sig, key_sig)
		_:
			if typeof(raw) == type:
				return DCResult.ok(raw)
			if Spec.PACKED_ITEMS.has(type) and raw is Array:
				# An Array becomes a packed array once every element fits the element type.
				var item: Dictionary = sig.get("items", Spec.PACKED_ITEMS[type])
				var c := _coerce_array(raw, { "items": { "type": item.get("type", TYPE_NIL) } })
				if not c.success:
					return c
				return DCResult.ok(type_convert(c.value, type))
	return DCResult.fail("expected %s, got %s." % [type_string(type), type_string(typeof(raw))])


# One item / value / key, following its spec all the way down.
static func _coerce_spec(v: Variant, spec: Dictionary) -> DCResult:
	if spec.has("enum"):
		return _coerce_enum(v, spec["enum"])
	if spec.has("items"):
		if not v is Array:
			return DCResult.fail("expected Array, got %s." % type_string(typeof(v)))
		return _coerce_array(v, spec)
	if spec.has("fields"):
		if not v is Dictionary:
			return DCResult.fail("expected Dictionary, got %s." % type_string(typeof(v)))
		return _coerce_dictionary(v, spec, { })
	return _coerce(v, spec.get("type", TYPE_NIL), spec)


static func _coerce_array(raw: Array, sig: Dictionary) -> DCResult:
	var item: Dictionary = sig.get("items", { })
	if item.is_empty():
		return DCResult.ok(raw)
	var item_t: int = item.get("type", TYPE_NIL)
	var out: Array = []
	for i in raw.size():
		var c := _coerce_spec(raw[i], item)
		if not c.success:
			return DCResult.fail("item %d: %s" % [i, c.message])
		out.append(c.value)
	return DCResult.ok(Array(out, item_t, &"", null) if item_t > TYPE_NIL else out)


static func _coerce_dictionary(raw: Dictionary, sig: Dictionary, key_sig: Dictionary) -> DCResult:
	var fields: Dictionary = sig.get("fields", { })
	if fields.is_empty() and key_sig.is_empty():
		return DCResult.ok(raw)
	var out := { }
	for k in raw:
		var ck := _coerce_spec(k, key_sig)
		if not ck.success:
			return DCResult.fail("key '%s': %s" % [k, ck.message])
		var field = Spec.field_of(fields, str(k))
		var cv := _coerce_spec(raw[k], field if field != null else { })
		if not cv.success:
			return DCResult.fail("value of '%s': %s" % [k, cv.message])
		out[ck.value] = cv.value
	var key_t: int = key_sig.get("type", TYPE_NIL)
	var val_t: int = fields.get("*", { }).get("type", TYPE_NIL)
	if fields.size() == 1 and fields.has("*") and key_t > TYPE_NIL and val_t > TYPE_NIL:
		return DCResult.ok(Dictionary(out, key_t, &"", null, val_t, &"", null)) # Dictionary[K, V] signature
	return DCResult.ok(out)


static func _coerce_enum(v: Variant, enum_map: Dictionary) -> DCResult:
	var raw = v
	if raw is String:
		var s: String = raw.strip_edges()
		for k in enum_map:
			if String(k).nocasecmp_to(s) == 0:
				return DCResult.ok(enum_map[k])
		if s.is_valid_int() and enum_map.values().has(s.to_int()):
			return DCResult.ok(s.to_int())
	elif enum_map.values().has(raw):
		return DCResult.ok(raw)
	return DCResult.fail("expected one of: %s." % ", ".join(PackedStringArray(enum_map.keys())))


# Best effort: resolves an enum-typed arg (`Mode` or `Class.Mode`) through the owner script or global classes.
static func _detect_enum(obj: Object, meta: Dictionary) -> Dictionary:
	if meta.get("type") != TYPE_INT or not (meta.get("usage", 0) & PROPERTY_USAGE_CLASS_IS_ENUM):
		return { }
	return Spec.enum_by_path(String(meta.get("class_name", "")), obj)
