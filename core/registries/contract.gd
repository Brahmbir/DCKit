## What the framework enforces for a command's arguments: one rule tree per param (see Spec.rules_of), whether
## the last param takes every remaining argument, and the signature's names for error messages.
## Built once (PlainCommand today; a rules API for manual handlers later), then owned by the CommandRegistry.
## Every Dictionary and Array in it is read-only, so a stray edit fails loudly instead of changing behaviour.
extends RefCounted

## Display names for error messages, one per param.
var names: Array
## One frozen rule tree per param.
var rules: Array
## True when the last param owns every argument after it.
var is_rest := false
## How many arguments are required; the most allowed is names.size(), unless is_rest.
var min_args := 0


func _init(p_names: Array, p_rules: Array, p_rest := false, p_min := 0) -> void:
	names = _freeze(p_names.duplicate(true))
	rules = _freeze(p_rules.duplicate(true))
	is_rest = p_rest
	min_args = p_min


## The rules for argument `i`; {} when there are none. Past the last param only a rest param still applies.
func rule_at(i: int) -> Dictionary:
	if i < 0 or rules.is_empty():
		return { }
	if i < rules.size():
		return rules[i]
	return rules.back() if is_rest else { }


## Why `given` arguments are the wrong number; "" when it is fine.
func arity_error(given: int) -> String:
	var most := names.size()
	if given >= min_args and (is_rest or given <= most):
		return ""
	var expected := "%d-%d" % [min_args, most] if min_args != most else str(most)
	if is_rest:
		expected = "at least %d" % min_args
	return "expected %s argument(s), got %d." % [expected, given]


func name_at(i: int) -> String:
	if i >= 0 and i < names.size():
		return names[i]
	return names.back() if i >= 0 and is_rest and not names.is_empty() else "arg%d" % i


static func _freeze(v: Variant) -> Variant:
	if v is Dictionary:
		for k in v:
			_freeze(v[k])
		v.make_read_only()
	elif v is Array:
		for e in v:
			_freeze(e)
		v.make_read_only()
	return v
