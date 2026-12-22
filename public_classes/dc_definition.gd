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

const Utils = preload("../utils/utils.gd")


## One parameter slot on a command. Purely descriptive — validation is the handler's job, and can use to use to build validation.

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

## While not log ok result only.
var log_mode := LogMode.NORMAL
var _fixed_arity := false
var _aliases: PackedStringArray = []
var _deprecated := false
var _deprecated_message := ""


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


## Describes one command parameter for people: the info panel, signature help and suggestions read it, and
## nothing at runtime does. Plain data, safe to edit at any time; what a command accepts is enforced elsewhere.
class Param extends RefCounted:
	## Display label shown in the info panel param list.
	var name: String
	## Optional BBCode description shown in the info panel below the param name.
	## Leave empty when the param is self-explanatory from the command description (BBCode).
	var description: String
	## What this parameter is and what to offer while the user types: `type`, `items`, `fields`, `completions`
	## (see DCHint). Assign a DCHint or any shorthand (Array, Callable, TYPE_*, Dictionary) and it is normalized.
	## What you read is live: edit it in place if you like, readers re-check it (see read_hint).
	var hint: Variant:
		get:
			return _hint
		set(value):
			_hint = DCHint.normalize(value)
	var _hint: Dictionary = { }
	## If true, this parameter consumes all remaining tokens.
	var is_rest := false

	var _read: Dictionary = { }
	var _read_hash := -1


	func _init(p_name: String, p_hint: Variant = null) -> void:
		name = p_name
		_hint = DCHint.normalize(p_hint)


	func describe(text: String) -> Param:
		description = text
		return self


	## Adds to the hint, keeping what it already says. Array / Callable (must not await) -> suggestions,
	## TYPE_* -> type, DCHint / Dictionary -> a hint. The names of a closed set (a GDScript enum in a plain
	## function's signature) are offered automatically.
	func completions(source: Variant) -> Param:
		var merged := DCHint.merge(_hint, DCHint.normalize(source))
		_hint.clear()
		_hint.merge(merged)
		return self


	func rest() -> Param:
		is_rest = true
		return self


	## The hint for readers: re-checked, so an in-place edit that broke its shape is reported and left out
	## instead of trusted.
	## Shared cache: do not modify.
	func read_hint() -> Dictionary:
		var h := _hint.hash() # deep, so in-place edits change it
		if h != _read_hash:
			_read = DCHint.normalize(_hint)
			_read_hash = h
		return _read
