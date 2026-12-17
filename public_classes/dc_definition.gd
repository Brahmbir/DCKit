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
## Read from the function's signature when the command is built and never edited afterwards: it alone decides
## what the framework refuses and what the analyzer flags. A manual handler has none.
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
	## What this parameter is and what to offer while the user types: `type`, `items`, `fields`, `completions`
	## (see Spec). It only helps: it never refuses a value. Assign any shorthand (Array, Callable, TYPE_*,
	## Dictionary) to replace it; completions() adds to it. Treat what you read as read-only.
	var hint: Variant:
		get:
			return _hint
		set(value):
			_hint = Spec.normalize(value)
	var _hint: Dictionary = { }
	## If true, this parameter consumes all remaining tokens.
	var is_rest := false

	## By default an argument command may return no value (DCResult.done). Set true via expect_value()
	## to fail when it does. Params whose hint names a type, items or fields imply it.
	var expects_value := false

	## Inside Param.dictionary(): this field must be present.
	var is_required := false


	func _init(p_name: String, p_hint: Variant = null) -> void:
		name = p_name
		_hint = Spec.normalize(p_hint)


	## A deep copy of `param`'s hint ({} for null), safe to edit or reuse in another Param.
	static func copy_hint(param: Param) -> Dictionary:
		return { } if param == null else Spec.copy(param.hint)


	static func scalar(name := "") -> ScalarParam:
		return ScalarParam.new(name)


	static func array(item: Variant = null, name := "") -> ArrayParam:
		return ArrayParam.new(item, name)


	static func dictionary(fields: Dictionary = { }, name := "") -> DictionaryParam:
		return DictionaryParam.new(fields, name)


	func describe(text: String) -> Param:
		description = text
		return self


	## Adds to the hint. Array / Callable (must not await) -> suggestions, TYPE_* -> type, Dictionary -> a full hint.
	## Suggestions as a Dictionary go under the key: { "completions": { label: insert_variant | { insert_variant, quotes } } }.
	## The names of a closed set (a GDScript enum in a plain function's signature) are offered automatically.
	func completions(source: Variant) -> Param:
		_hint = Spec.merge(_hint, Spec.normalize(source))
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
		for k in ["type", "items", "fields"]:
			if _hint.has(k):
				return true
		return false


class ScalarParam extends Param:
	## Gives the value a type and, through a property hint, what to offer for it:
	## PROPERTY_HINT_ENUM and PROPERTY_HINT_ENUM_SUGGESTION offer their names. A range (PROPERTY_HINT_RANGE)
	## is not part of a hint: check it inside the handler.
	func typed(
		type: int,
		hint: PropertyHint = PROPERTY_HINT_NONE,
		hint_string: String = "",
	) -> ScalarParam:
		if hint == PROPERTY_HINT_RANGE:
			Utils.error(
				"DCDefinition.ScalarParam.typed()",
				"a range is not part of a hint and is ignored. Check it inside the handler.",
			)
			hint = PROPERTY_HINT_NONE
		_hint = Spec.merge(_hint, Spec.hint_of(Spec.of(type, hint, hint_string)))
		return self


class ArrayParam extends Param:
	func _init(item: Variant = null, p_name := "") -> void:
		super(p_name)
		if item != null:
			_hint["items"] = Spec.normalize(item)


class DictionaryParam extends Param:
	func _init(fields: Dictionary = { }, p_name := "") -> void:
		super(p_name)
		for key in fields:
			field(key, fields[key])


	func field(key: String, schema: Variant) -> DictionaryParam:
		var name := key.trim_suffix("!").trim_suffix("?")
		if key.ends_with("!") or (schema is Param and schema.is_required):
			name += "!"
		var fields: Dictionary = _hint.get("fields", { })
		for s in ["", "!", "?"]:
			fields.erase(name.trim_suffix("!") + s)
		fields[name] = Spec.normalize(schema)
		_hint["fields"] = fields
		return self


	func open(value: Variant = null) -> DictionaryParam:
		return field("*", value)
