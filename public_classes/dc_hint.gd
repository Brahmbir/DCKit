## Builds a hint: what a value is and what to offer while the user types. A Param stores the result.
## A hint only helps, it never refuses a value. Wherever a hint is expected a shorthand works too
## (Array / Callable -> suggestions, TYPE_* -> type, Dictionary -> the hint itself); a builder is for nesting.
##
##   DCHint.array(DCHint.of(TYPE_STRING))
##   DCHint.dict({ "name!": TYPE_STRING, "tags": DCHint.array(TYPE_STRING) }).open()
class_name DCHint
extends RefCounted

const Utils := preload("../utils/utils.gd")
const Spec := preload("./helper_class/spec_base.gd")

## What an author may write in a hint.
const HINT_KEYS := ["type", "items", "fields", "completions"]

## Limits that keep a hostile or generated hint from crashing or stalling the console. Whatever exceeds a
## limit is ignored and reported.
const MAX_DEPTH := Spec.MAX_DEPTH
const MAX_ENTRIES := 10000 # per `fields` or `completions`

## Inside dict(): this field must be present.
var is_required := false
var _data: Dictionary = { }


## A value of `type`; a property hint adds what to offer for it: PROPERTY_HINT_ENUM and
## PROPERTY_HINT_ENUM_SUGGESTION offer their names. A range is not part of a hint: check it in the handler.
static func of(type: int, hint: PropertyHint = PROPERTY_HINT_NONE, hint_string := "") -> DCHint:
	if hint == PROPERTY_HINT_RANGE:
		Utils.error(
			"DCHint.of()",
			"a range is not part of a hint and is ignored. Check it inside the handler.",
		)
		hint = PROPERTY_HINT_NONE
	var h := DCHint.new()
	h._data = Spec.hint_of(Spec.of(type, hint, hint_string))
	return h


## An Array whose items look like `item` (a DCHint or any shorthand).
static func array(item: Variant = null) -> DCHint:
	var h := DCHint.new()
	if item != null:
		h._data["items"] = normalize(item)
	return h


## A Dictionary with the given fields: { key: schema }. A key ending in "!" is required, "?" optional.
static func dict(fields: Dictionary = { }) -> DCHint:
	var h := DCHint.new()
	for key in fields:
		h.field(key, fields[key])
	return h


## Adds to the hint. Array / Callable (must not await) -> suggestions, TYPE_* -> type, Dictionary -> a full hint.
## Suggestions as a Dictionary go under the key: { "completions": { label: insert_variant | { insert_variant, quotes } } }.
func suggest(source: Variant) -> DCHint:
	_data = merge(_data, normalize(source))
	return self


func field(key: String, schema: Variant) -> DCHint:
	var name := key.trim_suffix("!").trim_suffix("?")
	if key.ends_with("!") or (schema is DCHint and schema.is_required):
		name += "!"
	var fields: Dictionary = _data.get("fields", { })
	for s in ["", "!", "?"]:
		fields.erase(name.trim_suffix("!") + s)
	fields[name] = normalize(schema)
	_data["fields"] = fields
	return self


## Any other key is allowed, with this schema.
func open(value: Variant = null) -> DCHint:
	return field("*", value)


## Marks this hint as a required field when it is nested in dict() / field().
func required() -> DCHint:
	is_required = true
	return self


## The hint as a plain Dictionary: an independent copy.
func build() -> Dictionary:
	return copy(_data)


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
			"DCHint.normalize()",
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
		return Spec.hint_of(Spec.of(raw))
	if raw is DCHint:
		return raw.build()
	if raw is Object and raw.get("hint") is Dictionary:
		return copy(raw.get("hint")) # never alias another Param's live hint
	if raw is Dictionary:
		return _clean(raw, depth, path)
	Utils.error(
		"DCHint.normalize()",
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
	Utils.error("DCHint.normalize()", "%s: %s" % [path, problem])


static func _show(v: Variant) -> String:
	if v is String:
		return "String \"%s\"" % v
	return "%s %s" % [type_string(typeof(v)), var_to_str(v)]
