## Core module: conditional, error-handling, loop, and comparison commands.
##
## Commands are grouped here because they provide the control-flow primitives
## used by DCKit scripts. The module has no service dependencies.
extends DCModule

const MAX_REPEAT_COUNT: int = 1_000
const MAX_WHILE_ITERS: int = 10_000


func get_module_id() -> String:
	return "dckit_logic"


func get_command_definitions() -> Array[DCDefinition]:
	return [
		_if_cmd(),
		_not_cmd(),
		_and_cmd(),
		_or_cmd(),
		_try_cmd(),
		_repeat_cmd(),
		_while_cmd(),
		_cmp_eq_cmd(),
		_cmp_neq_cmd(),
		_cmp_gt_cmd(),
		_cmp_lt_cmd(),
		_cmp_gte_cmd(),
		_cmp_lte_cmd(),
		_cmp_in_cmd(),
		_cmp_contains_cmd(),
		_cmp_empty_cmd(),
	]


#region CONDITIONALS
func _if_cmd() -> DCDefinition:
	return DCDefinition \
			.new(
		"if",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() < 2 or ctx.arg_count() > 3:
				return DCResult.fail("Requires 2 or 3 arguments:  if (condition) (then) [else]")

			var condition := await ctx.arg(0)
			if not condition.success:
				return condition # a failing condition is an error, not "false"
			if _truthy(condition):
				return await ctx.arg(1)

			if ctx.arg_count() == 3:
				return await ctx.arg(2)
			return _ok(_truthy(condition)),
		"Evaluates a condition and runs one of two branches.\n"
		+ "A result is [b]truthy[/b] when its value is not null, zero, empty text, "
		+ "[code]\"false\"[/code], [code]\"no\"[/code] or [code]\"off\"[/code].\n"
		+ "If the condition itself fails, [b]if[/b] fails with that error and runs neither branch.",
		[
			DCDefinition
			.Param
			.new("condition")
			.describe("Command whose result determines the branch."),
			DCDefinition.Param.new("then").describe("Runs when the condition is truthy."),
			DCDefinition.Param.new("else").describe("Runs when the condition is falsy. Optional."),
		],
	)


func _not_cmd() -> DCDefinition:
	return DCDefinition.new(
		"not",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() != 1:
				return DCResult.fail("Requires exactly one argument.")

			var result := await ctx.arg(0)
			return _ok(not _truthy(result)),
		"Returns [b]true[/b] if its argument is falsy, [b]false[/b] if truthy.",
		[DCDefinition.Param.new("value").describe("Any command or literal value.")],
	)


func _and_cmd() -> DCDefinition:
	return DCDefinition.new(
		"and",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() == 0:
				return DCResult.fail("Requires at least one argument.")

			var last := DCResult.say("Success")
			for i in ctx.arg_count():
				last = await ctx.arg(i)
				if not _truthy(last):
					return last

			return last,
		"Evaluates arguments left-to-right; returns the last result if all are truthy, "
		+ "or short-circuits on the first falsy / failed result.",
		[DCDefinition.Param.new("conditions").describe("Two or more commands or values.").rest()],
	)


func _or_cmd() -> DCDefinition:
	return DCDefinition.new(
		"or",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() == 0:
				return DCResult.fail("Requires at least one argument.")

			var last := DCResult.say("Success")
			for i in ctx.arg_count():
				last = await ctx.arg(i)
				if _truthy(last):
					return last

			return last,
		"Evaluates arguments left-to-right; returns the first truthy result "
		+ "or the last result if none are truthy.",
		[DCDefinition.Param.new("conditions").describe("Two or more commands or values.").rest()],
	)
#endregion


#region ERROR HANDLING
func _try_cmd() -> DCDefinition:
	return DCDefinition \
			.new(
		"try",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() == 0 or ctx.arg_count() > 2:
				return DCResult.fail("Requires 1 or 2 arguments:  try (command) [fallback]")

			var result := await ctx.arg(0)
			if result.success:
				return result

			if ctx.is_aborted():
				return result

			if ctx.arg_count() == 2:
				return await ctx.arg(1)

			return DCResult.say("Success"),
		"Runs a command; on failure runs an optional fallback instead of "
		+ "propagating the error. Returns null when the command fails "
		+ "and no fallback is given.",
		[
			DCDefinition.Param.new("command").describe("Command to attempt."),
			DCDefinition
			.Param
			.new("fallback")
			.describe("Runs if the first command fails. Optional."),
		],
	).as_utility()
#endregion


#region LOOPS
func _repeat_cmd() -> DCDefinition:
	return DCDefinition \
			.new(
		"repeat",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() < 2:
				return DCResult.fail("Requires at least 2 arguments: repeat N (command)...")

			var count_result := await ctx.arg(0)
			if not count_result.success:
				return count_result

			var count_string := count_result.value_text()
			var number: Variant = _DCKitNS.Literal.read_int(count_string)
			if number == null:
				return DCResult.fail("N must be a whole number, got '%s'." % count_string)

			var count: int = number
			if count <= 0:
				return DCResult.say("Success")

			if count > MAX_REPEAT_COUNT:
				return DCResult.fail(
					"Count %d exceeds the limit of %d." % [count, MAX_REPEAT_COUNT]
				)

			var last := DCResult.say("Success")
			for _iteration in count:
				if not await ctx.checkpoint():
					return DCResult.fail("Repeat aborted.")
				for arg_index in range(1, ctx.arg_count()):
					last = await ctx.arg(arg_index, false)
					if not last.success:
						return last
			return last,
		"Runs one or more commands [b]N[/b] times and returns the last result.\n"
		+ "Each command is executed in order every iteration.\n"
		+ "Stops immediately if any command fails.\n" + "Maximum %d repetitions." % MAX_REPEAT_COUNT,
		[
			DCDefinition
			.Param
			.new("count")
			.describe("Number of iterations. Must be a whole number."),
			DCDefinition
			.Param
			.new("commands")
			.describe("One or more commands to run each iteration.")
			.rest(),
		],
	)


func _while_cmd() -> DCDefinition:
	return DCDefinition \
			.new(
		"while",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() < 2:
				return DCResult.fail(
					"Requires at least 2 arguments: while (condition) (command)..."
				)

			var last := DCResult.say("Success")
			for _iteration in MAX_WHILE_ITERS:
				if not await ctx.checkpoint():
					return DCResult.fail("While aborted.")
				var condition := await ctx.arg(0, false)
				if not _truthy(condition):
					return last
				for arg_index in range(1, ctx.arg_count()):
					last = await ctx.arg(arg_index, false)
					if not last.success:
						return last
			return DCResult.fail(
				"while stopped after %d iterations: the limit was reached." % MAX_WHILE_ITERS
			),
		"Re-evaluates a condition before every iteration and executes one or more "
		+ "commands while it is truthy.\n" + "Commands are executed in order each iteration.\n"
		+ "Returns the last command result, or an empty string if the body never ran.\n"
		+ "Hard limit: %d iterations; reaching it fails." % MAX_WHILE_ITERS,
		[
			DCDefinition.Param.new("condition").describe("Re-evaluated before each iteration."),
			DCDefinition
			.Param
			.new("commands")
			.describe("One or more commands executed each iteration.")
			.rest(),
		],
	)
#endregion


#region COMPARISONS
func _compare_values(a: Variant, b: Variant) -> bool:
	var na: Variant = _to_number(a)
	var nb: Variant = _to_number(b)
	if na != null and nb != null:
		if na is int and nb is int:
			return na == nb
		if (na is float and is_nan(na)) or (nb is float and is_nan(nb)):
			return _as_text(a) == _as_text(b) # NaN is never equal to itself as a number
		return float(na) == float(nb)
	return _as_text(a) == _as_text(b)


func _as_text(v: Variant) -> String:
	if v == null:
		return ""
	return v if v is String else var_to_str(v)


func _cmp_eq_cmd() -> DCDefinition:
	return DCDefinition.new(
		"cmp.eq",
		func(ctx: DCContext) -> DCResult:
			var arity := _arity_error(ctx, 2)
			if arity != null:
				return arity

			var pair := await _resolve_string_pair(ctx)
			if not pair.success:
				return DCResult.fail(pair.message)

			return _ok(_compare_values(pair.a, pair.b)),
		"Returns [b]true[/b] when both values are equal (numeric or string comparison).",
		[DCDefinition.Param.new("a"), DCDefinition.Param.new("b")],
	)


func _cmp_neq_cmd() -> DCDefinition:
	return DCDefinition.new(
		"cmp.neq",
		func(ctx: DCContext) -> DCResult:
			var arity := _arity_error(ctx, 2)
			if arity != null:
				return arity

			var pair := await _resolve_string_pair(ctx)
			if not pair.success:
				return DCResult.fail(pair.message)

			return _ok(not _compare_values(pair.a, pair.b)),
		"Returns [b]true[/b] when the two values differ (numeric or string comparison).",
		[DCDefinition.Param.new("a"), DCDefinition.Param.new("b")],
	)


func _cmp_gt_cmd() -> DCDefinition:
	return _numeric_comparison_cmd(
		"cmp.gt",
		"Returns [b]true[/b] when [i]a[/i] > [i]b[/i] (numeric comparison).",
		func(a: Variant, b: Variant) -> bool:
			return a > b,
	)


func _cmp_lt_cmd() -> DCDefinition:
	return _numeric_comparison_cmd(
		"cmp.lt",
		"Returns [b]true[/b] when [i]a[/i] < [i]b[/i] (numeric comparison).",
		func(a: Variant, b: Variant) -> bool:
			return a < b,
	)


func _cmp_gte_cmd() -> DCDefinition:
	return _numeric_comparison_cmd(
		"cmp.gte",
		"Returns [b]true[/b] when [i]a[/i] ≥ [i]b[/i] (numeric comparison).",
		func(a: Variant, b: Variant) -> bool:
			return a >= b,
	)


func _cmp_lte_cmd() -> DCDefinition:
	return _numeric_comparison_cmd(
		"cmp.lte",
		"Returns [b]true[/b] when [i]a[/i] ≤ [i]b[/i] (numeric comparison).",
		func(a: Variant, b: Variant) -> bool:
			return a <= b,
	)


func _cmp_in_cmd() -> DCDefinition:
	return DCDefinition.new(
		"cmp.in",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() < 2:
				return DCResult.fail("Requires at least 2 arguments: <value> <candidate>...")

			var value_result := await ctx.arg(0)
			if not value_result.success:
				return value_result

			var value := value_result.value_text()

			for index in range(1, ctx.arg_count()):
				var candidate := await ctx.arg(index)
				if not candidate.success:
					return candidate

				if value == candidate.value_text():
					return DCResult.ok(true)

			return DCResult.ok(false),
		"Returns [b]true[/b] when the first value equals any following candidate (string comparison).",
		[
			DCDefinition.Param.new("value"),
			DCDefinition
			.Param
			.new("candidates")
			.describe("One or more values to compare against.")
			.rest(),
		],
	)


func _cmp_contains_cmd() -> DCDefinition:
	return DCDefinition.new(
		"cmp.contains",
		func(ctx: DCContext) -> DCResult:
			var arity := _arity_error(ctx, 2)
			if arity != null:
				return arity

			var text_result := await ctx.arg(0)
			if not text_result.success:
				return text_result

			var substring_result := await ctx.arg(1)
			if not substring_result.success:
				return substring_result

			var text_value := text_result.value_text()
			var substring := substring_result.value_text()

			return DCResult.ok(text_value.contains(substring)),
		"Returns [b]true[/b] when the first string contains the second string.",
		[DCDefinition.Param.new("text"), DCDefinition.Param.new("substring")],
	)


func _cmp_empty_cmd() -> DCDefinition:
	return DCDefinition.new(
		"cmp.empty",
		func(ctx: DCContext) -> DCResult:
			var arity := _arity_error(ctx, 1)
			if arity != null:
				return arity

			var result := await ctx.arg(0)
			if not result.success:
				return result

			return DCResult.ok(result.value_text().is_empty()),
		"Returns [b]true[/b] when the value is an empty string. Whitespace is not considered empty.",
		[DCDefinition.Param.new("value")],
	)


func _numeric_comparison_cmd(
	command_name: String,
	description: String,
	compare: Callable,
) -> DCDefinition:
	return DCDefinition.new(
		command_name,
		func(ctx: DCContext) -> DCResult:
			var arity := _arity_error(ctx, 2)
			if arity != null:
				return arity

			var pair := await _resolve_numeric_pair(ctx)
			if not pair.success:
				return DCResult.fail(pair.message)

			return _ok(compare.call(pair.a, pair.b)),
		description,
		[DCDefinition.Param.new("a"), DCDefinition.Param.new("b")],
	)
#endregion


#region HELPERS
func _resolve_string_pair(ctx: DCContext) -> _ValuePair:
	var pair := _ValuePair.new()

	var left := await ctx.arg(0)
	if not left.success:
		pair.message = left.full_message()
		return pair

	var right := await ctx.arg(1)
	if not right.success:
		pair.message = right.full_message()
		return pair

	pair.success = true
	pair.a = left.value
	pair.b = right.value

	return pair


func _resolve_numeric_pair(ctx: DCContext) -> _ValuePair:
	var pair := _ValuePair.new()

	var left := await ctx.arg(0)
	if not left.success:
		pair.message = left.full_message()
		return pair

	var right := await ctx.arg(1)
	if not right.success:
		pair.message = right.full_message()
		return pair

	var a: Variant = _to_number(left.value)
	if a == null:
		pair.message = "'%s' is not a number." % left.value_text()
		return pair

	var b: Variant = _to_number(right.value)
	if b == null:
		pair.message = "'%s' is not a number." % right.value_text()
		return pair

	pair.success = true
	pair.a = a
	pair.b = b
	return pair
#endregion


#region NUMBER PARSING
## Returns int/float, or null when [param v] isn't a number in any enabled format.
func _to_number(v: Variant) -> Variant:
	if v is int or v is float:
		return v
	if not v is String:
		return null

	return _DCKitNS.Literal.read_number(v)


# A failed or empty result is false, as are the words "no" and "off".
# Otherwise Literal.to_bool decides; anything it can't read is true.
static func _truthy(result: DCResult) -> bool:
	if not result.success or result.value == null:
		return false
	var value: Variant = result.value
	if value is String or value is StringName:
		if String(value).strip_edges().to_lower() in ["no", "off"]:
			return false
	var truth: Variant = _DCKitNS.Literal.to_bool(value)
	return true if truth == null else truth


## Null when OK. Too few args fails; extra args only warn and are never resolved.
func _arity_error(ctx: DCContext, expected: int) -> DCResult:
	var got := ctx.arg_count()
	if got < expected:
		return DCResult.fail("Expected %d, but received %d." % [expected, got])
	if got > expected:
		_warn(ctx, "Expected %d, but received %d, ignoring the rest." % [expected, got])
	return null


func _warn(ctx: DCContext, msg: String) -> void:
	DCKit.log_warn(msg, ctx.breadcrumb)

#endregion


func _ok(value: Variant) -> DCResult:
	return DCResult.ok(value, "" if value == null else "Success")


## Internal resolved pair used by comparison command handlers.
class _ValuePair:
	var success: bool = false
	var message: String = ""
	var a: Variant
	var b: Variant
