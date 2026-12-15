# dc_type.gd
# A type such as Vector2(1, 2): its name, calling forms and constants.
# Analogous to DCDefinition for commands. Public, fluent, data only.
#
#   var t := DCType.new("Meters", "A distance in meters.", ["m"])   # aliases only here
#   t.returns(TYPE_FLOAT)
#   t.constant("ONE", 1.0)
#   t.signature("From a number", [DCType.Part.number("amount")], func(a): return a)
#   DCKit.register_type(t)
#
# Signatures are the source of truth: the info-panel hints and the runtime handler are both
# generated from them when the type is registered. For full control set a raw handler with
# use_handler(); it then wins and the signatures only describe the type to the user.
# After registration the type is sealed: every builder warns and does nothing.
class_name DCType
extends RefCounted

const Spec := preload("./helper_class/spec_base.gd")
const Utils = preload("../utils/utils.gd")

var name: String # Exact type name as registered   e.g. "Vector3"
var description: String # BBCode — shown in info panel header
var signatures: Array = [] # Array[DCType.Signature] — all valid calling forms
var handler: Callable # (parts: Array) -> Variant | DCResult — raw override, optional
var return_type := -1 # Variant type this type produces (set with returns())
var constants: Dictionary = { } # NAME → value; names are upper case
var is_builtin := false # True = sealed by the registry; cannot be replaced
var aliases: PackedStringArray:
	get:
		return _aliases
var _aliases: PackedStringArray = []
var _sealed := false


func _init(
	p_name: String,
	p_description := "",
	p_aliases: PackedStringArray = PackedStringArray(),
) -> void:
	name = p_name
	description = p_description
	_aliases = p_aliases


# How a value of this type is written back as source text (see canonical()).
var canonical_fn: Callable
var canonical_when: Callable


#region Fluent builders (until the type is registered)
## The Variant type this type produces, e.g. TYPE_VECTOR2. Required.
func returns(p_type: int) -> DCType:
	if _check_open("returns"):
		return_type = p_type
	return self


## A named constant, matched case-insensitively: Vector2(UP).
func constant(p_name: String, p_value: Variant) -> DCType:
	if _check_open("constant"):
		constants[p_name.to_upper()] = p_value
	return self


## Adds every entry of `p_values` as a constant (see constant()).
func constants_from(p_values: Dictionary) -> DCType:
	if _check_open("constants_from"):
		for key in p_values:
			constants[str(key).to_upper()] = p_values[key]
	return self


## How to write a value of this type back as source, e.g. Vector2(1, 0).
## `p_decompose(value)` returns the parts to write, in the order of one of the signatures, or null
## when the value cannot be written. Numbers, bools and strings are written as they are, other values
## through their own type, and DCType.Call.of(name, parts) names a type explicitly.
## When several types return the same Variant type (Array / TypedArray), `p_when(value) -> bool`
## picks the one that fits.
func canonical(p_decompose: Callable, p_when := Callable()) -> DCType:
	if _check_open("canonical"):
		canonical_fn = p_decompose
		canonical_when = p_when
	return self


## One calling form. `p_build` receives one converted value per part and returns the value,
## or DCResult.fail("…") for a rule that spans several parts.
func signature(p_desc: String, p_parts: Array, p_build: Callable) -> DCType:
	if _check_open("signature"):
		signatures.append(Signature.new(p_desc, p_parts, p_build, false))
	return self


## Like signature(), but the last part repeats; `p_build` receives ONE Array of all values.
func variadic_signature(p_desc: String, p_parts: Array, p_build: Callable) -> DCType:
	if _check_open("variadic_signature"):
		signatures.append(Signature.new(p_desc, p_parts, p_build, true))
	return self


## Full control: (parts: Array[DCResult]) -> Variant | DCResult. Wins over the signatures.
func use_handler(p_handler: Callable) -> DCType:
	if _check_open("use_handler"):
		handler = p_handler
	return self

#endregion


#region Registry-facing
## Called by the registry on success. Nothing can be changed afterwards.
func seal() -> void:
	_sealed = true


## Called by the registry when the type is removed, so it can be edited and registered again.
func unseal() -> void:
	_sealed = false


func is_sealed() -> bool:
	return _sealed


## First problem that makes this type unregistrable, "" when it is fine.
func validate() -> String:
	if name.is_empty() or "." in name or not name.is_valid_identifier():
		return "type name '%s' must be a plain identifier." % name
	if return_type < 0:
		return "call returns(TYPE_…) so other types can refer to it."
	if signatures.is_empty() and not handler.is_valid():
		return "needs at least one signature() or a handler."
	for s: Signature in signatures:
		if not s.build.is_valid() and not handler.is_valid():
			return "signature '%s' has no build function." % s.description
		if s.variadic and s.parts.is_empty():
			return "signature '%s' is variadic but has no part to repeat." % s.description
		var wanted := 1 if s.variadic else s.parts.size()
		if s.build.is_valid() and s.build.get_argument_count() != wanted:
			return (
				"signature '%s': build takes %d argument(s) but needs %d."
				% [s.description, s.build.get_argument_count(), wanted]
			)
		var seen := { }
		for p: Part in s.parts:
			if p.kind != "constant" and seen.has(p.name):
				return "signature '%s': part '%s' is listed twice." % [s.description, p.name]
			seen[p.name] = true
	return ""

#endregion


func _check_open(what: String) -> bool:
	if _sealed:
		Utils.warn("DCType('%s').%s()" % [name, what], "already registered, call ignored")
		return false
	return true


func _to_string() -> String:
	return "DCType(%s)[%d sigs, builtin=%s]" % [name, signatures.size(), is_builtin]


#region Signature inner class
# One valid calling convention for a type.
# A type can have multiple signatures — e.g. Vector3 has three:
#   Vector3()          zero-argument form
#   Vector3(name)      named constant
#   Vector3(x, y, z)  component form
#
# Analogous to an Overload on a command definition.
class Signature extends RefCounted:
	var description: String # Short label  e.g. "XYZ components"
	var parts: Array # Array[Part]
	var build: Callable # (values…) -> Variant | DCResult.fail(...). Variadic: (values: Array)
	var variadic := false # true = the last part repeats


	func _init(
		p_desc: String,
		p_parts: Array = [],
		p_build := Callable(),
		p_variadic := false,
	) -> void:
		description = p_desc
		parts = p_parts
		build = p_build
		variadic = p_variadic


	# Builds the usage string shown in the info panel.
	# e.g.  "Vector3(x, y, z)"   "Color()"   "Vector3(name)"
	func usage(type_name: String) -> String:
		if parts.is_empty():
			return "%s()" % type_name
		var labels := parts.map(
			func(p: Part):
				return p.name,
		)
		return "%s(%s)" % [type_name, ", ".join(labels)]


	# True when this signature could match the given committed part count.
	# Used by the autocomplete/info panel to decide which signatures remain viable.
	func matches_count(count: int) -> bool:
		return count <= parts.size()


	func _to_string() -> String:
		return "Signature(%s)[%d parts]" % [description, parts.size()]

#endregion


#region Part inner class
# Describes one slot inside a type signature.
# Analogous to DCParam, but for type parts instead of command arguments.
#
# accepted_types
#
#   An optional Array[int] of Godot TYPE_* constants (see @GlobalScope).
#   Used ONLY by the hint provider to warn the user while they are typing.
#   The executor never reads this field — the type handler is always
#   responsible for validating what it receives at runtime.
#
#   Empty array (default) = accept anything — hint system shows no type warning.
#
#   Example:
#     Part.new("x", "<float>").accepts([TYPE_INT, TYPE_FLOAT, TYPE_STRING])
#
#   Common constants:
#     TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING,
#     TYPE_VECTOR2, TYPE_VECTOR3, TYPE_COLOR, TYPE_RECT2, …
#     (full list in Godot docs: @GlobalScope.Variant.Type)
#
# validator vs accepted_types
#
#   validator      — called when the user is typing a LITERAL string value.
#                    Receives the raw string, returns "" (ok) or error message.
#                    Used for range checks, enum membership, format checks.
#
#   accepted_types — checked when the slot receives a non-literal value
#                    (from a nested type or command).
#                    Purely advisory for the hint UI — not enforced at runtime.
#
# Usage:
#   Part.new("x", "<float>", "World-space X component")
#   Part.new("name", "<const>", "Named constant").completions(fn).validate(fn)
#   Part.new("pos", "<Vector2>").accepts([TYPE_VECTOR2, TYPE_STRING])

## A call to write as source: used inside canonical() results to name a type explicitly.
class Call extends RefCounted:
	var type_name: String
	var parts: Array


	static func of(p_type_name: String, p_parts: Array = []) -> Call:
		var c := Call.new()
		c.type_name = p_type_name
		c.parts = p_parts
		return c


class Part extends RefCounted:
	var name: String # Slot label shown in the info panel   e.g. "x"
	var type_hint: String # Type label                           e.g. "<float>"
	var description: String # BBCode — shown below the slot label
	var validator: Callable # (value: String) -> String   empty string = valid
	var spec: Variant:
		# see Spec; assign any shorthand to replace it, completions() adds to it
		get:
			return _spec
		set(value):
			_spec = Spec.normalize(value)
	var _spec: Dictionary = { }
	var accepted_types: Array # Array[int] TYPE_* constants — hint system only, never enforced
	var kind := "custom" # number | integer | of | constant | custom — what the engine does with it
	var type_name := "" # kind "of": registered type this part accepts, looked up by name on first use
	var target_type := -1 # kind "of": Variant type; -1 = take it from the named type's returns()
	var extract: Callable # kind "custom": (DCResult) -> value, or null when it does not fit
	var expected := "" # kind "custom": completes "expected …" in error messages
	var why: Callable # kind "custom": optional (DCResult) -> String, extra reason for an error
	var accepts_set := false # true once accepts() was called (an empty list then means "none")


	func _init(p_name: String, p_type_hint: String = "", p_desc: String = "") -> void:
		name = p_name
		type_hint = p_type_hint
		description = p_desc


	# Fluent builders
	func describe(text: String) -> Part:
		description = text
		return self


	func validate(fn: Callable) -> Part:
		validator = fn
		return self


	func completions(source: Variant) -> Part:
		_spec = Spec.merge(_spec, Spec.normalize(source))
		return self


	# Sets the accepted Godot TYPE_* constants for the hint system.
	# Has NO effect on executor behaviour — purely advisory.
	# Pass multiple types when the slot can meaningfully receive more than one:
	#   .accepts([TYPE_FLOAT, TYPE_STRING])
	func accepts(types: Array) -> Part:
		accepted_types = types
		accepts_set = true
		return self


	## Extra reason appended to a failed custom part: (DCResult) -> String.
	func explain_with(fn: Callable) -> Part:
		why = fn
		return self


	#region Factories — the engine fills in hints and parsing when the type is registered
	## A float: numbers and numeric text.
	static func number(p_name: String, p_desc := "") -> Part:
		var p := Part.new(p_name, "", p_desc)
		p.kind = "number"
		return p


	## An integer: whole numbers, hex text, range-checked.
	static func integer(p_name: String, p_desc := "") -> Part:
		var p := Part.new(p_name, "", p_desc)
		p.kind = "integer"
		return p


	## A value of another registered type, by name ("Vector3", or one you registered yourself).
	## The name is looked up when the part is first used; an unknown name fails at that point.
	static func of(p_type_name: String, p_name: String, p_desc := "") -> Part:
		var p := Part.new(p_name, "<%s>" % p_type_name, p_desc)
		p.kind = "of"
		p.type_name = p_type_name
		return p


	## One of the type's own constants, typed literally by the user (Vector2(UP)).
	static func constant() -> Part:
		var p := Part.new("name", "", "")
		p.kind = "constant"
		return p


	## Your own parsing: p_extract(DCResult) returns the value, or null when it does not fit.
	## p_expected completes the error "expected …".
	static func custom(
		p_name: String,
		p_type_hint: String,
		p_desc: String,
		p_extract: Callable,
		p_expected: String,
	) -> Part:
		var p := Part.new(p_name, p_type_hint, p_desc)
		p.kind = "custom"
		p.extract = p_extract
		p.expected = p_expected
		return p

	#endregion

	#region Hint helpers

	# Returns true when the given Godot type constant is in accepted_types.
	# Always returns true when accepted_types is empty (= accept anything).
	# Used by the hint provider — not the executor.
	func hints_accepts_type(godot_type: int) -> bool:
		if accepted_types.is_empty():
			return true
		return godot_type in accepted_types


	# Human-readable label for the accepted types — shown in the info panel
	# when the user passes a non-literal value into this slot.
	# Returns "" when accepted_types is empty.
	func accepted_types_label() -> String:
		if accepted_types.is_empty():
			return ""
		var names: Array = accepted_types.map(
			func(t: int) -> String:
				return type_string(t),
		)
		return ", ".join(names)

	# Built-in validators (static helpers for convenience)
	#
	# These are for LITERAL string validation only (user typing).
	# They skip variable references ($...) because those are resolved later.

	# Accepts any valid float string.
	static func float_validator() -> Callable:
		return func(value: String) -> String:
			if value.is_empty() or value.begins_with("$"):
				return ""
			if (
				value.is_valid_float()
				or value.to_lower().trim_prefix("-").trim_prefix("+") in ["inf", "nan"]
			):
				return ""
			return "'%s' is not a number." % value


	# Accepts only values present in `options` (case-insensitive).
	static func enum_validator(options: Array) -> Callable:
		var upper := options.map(
			func(s):
				return (s as String).to_upper(),
		)
		return func(value: String) -> String:
			if value.is_empty() or value.begins_with("$"):
				return ""
			if value.to_upper() in upper:
				return ""
			return "'%s' is not valid. Expected one of: %s." % [value, ", ".join(options)]


	# Accepts floats in the 0.0–1.0 range.
	static func unit_float_validator() -> Callable:
		return func(value: String) -> String:
			if value.is_empty() or value.begins_with("$"):
				return ""
			if not value.is_valid_float():
				return "'%s' is not a number." % value
			var f := float(value)
			if f < 0.0 or f > 1.0:
				return "%s is out of range — must be 0.0 to 1.0." % value
			return ""
	#endregion
#endregion
