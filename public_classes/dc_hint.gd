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
		h._data["items"] = Spec.normalize(unwrap(item))
	return h


## A Dictionary with the given fields: { key: schema }. A key ending in "!" is required, "?" optional.
static func dict(fields: Dictionary = { }) -> DCHint:
	var h := DCHint.new()
	for key in fields:
		h.field(key, fields[key])
	return h


## What `hint` stands for as plain data: a DCHint becomes its Dictionary, anything else is returned as is.
static func unwrap(hint: Variant) -> Variant:
	return hint.build() if hint is DCHint else hint


## Adds to the hint. Array / Callable (must not await) -> suggestions, TYPE_* -> type, Dictionary -> a full hint.
## Suggestions as a Dictionary go under the key: { "completions": { label: insert_variant | { insert_variant, quotes } } }.
func suggest(source: Variant) -> DCHint:
	_data = Spec.merge(_data, Spec.normalize(unwrap(source)))
	return self


func field(key: String, schema: Variant) -> DCHint:
	var name := key.trim_suffix("!").trim_suffix("?")
	if key.ends_with("!") or (schema is DCHint and schema.is_required):
		name += "!"
	var fields: Dictionary = _data.get("fields", { })
	for s in ["", "!", "?"]:
		fields.erase(name.trim_suffix("!") + s)
	fields[name] = Spec.normalize(unwrap(schema))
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
	return Spec.copy(_data)
