## SHIPPED IN RELEASE: dependency-free. Shapes specs (normalize / merge / hint parsing / reflection / lookup) and numeric parsing for PlainCommand.
## Runtime rules (check) live in the private core/registries/spec.gd, which extends this.
extends RefCounted
## A spec is a plain Dictionary describing one value. It comes in two flavours that never mix:
##   hint   what the value is and what to offer while typing: type  items  fields  completions
##          Held by Param (and DCType.Part). Advisory, it never refuses anything.
##   rules  what the auto handler (PlainCommand) enforces: type  items  fields  enum  min  max
##          Read from the function's own signature once, when the command is built (see rules_of).
## Authors write hints only. A hint never carries `enum`, `min` or `max`: a closed set is a GDScript enum in
## the function's signature, a bound is checked inside the handler.
## Anywhere a hint is expected you may pass a shorthand instead:
##   Array / Callable -> { completions }     TYPE_* constant -> { type }     Dictionary -> the hint itself
##
## Authors use Param (DCDefinition.Param); this class is its engine.

## What an author may write in a hint.
const HINT_KEYS := ["type", "items", "fields", "completions"]

## What only a signature can say. Never part of a hint; PlainCommand freezes them as the command's rules.
const RULE_KEYS := ["enum", "min", "max"]

## Limits that keep a hostile or generated spec from crashing or stalling the console. A cycle is also
## caught by MAX_DEPTH: it nests without end. Whatever exceeds a limit is ignored and reported.
const MAX_DEPTH := 16
const MAX_ENTRIES := 10000 # per `fields` or `completions`

const FLOAT_CONSTS := { "INF": INF, "NAN": NAN }

## What each packed array holds. A packed type implies this as its `items` spec (see of()).
## The byte and int32 bounds are limits of the type itself, not of an author: they become rules.
const PACKED_ITEMS := {
	TYPE_PACKED_BYTE_ARRAY: { "type": TYPE_INT, "min": 0, "max": 255 },
	TYPE_PACKED_INT32_ARRAY: { "type": TYPE_INT, "min": -2147483648, "max": 2147483647 },
	TYPE_PACKED_INT64_ARRAY: { "type": TYPE_INT },
	TYPE_PACKED_FLOAT32_ARRAY: { "type": TYPE_FLOAT },
	TYPE_PACKED_FLOAT64_ARRAY: { "type": TYPE_FLOAT },
	TYPE_PACKED_STRING_ARRAY: { "type": TYPE_STRING },
	TYPE_PACKED_VECTOR2_ARRAY: { "type": TYPE_VECTOR2 },
	TYPE_PACKED_VECTOR3_ARRAY: { "type": TYPE_VECTOR3 },
	TYPE_PACKED_VECTOR4_ARRAY: { "type": TYPE_VECTOR4 },
	TYPE_PACKED_COLOR_ARRAY: { "type": TYPE_COLOR },
}

const Utils = preload("../../utils/utils.gd")


## The signature spec of a value of `type` refined by a property hint (rule keys included):
##   PROPERTY_HINT_ENUM "A,B:5,C"           -> enum              PROPERTY_HINT_ENUM_SUGGESTION "a,b" -> completions
##   PROPERTY_HINT_ARRAY_TYPE               -> items             PROPERTY_HINT_DICTIONARY_TYPE "K;V"  -> fields["*"]
## Use hint_of() for the advisory half and rules_of() for the enforced half.
## `obj` lets an enum written as a class path (what Array[Mode] reports) be resolved to its values.
static func of(
	type: int,
	hint := PROPERTY_HINT_NONE,
	hint_string := "",
	obj: Object = null,
) -> Dictionary:
	var out := { }
	if type != TYPE_NIL:
		out["type"] = type
	if PACKED_ITEMS.has(type):
		out["items"] = PACKED_ITEMS[type].duplicate()
	match hint:
		PROPERTY_HINT_ENUM:
			var c := parse_enum(hint_string, type == TYPE_STRING)
			if not c.is_empty():
				out["enum"] = c
		PROPERTY_HINT_ENUM_SUGGESTION:
			out["completions"] = parse_enum(hint_string, true).keys()
		PROPERTY_HINT_ARRAY_TYPE:
			var item := element(hint_string, obj)
			if not item.is_empty():
				out["items"] = item
		PROPERTY_HINT_DICTIONARY_TYPE:
			var parts := hint_string.split(";")
			if parts.size() == 2:
				var value := element(parts[1], obj)
				if not value.is_empty():
					out["fields"] = { "*": value }
	return out


## Short names accepted for a type besides Godot's own (type_string), lower case. Variant = untyped.
const TYPE_NAME_ALIASES := { "str": TYPE_STRING, "variant": TYPE_NIL, "any": TYPE_NIL }


## The type a name stands for ("int", "Vector2", "variant"...), ignoring case; -1 when unknown.
## TYPE_NIL means "any value".
static func type_from_text(text: String) -> int:
	var key := text.strip_edges().to_lower()
	if TYPE_NAME_ALIASES.has(key):
		return TYPE_NAME_ALIASES[key]
	for t in range(TYPE_BOOL, TYPE_MAX):
		if type_string(t).to_lower() == key:
			return t
	return -1


## Every name type_from_text accepts in its preferred spelling (for suggestions).
static func type_names() -> Array:
	var out: Array = ["Variant"]
	for t in range(TYPE_BOOL, TYPE_MAX):
		out.append(type_string(t))
	return out


## The elements of an Array or any packed array as a plain Array; null for anything else.
static func as_array(v: Variant) -> Variant:
	if v is Array:
		return v
	if PACKED_ITEMS.has(typeof(v)):
		return Array(v)
	return null


## "A,B:5,C" → { A: 0, B: 5, C: 6 }. With `as_strings` every value is its own name (string enums).
static func parse_enum(hint_string: String, as_strings := false) -> Dictionary:
	var out := { }
	var next := 0
	for part in hint_string.split(","):
		var p := part.strip_edges()
		if p.is_empty():
			continue
		var name := p
		var value := next
		var colon := p.rfind(":")
		if colon > 0 and p.substr(colon + 1).is_valid_int():
			name = p.substr(0, colon)
			value = p.substr(colon + 1).to_int()
		out[name] = name if as_strings else value
		next = value + 1
	return out


## One element type as it appears in an Array[T] / Dictionary[K, V] hint string:
## a built-in type name ("int", "Vector2"), an enum class path (needs `obj`), or the property-list
## encoding "TYPE/HINT:HINT_STRING" ("2/2:A,B" is an int enum).
static func element(hint_string: String, obj: Object = null) -> Dictionary:
	var hs := hint_string.strip_edges()
	if hs.is_empty():
		return { }
	var slash := hs.find("/")
	var colon := hs.find(":")
	if (
		slash > 0 and colon > slash and hs.substr(0, slash).is_valid_int()
		and hs.substr(slash + 1, colon - slash - 1).is_valid_int()
	):
		return of(
			hs.substr(0, slash).to_int(),
			hs.substr(slash + 1, colon - slash - 1).to_int(),
			hs.substr(colon + 1),
			obj,
		)
	var t := type_from_name(hs)
	if t > TYPE_NIL:
		return { "type": t }
	var found := enum_by_path(hs, obj)
	return { "type": TYPE_INT, "enum": found } if not found.is_empty() else { }


## "res://x.gd.Cmds.Mode" → the enum { name: value } declared in obj's script, or {}.
static func enum_by_path(path: String, obj: Object) -> Dictionary:
	if path.is_empty():
		return { }
	var host: Script = null
	var chain := PackedStringArray()
	var file_end := path.find(".gd.") # script without class_name: "res://a.gd.Enum"
	if file_end >= 0:
		host = load(path.left(file_end + 3)) as Script
		chain = path.substr(file_end + 4).split(".")
	else:
		var parts := path.split(".")
		if parts.size() > 1:
			host = _global_script(parts[0])
		chain = parts.slice(1) if parts.size() > 1 else parts
	var found := _enum_in(host, chain)
	if found.is_empty() and obj != null:
		found = _enum_in(obj.get_script() as Script, chain.slice(chain.size() - 1))
	return found if not found.is_empty() else _native_enum(path)


## "Node.ProcessMode" → { PROCESS_MODE_INHERIT: 0, ... } for engine and GDExtension classes.
static func _native_enum(path: String) -> Dictionary:
	var parts := path.split(".")
	if parts.size() != 2 or not ClassDB.class_exists(parts[0]):
		return { }
	var out := { }
	for n in ClassDB.class_get_enum_constants(parts[0], parts[1]):
		out[n] = ClassDB.class_get_integer_constant(parts[0], n)
	return out


static func _enum_in(host: Script, chain: PackedStringArray) -> Dictionary:
	for i in chain.size():
		if host == null:
			return { }
		var c = host.get_script_constant_map().get(chain[i])
		if i == chain.size() - 1:
			return c if c is Dictionary else { }
		host = c as Script
	return { }


static var _global_scripts: Dictionary = { }


static func _global_script(cls: String) -> Script:
	if _global_scripts.has(cls):
		return _global_scripts[cls]
	for entry in ProjectSettings.get_global_class_list():
		if entry.get("class") == cls:
			_global_scripts[cls] = load(entry["path"]) as Script
			return _global_scripts[cls]
	return null


## "int" → TYPE_INT, "Vector2" → TYPE_VECTOR2 …; -1 when the name is not a built-in type (e.g. a class).
static func type_from_name(type_name: String) -> int:
	for t in TYPE_MAX:
		if type_string(t) == type_name:
			return t
	return -1


## The spec of dictionary key `key` ("key", "key?", "key!" or "*"), or null when the key is not allowed.
static func field_of(fields: Dictionary, key: String) -> Variant:
	for k in [key, key + "?", key + "!", "*"]:
		if fields.has(k):
			return fields[k]
	return null


## The spec reached from `spec` by walking `path` (int -> items, String -> field); {} when it leads nowhere.
static func at(spec: Dictionary, path: Array) -> Dictionary:
	for step in path:
		if step is int:
			spec = spec.get("items", { })
		else:
			var f = field_of(spec.get("fields", { }), step)
			spec = f if f != null else { }
	return spec


## The rules half of a signature spec: RULE_KEYS plus `type`, `items` and `fields` kept as the frame the rules
## hang on (completions are dropped). An independent copy.
static func rules_of(spec: Dictionary, depth := 0) -> Dictionary:
	var out := { }
	if depth > MAX_DEPTH:
		return out
	for k in RULE_KEYS:
		if spec.has(k):
			out[k] = spec[k].duplicate() if spec[k] is Dictionary else spec[k]
	if spec.has("type"):
		out["type"] = spec["type"]
	if spec.get("items") is Dictionary:
		out["items"] = rules_of(spec["items"], depth + 1)
	if spec.get("fields") is Dictionary:
		var fields := { }
		for key in spec["fields"]:
			if spec["fields"][key] is Dictionary:
				fields[key] = rules_of(spec["fields"][key], depth + 1)
		out["fields"] = fields
	return out


## The hint half of a signature spec: `type`, `items` and `fields` kept as the frame, an `enum` offered as
## `completions` (its names) unless the spec has completions of its own. `enum`, `min` and `max` are dropped.
## An independent copy.
static func hint_of(spec: Dictionary, depth := 0) -> Dictionary:
	var out := { }
	if depth > MAX_DEPTH:
		return out
	if spec.has("type"):
		out["type"] = spec["type"]
	if spec.has("completions"):
		out["completions"] = spec["completions"]
	elif spec.get("enum") is Dictionary and not spec["enum"].is_empty():
		out["completions"] = spec["enum"].keys()
	if spec.get("items") is Dictionary:
		out["items"] = hint_of(spec["items"], depth + 1)
	if spec.get("fields") is Dictionary:
		var fields := { }
		for key in spec["fields"]:
			if spec["fields"][key] is Dictionary:
				fields[key] = hint_of(spec["fields"][key], depth + 1)
		out["fields"] = fields
	return out


## A deep, independent copy of a spec. Nested items / fields / enum are copied too.
static func copy(spec: Dictionary) -> Dictionary:
	return spec.duplicate(true)


## A hint from whatever an author passed (see the shorthands above). Problems are reported with their path
## and the offending part is left out. The result shares nothing with `raw`.
static func normalize(raw: Variant) -> Dictionary:
	return _normalize(raw, 0, "hint")


static func _normalize(raw: Variant, depth: int, path: String) -> Dictionary:
	if depth > MAX_DEPTH:
		Utils.error(
			"Spec.normalize()",
			"...%s: nested deeper than %d levels (a cycle does this too); the rest is ignored."
			% [path.right(40), MAX_DEPTH],
		)
		return { }
	if raw == null:
		return { }
	if raw is Callable or raw is Array:
		return { "completions": raw }
	if raw is PackedStringArray:
		return { "completions": Array(raw) }
	if raw is int:
		if raw < 0 or raw >= TYPE_MAX:
			_report(path, "%s is not a TYPE_* constant." % _show(raw))
			return { }
		return hint_of(of(raw))
	if raw is Object and raw.get("hint") is Dictionary:
		return copy(raw.get("hint")) # never alias another Param's live hint
	if raw is Dictionary:
		return _clean(raw, depth, path)
	Utils.error(
		"Spec.normalize()",
		"%s: expected a Dictionary, Array, Callable or TYPE_* constant, got %s."
		% [path, type_string(typeof(raw))],
	)
	return { }


## Keys of `over` win; `items` is merged one level down so { completions = [...] } keeps an inferred item type.
static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over:
		if k == "items" and out.has(k) and out[k] is Dictionary and over[k] is Dictionary:
			out[k] = merge(out[k], over[k])
		else:
			out[k] = over[k]
	return out


## The signature spec, from a property-info Dictionary ({ type, hint, hint_string, class_name, usage }), the shape
## get_method_list() / get_property_list() return. A typed enum parameter is resolved through `obj`'s script.
static func from_property(info: Dictionary, obj: Object = null) -> Dictionary:
	var out := of(info.get("type", TYPE_NIL), info.get("hint", 0), info.get("hint_string", ""), obj)
	if (
		info.get("type") == TYPE_INT
		and (info.get("usage", 0) & PROPERTY_USAGE_CLASS_IS_ENUM) and not out.has("enum")
	):
		var found := enum_by_path(info.get("class_name", ""), obj)
		if not found.is_empty():
			out["enum"] = found
	return out


## The spec of the key of a Dictionary[K, V] parameter (empty when untyped).
static func key_of(info: Dictionary, obj: Object = null) -> Dictionary:
	if info.get("hint", 0) != PROPERTY_HINT_DICTIONARY_TYPE:
		return { }
	var parts := String(info.get("hint_string", "")).split(";")
	return element(parts[0], obj) if parts.size() == 2 else { }


# "inf", "-INF", "nan" (any case, optional sign). null when it is not one of the CONSTS.
static func parse_special(s: String) -> Variant:
	var t := s.strip_edges().to_upper()
	var neg := t.begins_with("-")
	if neg or t.begins_with("+"):
		t = t.substr(1)
	if not FLOAT_CONSTS.has(t):
		return null
	return -FLOAT_CONSTS[t] if neg else FLOAT_CONSTS[t]


# Why extract() returned null for a value that looks numeric: "" when it is not a range problem.
static func range_error(val: DCResult) -> String:
	var r = val.value
	if r is String:
		var s := (r as String).strip_edges()
		if s.is_valid_int():
			return "" if int_string_fits(s) else "is outside the integer range"
		if s.is_valid_float():
			r = float(s)
	if r is float:
		if is_nan(r):
			return "is not a number (NaN)"
		if is_inf(r):
			return "is infinite"
		if not float_fits(r):
			return "is outside the integer range"
	return ""


# Internal
# int(float) is undefined outside the 64-bit range and for NaN/inf, so those must not get that far.
static func float_fits(f: float) -> bool:
	return is_finite(f) and f >= -9223372036854775808.0 and f < 9223372036854775808.0


# Digits-only compare against the 64-bit limits (String.to_int would clamp silently).
static func int_string_fits(s: String) -> bool:
	var neg := s.begins_with("-")
	var digits := s.lstrip("+-").lstrip("0")
	if digits.length() != 19:
		return digits.length() < 19
	return digits <= ("9223372036854775808" if neg else "9223372036854775807")


static func _clean(d: Dictionary, depth := 0, path := "hint") -> Dictionary:
	var out := { }
	for k in d:
		var key := str(k)
		var v = d[k]
		match key:
			"type":
				if v is int and v >= 0 and v < TYPE_MAX:
					out[key] = v
				else:
					_report(path, "'type' must be a valid TYPE_* constant, got %s." % _show(v))
			"items":
				out[key] = _normalize(v, depth + 1, path + ".items")
			"fields":
				if not v is Dictionary:
					_report(path, "'fields' must be a Dictionary of key: spec.")
				elif v.size() > MAX_ENTRIES:
					_report(
						path,
						"'fields' has %d entries, the limit is %d." % [v.size(), MAX_ENTRIES],
					)
				else:
					var fields := { }
					for fk in v:
						fields[str(fk)] = _normalize(v[fk], depth + 1, "%s.fields[%s]" % [path, fk])
					out[key] = fields
			"completions":
				if v is Callable:
					out[key] = v
				elif v is Array or v is Dictionary or v is PackedStringArray:
					if v.size() > MAX_ENTRIES:
						_report(
							path,
							"'completions' has %d entries, the limit is %d."
							% [v.size(), MAX_ENTRIES],
						)
					else:
						out[key] = Array(v) if v is PackedStringArray else v
				else:
					_report(path, "'completions' must be an Array, a Dictionary or a Callable.")
			"enum":
				_report(
					path,
					"'enum' is not part of a hint. A closed set is a GDScript enum in the function's signature; "
					+ "to offer names while typing use 'completions'.",
				)
			"min", "max":
				_report(
					path,
					"'%s' is not part of a hint. Check the range inside the handler." % key,
				)
			"choices":
				_report(path, "key 'choices' was removed: offer the names with 'completions'.")
			"suggest":
				_report(path, "key 'suggest' was renamed 'completions'.")
			"unique", "validate":
				_report(path, "key '%s' was removed: check it in the handler." % key)
			_:
				_report(
					path,
					"unknown key '%s' (expected one of: %s)." % [key, ", ".join(HINT_KEYS)],
				)
	return out


static func _report(path: String, problem: String) -> void:
	Utils.error("Spec._clean()", "%s: %s" % [path, problem])


static func _show(v: Variant) -> String:
	if v is String:
		return "String \"%s\"" % v
	return "%s %s" % [type_string(typeof(v)), var_to_str(v)]
