## SHIPPED IN RELEASE: dependency-free. Shapes specs (normalize / merge / hint parsing / reflection / lookup) and numeric parsing for PlainCommand.
## Runtime rules (check) live in the private core/registries/spec.gd, which extends this.
extends RefCounted
## A spec is a plain Dictionary describing one value. Every key is optional:
##   what it is      type  items  fields  enum
##   what to offer   completions
##   what to enforce min  max
## Anywhere a spec is expected you may pass a shorthand instead:
##   Array / Callable → { completions }     TYPE_* constant → { type }     Dictionary → the spec itself
##
## Helpers build specs from Godot's own property hints (the `hint` / `hint_string` pair used by
## @export_*, get_property_list() and get_method_list()):
##   Spec.of(TYPE_INT, PROPERTY_HINT_RANGE, "0,10")
##
## Authors use Param (DCDefinition.Param); this class is its engine.

const KEYS := ["type", "items", "fields", "enum", "completions", "min", "max"]

## Keys that decide whether a value is accepted. Only the auto handler (PlainCommand) enforces them,
## from its own frozen copy (see rules_of); the spec itself only describes the value to the editor.
const RULE_KEYS := ["enum", "min", "max"]

## Limits that keep a hostile or generated spec from crashing or stalling the console. A cycle is also
## caught by MAX_DEPTH: it nests without end. Whatever exceeds a limit is ignored and reported.
const MAX_DEPTH := 16
const MAX_ENTRIES := 10000 # per `fields`, `enum` or `completions`
const MAX_LABEL_LENGTH := 256 # an `enum` label

const FLOAT_CONSTS := { "INF": INF, "NAN": NAN }

## What each packed array holds. A packed type implies this as its `items` spec (see of()).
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


## A value of `type` refined by a property hint:
##   PROPERTY_HINT_ENUM "A,B:5,C"           → enum               PROPERTY_HINT_ENUM_SUGGESTION "a,b" → completions
##   PROPERTY_HINT_RANGE "0,100,1"          → min / max          PROPERTY_HINT_ARRAY_TYPE            → items
##   PROPERTY_HINT_DICTIONARY_TYPE "K;V"    → fields["*"]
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
		PROPERTY_HINT_RANGE:
			_range(out, type, hint_string)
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


static func enum_of(source: Variant) -> Dictionary:
	if source is Dictionary:
		return source
	if source is Array or source is PackedStringArray:
		var names := { }
		for n in source:
			names[str(n)] = str(n)
		return names
	if source is String:
		return parse_enum(source)
	return { }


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


## The rules half of a spec: RULE_KEYS plus `type`, `items` and `fields` kept as the frame the rules hang on
## (completions are dropped). Independent of `spec`: later edits to either do not reach the other.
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


## A deep, independent copy of a spec. Nested items / fields / enum are copied too.
static func copy(spec: Dictionary) -> Dictionary:
	return spec.duplicate(true)


static func normalize(raw: Variant) -> Dictionary:
	return _normalize(raw, 0, "spec")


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
		return of(raw)
	if raw is Object and raw.get("spec") is Dictionary:
		return copy(raw.get("spec")) # never alias another Param's live spec
	if raw is Dictionary:
		return _clean(raw, depth, path)
	Utils.error(
		"Spec.normalize()",
		"%s: expected a Dictionary, Array, Callable or TYPE_* constant, got %s."
		% [path, type_string(typeof(raw))],
	)
	return { }


## Keys of `over` win; `items` is merged one level down so { min = 1 } keeps an inferred item type.
static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over:
		if k == "items" and out.has(k) and out[k] is Dictionary and over[k] is Dictionary:
			out[k] = merge(out[k], over[k])
		else:
			out[k] = over[k]
	_check_bounds(out, "spec")
	return out


## The same, from a property-info Dictionary ({ type, hint, hint_string, class_name, usage }), the shape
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


static func _range(out: Dictionary, type: int, hint_string: String) -> void:
	var p := hint_string.split(",")
	if p.size() < 2 or not (p[0].is_valid_float() and p[1].is_valid_float()):
		return
	if not (is_finite(p[0].to_float()) and is_finite(p[1].to_float())):
		return
	var whole := type == TYPE_INT
	if not hint_string.contains("or_less"):
		out["min"] = int(p[0].to_float()) if whole else p[0].to_float()
	if not hint_string.contains("or_greater"):
		out["max"] = int(p[1].to_float()) if whole else p[1].to_float()


static func _clean(d: Dictionary, depth := 0, path := "spec") -> Dictionary:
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
			"enum":
				var names = _enum_of(v, path)
				if names != null:
					out[key] = names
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
			"min", "max":
				if v is int or (v is float and is_finite(v)):
					out[key] = v
				elif v is float:
					_report(path, "'%s' must be a finite number, got %s." % [key, _show(v)])
				else:
					_report(path, "'%s' must be a number, got %s." % [key, _show(v)])
			"choices":
				_report(path, "key 'choices' was renamed 'enum'.")
			"suggest":
				_report(path, "key 'suggest' was renamed 'completions'.")
			"unique", "validate":
				_report(path, "key '%s' was removed: check it in the handler." % key)
			_:
				_report(path, "unknown key '%s' (expected one of: %s)." % [key, ", ".join(KEYS)])
	_check_bounds(out, path)
	return out


# { label: value } for an enum given as a Dictionary, an Array of names or a PackedStringArray; null when
# the whole `enum` is unusable. A bad entry is dropped and reported, the rest still counts.
static func _enum_of(v: Variant, path: String) -> Variant:
	if not (v is Dictionary or v is Array or v is PackedStringArray):
		_report(path, "'enum' must be an enum, a { name: value } Dictionary or an Array of names.")
		return null
	if v.size() > MAX_ENTRIES:
		_report(path, "'enum' has %d entries, the limit is %d." % [v.size(), MAX_ENTRIES])
		return null
	var out := { }
	var seen := { }
	for entry in v:
		var label := str(entry)
		var value = v[entry] if v is Dictionary else label
		var problem := ""
		if label.is_empty():
			problem = "has an empty label"
		elif label.length() > MAX_LABEL_LENGTH:
			problem = "has a label longer than %d characters" % MAX_LABEL_LENGTH
		elif seen.has(label.to_lower()):
			problem = "repeats the label '%s' (labels match ignoring case)" % label
		elif value is Object or value is Callable or value is Signal:
			problem = "maps '%s' to a %s, which cannot be written as text" % [
				label,
				type_string(typeof(value)),
			]
		if problem.is_empty():
			seen[label.to_lower()] = true
			out[label] = value
		else:
			_report(path, "'enum' %s; that entry is ignored." % problem)
	return out


# min above max: nothing could pass. Both are kept, so the command fails loudly instead of quietly
# losing the rule.
static func _check_bounds(spec: Dictionary, path: String) -> void:
	if spec.has("min") and spec.has("max") and spec["min"] > spec["max"]:
		_report(
			path,
			"'min' (%s) is greater than 'max' (%s): no value could pass."
			% [spec["min"], spec["max"]],
		)


static func _report(path: String, problem: String) -> void:
	Utils.error("Spec._clean()", "%s: %s" % [path, problem])


static func _show(v: Variant) -> String:
	if v is String:
		return "String \"%s\"" % v
	return "%s %s" % [type_string(typeof(v)), var_to_str(v)]
