## Immutable-ish record for one registered command.
## Executor reads handler only. HintProvider reads everything except handler.
##
## [b]Arg resolution[/b]
##
## All commands are lazy by default. The executor never pre-resolves arguments.
## Every handler pulls arguments on demand via ctx.arg(n) or ctx.all_args().
## This means control flow commands (if, try, loop) work the same way as any
## other command — there is no special declaration needed.
class_name DCDefinition
extends RefCounted

enum LogMode {
	NORMAL,
	HIDDEN_SUCCESS,
	HIDDEN_ALL,
}

const PlainCommand = preload("./helper_class/plain_command.gd")
const Utils = preload("../utils/utils.gd")


## One parameter slot on a command. Purely descriptive — validation is the handler's job, and can use to use to build validation.
const Spec := preload("./helper_class/spec_base.gd")

## Exact case as registered — key in registry.
var name: String
## BBCode; shown in info panel — supports full formatting.
var description: String
## (ctx: DCContext) -> DCResult
var handler: Callable
## Ordered, matches handler's expected args.
var params: Array[Param]
## True = unregister denied; changeable via registry.
var locked: bool

var aliases: PackedStringArray:
	get:
		return _aliases
	set(_value):
		Utils.error("DCDefinition.aliases", "read-only property, assignment ignored")
var deprecated: bool:
	get:
		return _deprecated
	set(_value):
		Utils.error("DCDefinition.deprecated", "read-only property, assignment ignored")
var deprecated_message: String:
	get:
		return _deprecated_message
	set(_value):
		Utils.error("DCDefinition.deprecated_message", "read-only property, assignment ignored")

## True for a command built from a plain function: its param count is the function's argument count and
## never changes, so params can be updated but not added, inserted or removed.
var is_fixed_arity: bool:
	get:
		return _fixed_arity
	set(_value):
		Utils.error("DCDefinition.is_fixed_arity", "read-only property, assignment ignored")

## One rule tree per param (see Spec.rules_of), filled only for a command built from a plain function.
## This is the auto handler's own copy: it alone decides what the framework refuses. A manual handler has none.
var rules: Array[Dictionary]:
	get:
		return _rules
	set(_value):
		Utils.error("DCDefinition.rules", "read-only property, assignment ignored")

## While not log ok result only.
var log_mode := LogMode.NORMAL
var _fixed_arity := false
var _rules: Array[Dictionary] = []
var _aliases: PackedStringArray = []
var _deprecated := false
var _deprecated_message := ""


## Builds a definition from a named, typed function. Returns null (after an error) when it is refused: a
## lambda, or a function taking an Object. See PlainCommand.refusal().
static func from_function(p_name: String, fn: Callable, p_description: String = "") -> DCDefinition:
	return PlainCommand.build(p_name, fn, p_description)


## Why register()/from_function() would refuse `fn`; "" when it accepts it.
static func refusal(fn: Callable) -> String:
	return PlainCommand.refusal(fn)


func _init(
	p_name: String,
	p_handler: Callable,
	p_description := "",
	p_params: Array = [],
	p_locked := false,
) -> void:
	name = p_name
	handler = p_handler
	description = p_description
	for p in p_params:
		params.append(p if p is Param else Param.new(str(p)))
	locked = p_locked


## Adds a single alias, if not already present.
func alias(new_alias: String) -> DCDefinition:
	if not _aliases.has(new_alias):
		_aliases.append(new_alias)
	return self


## Adds multiple aliases at once, skipping duplicates.
func alias_many(new_alias_array: PackedStringArray) -> DCDefinition:
	for new_alias in new_alias_array:
		if not _aliases.has(new_alias):
			_aliases.append(new_alias)
	return self


func unalias(_alias: String) -> DCDefinition:
	var i := _aliases.find(_alias)
	if i >= 0:
		_aliases.remove_at(i)
	return self


func clear_aliases() -> DCDefinition:
	_aliases.clear()
	return self


## Marks this command as deprecated, with an optional message shown to users.
func deprecate(message: String = "") -> DCDefinition:
	_deprecated = true
	_deprecated_message = message
	return self


## Marks this command as a utility: only failures get logged.
func as_utility() -> DCDefinition:
	log_mode = LogMode.HIDDEN_SUCCESS
	return self


class Param extends RefCounted:
	## Display label shown in the info panel param list.
	var name: String
	## Optional BBCode description shown in the info panel below the param name.
	## Leave empty when the param is self-explanatory from the command description (BBCode).
	var description: String
	## What this parameter is and what to offer for it — see Spec. Assign any shorthand
	## (Array, Callable, TYPE_*, Dictionary) to replace it; completions() adds to it.
	var spec: Variant:
		get:
			return _spec
		set(value):
			_spec = Spec.normalize(value)
	var _spec: Dictionary = { }
	## If true, this parameter consumes all remaining tokens.
	var is_rest := false

	## By default an argument command may return no value (DCResult.done). Set true via expect_value()
	## to fail when it does. Params with a constraining spec (type, enum, min...) imply it.
	var expects_value := false


	func _init(p_name: String, p_spec: Variant = null) -> void:
		name = p_name
		_spec = Spec.normalize(p_spec)

	## Inside Param.dictionary(): this field must be present.
	var is_required := false

	## name → value. Input matching a key resolves to its value before type coercion.
	var enum_values: Dictionary:
		get:
			return _spec.get("enum", { })
		set(value):
			_spec["enum"] = value


	## A deep copy of `param`'s spec ({} for null), safe to edit or reuse in another Param.
	## Param.spec itself is the live dictionary: treat it as read-only.
	static func spec_of(param: Param) -> Dictionary:
		return { } if param == null else Spec.copy(param.spec)


	static func scalar(name := "") -> ScalarParam:
		return ScalarParam.new(name)


	static func array(item: Variant = null, name := "") -> ArrayParam:
		return ArrayParam.new(item, name)


	static func dictionary(fields: Dictionary = { }, name := "") -> DictionaryParam:
		return DictionaryParam.new(fields, name)


	## An enum: a GDScript enum or { name: value } Dictionary, an Array of names, or "A,B:5,C".
	## WARNING: enum values are fixed when the param is registered or merged. They do not refresh, so
	## re-merge the param if the names change (e.g. per level). The user must type a listed name or value:
	## other values, such as a literal Vector3, are rejected by Spec.check.
	func enum_of(source: Variant) -> Param:
		enum_values = Spec.enum_of(source)
		return self


	func describe(text: String) -> Param:
		description = text
		return self


	## Adds to the spec. Array / Callable (must not await) → suggestions, TYPE_* → type, Dictionary → a full spec.
	## Suggestions as a Dictionary go under the key: { "completions": { label: insert_variant | { insert_variant, quotes } } }.
	func completions(source: Variant) -> Param:
		_spec = Spec.merge(_spec, Spec.normalize(source))
		return self


	func required() -> Param:
		is_required = true
		return self


	func rest() -> Param:
		is_rest = true
		return self


	func expect_value() -> Param:
		expects_value = true
		return self


	## True when an argument that returns no value must be rejected for this parameter.
	func enforces_value() -> bool:
		if expects_value:
			return true
		for k in ["type", "items", "fields", "enum", "unique", "min", "max", "validate"]:
			if _spec.has(k):
				return true
		return false


class ScalarParam extends Param:
	func typed(
		type: int,
		hint: PropertyHint = PROPERTY_HINT_NONE,
		hint_string: String = "",
	) -> ScalarParam:
		_spec = Spec.merge(_spec, Spec.of(type, hint, hint_string))
		return self


	func limit(low: Variant = null, high: Variant = null) -> ScalarParam:
		if low != null:
			_spec["min"] = low
		if high != null:
			_spec["max"] = high
		return self


	func validate(fn: Callable) -> ScalarParam:
		_spec["validate"] = fn
		return self


class ArrayParam extends Param:
	func _init(item: Variant = null, p_name := "") -> void:
		super(p_name)
		if item != null:
			_spec["items"] = Spec.normalize(item)


	func unique() -> ArrayParam:
		_spec["unique"] = true
		return self


	func limit(min_items: Variant = null, max_items: Variant = null) -> ArrayParam:
		if min_items != null:
			_spec["min"] = min_items
		if max_items != null:
			_spec["max"] = max_items
		return self


	func validate(fn: Callable) -> ArrayParam:
		_spec["validate"] = fn
		return self


	func enum_of(_source: Variant) -> ArrayParam:
		Utils.error(
			"DCDefinition.ArrayParam.enum_of()",
			"An array's enum belongs to its item: Param.array(Param.scalar().enum_of(...)).",
		)
		return self


class DictionaryParam extends Param:
	func _init(fields: Dictionary = { }, p_name := "") -> void:
		super(p_name)
		for key in fields:
			field(key, fields[key])


	func field(key: String, schema: Variant) -> DictionaryParam:
		var name := key.trim_suffix("!").trim_suffix("?")
		if key.ends_with("!") or (schema is Param and schema.is_required):
			name += "!"
		var fields: Dictionary = _spec.get("fields", { })
		for s in ["", "!", "?"]:
			fields.erase(name.trim_suffix("!") + s)
		fields[name] = Spec.normalize(schema)
		_spec["fields"] = fields
		return self


	func open(value: Variant = null) -> DictionaryParam:
		return field("*", value)


	func limit(min_keys: Variant = null, max_keys: Variant = null) -> DictionaryParam:
		if min_keys != null:
			_spec["min"] = min_keys
		if max_keys != null:
			_spec["max"] = max_keys
		return self


	func validate(fn: Callable) -> DictionaryParam:
		_spec["validate"] = fn
		return self


	func enum_of(_source: Variant) -> DictionaryParam:
		Utils.error(
			"DCDefinition.DictionaryParam.enum_of()",
			"A dictionary's enum belongs to a field: Param.dictionary({ key = Param.scalar().enum_of(...) }).",
		)
		return self
