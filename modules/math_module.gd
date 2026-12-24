## Mathematical commands for DCKit.
## Operands are resolved through DCContext. Whole numbers stay integers and use exact
## 64-bit math (overflow fails); as soon as a decimal is involved the result is a float.
## Infinity and NaN results fail.
extends DCModule

const _INT_MIN := -9223372036854775807 - 1
const _WHOLE_LIMIT := 9.2e18
const _OVERFLOW := "Integer overflow. Use a decimal (for example 1e10) for floating-point math."


func get_module_id() -> String:
	return "dckit_math"


func get_command_definitions() -> Array[DCDefinition]:
	return [
		_add_cmd(),
		_sub_cmd(),
		_mul_cmd(),
		_div_cmd(),
		_mod_cmd(),
		_abs_cmd(),
		_min_cmd(),
		_max_cmd(),
		_clamp_cmd(),
		_round_cmd(),
		_floor_cmd(),
		_ceil_cmd(),
		_sqrt_cmd(),
		_pow_cmd(),
	]


func _add_cmd() -> DCDefinition:
	return _fold_command(
		"math.add",
		"Adds two or more numbers from left to right.",
		func(a: Variant, b: Variant) -> Variant:
			return _add(a, b),
	)


func _sub_cmd() -> DCDefinition:
	return _fold_command(
		"math.sub",
		"Subtracts each following number from the first number, left to right.",
		func(a: Variant, b: Variant) -> Variant:
			return _sub(a, b),
	)


func _mul_cmd() -> DCDefinition:
	return _fold_command(
		"math.mul",
		"Multiplies two or more numbers.",
		func(a: Variant, b: Variant) -> Variant:
			return _mul(a, b),
	)


func _div_cmd() -> DCDefinition:
	return _fold_command(
		"math.div",
		"Divides the first number by each following number, left to right.\n"
		+ "Whole numbers that divide exactly stay whole; otherwise the result is a decimal. "
		+ "Division by zero fails.",
		func(a: Variant, b: Variant) -> Variant:
			return _div(a, b),
	)


func _mod_cmd() -> DCDefinition:
	return DCDefinition.new(
		"math.mod",
		func(ctx: DCContext) -> DCResult:
			var pair := await _resolve_pair(ctx)
			if not pair.success:
				return pair.failure

			if pair.b == 0:
				return DCResult.fail("Division by zero.")

			if pair.a is int and pair.b is int:
				return DCResult.ok(posmod(pair.a, pair.b))
			return _checked(fposmod(float(pair.a), float(pair.b))),
		"Returns the positive modulo of two numbers. The divisor cannot be zero.",
		["a", "b"],
	)


func _abs_cmd() -> DCDefinition:
	return _unary_command(
		"math.abs",
		"Returns the absolute value.",
		func(value: Variant) -> Variant:
			if value is int:
				return _overflow() if value == _INT_MIN else absi(value)
			return absf(value),
	)


func _min_cmd() -> DCDefinition:
	return _aggregate_command(
		"math.min",
		"Returns the smallest of one or more numbers.",
		func(a: Variant, b: Variant) -> Variant:
			return b if _less(b, a) else a,
	)


func _max_cmd() -> DCDefinition:
	return _aggregate_command(
		"math.max",
		"Returns the largest of one or more numbers.",
		func(a: Variant, b: Variant) -> Variant:
			return b if _less(a, b) else a,
	)


func _clamp_cmd() -> DCDefinition:
	return DCDefinition.new(
		"math.clamp",
		func(ctx: DCContext) -> DCResult:
			var values := await _resolve_values(ctx, 3, 3)
			if not values.success:
				return values.failure

			var value: Variant = values.numbers[0]
			var low: Variant = values.numbers[1]
			var high: Variant = values.numbers[2]
			if _less(high, low):
				return DCResult.fail("Minimum cannot exceed maximum.")

			if _less(value, low):
				value = low
			if _less(high, value):
				value = high
			return _checked(value),
		"Clamps a value between a minimum and maximum.",
		["value", "min", "max"],
	)


func _round_cmd() -> DCDefinition:
	return _unary_command(
		"math.round",
		"Rounds to the nearest integer.",
		func(value: Variant) -> Variant:
			return value if value is int else _whole(roundf(value)),
	)


func _floor_cmd() -> DCDefinition:
	return _unary_command(
		"math.floor",
		"Rounds down to the nearest integer.",
		func(value: Variant) -> Variant:
			return value if value is int else _whole(floorf(value)),
	)


func _ceil_cmd() -> DCDefinition:
	return _unary_command(
		"math.ceil",
		"Rounds up to the nearest integer.",
		func(value: Variant) -> Variant:
			return value if value is int else _whole(ceilf(value)),
	)


func _sqrt_cmd() -> DCDefinition:
	return DCDefinition.new(
		"math.sqrt",
		func(ctx: DCContext) -> DCResult:
			var values := await _resolve_values(ctx, 1, 1)
			if not values.success:
				return values.failure

			if _less(values.numbers[0], 0):
				return DCResult.fail("Value cannot be negative.")

			return _checked(sqrt(float(values.numbers[0]))),
		"Returns the square root as a decimal. Negative values fail.",
		["value"],
	)


func _pow_cmd() -> DCDefinition:
	return DCDefinition.new(
		"math.pow",
		func(ctx: DCContext) -> DCResult:
			var pair := await _resolve_pair(ctx)
			if not pair.success:
				return pair.failure

			if pair.a is int and pair.b is int and pair.b >= 0:
				return _result(_int_pow(pair.a, pair.b))
			return _checked(pow(float(pair.a), float(pair.b))),
		"Raises the first number to the power of the second.\n"
		+ "A whole base with a non-negative whole exponent gives an exact integer; "
		+ "anything else gives a decimal.",
		["base", "exponent"],
	)


#region Number helpers
## Returned by an operation that overflowed; _result() hands it back as the failure.
func _overflow() -> DCResult:
	return DCResult.fail(_OVERFLOW)


func _add(a: Variant, b: Variant) -> Variant:
	if a is int and b is int:
		var r: int = a + b
		if (a >= 0) == (b >= 0) and (r >= 0) != (a >= 0):
			return _overflow()
		return r
	return float(a) + float(b)


func _sub(a: Variant, b: Variant) -> Variant:
	if a is int and b is int:
		var r: int = a - b
		if (a >= 0) != (b >= 0) and (r >= 0) != (a >= 0):
			return _overflow()
		return r
	return float(a) - float(b)


@warning_ignore("integer_division")
func _mul(a: Variant, b: Variant) -> Variant:
	if a is int and b is int:
		if a == 0 or b == 0:
			return 0
		if (a == -1 and b == _INT_MIN) or (b == -1 and a == _INT_MIN):
			return _overflow()
		var r: int = a * b
		if r / b != a:
			return _overflow()
		return r
	return float(a) * float(b)


@warning_ignore("integer_division")
func _div(a: Variant, b: Variant) -> Variant:
	if b == 0:
		return DCResult.fail("Division by zero.")
	if a is int and b is int:
		if a == _INT_MIN and b == -1:
			return _overflow()
		if a % b == 0:
			return a / b
	return float(a) / float(b)


func _int_pow(base: int, exponent: int) -> Variant:
	var result: Variant = 1
	var factor: Variant = base
	var left := exponent
	while left > 0:
		if left & 1:
			result = _mul(result, factor)
			if result is DCResult:
				return result
		left >>= 1
		if left > 0:
			factor = _mul(factor, factor)
			if factor is DCResult:
				return factor
	return result


## True when a < b. Two integers compare exactly; anything else compares as floats.
func _less(a: Variant, b: Variant) -> bool:
	if a is int and b is int:
		return a < b
	return float(a) < float(b)


## A whole float as an int when it fits, otherwise unchanged.
func _whole(value: float) -> Variant:
	if is_finite(value) and absf(value) < _WHOLE_LIMIT:
		return int(value)
	return value


## Turns an overflow marker into a failure and checks floats are finite.
func _result(value: Variant) -> DCResult:
	if value is DCResult:
		return value
	return _checked(value)


## Succeeds with `value`, or fails when it is infinity or NaN (overflow, pow(-8, 0.5), inf input).
static func _checked(value: Variant) -> DCResult:
	if not _is_finite_number(value):
		return DCResult.fail("Result is not a finite number.")
	return DCResult.ok(value)


static func _is_finite_number(value: Variant) -> bool:
	return not (value is float and not is_finite(value))
#endregion


func _unary_command(cmd: String, description: String, operation: Callable) -> DCDefinition:
	return DCDefinition.new(
		cmd,
		func(ctx: DCContext) -> DCResult:
			var values := await _resolve_values(ctx, 1, 1)
			if not values.success:
				return values.failure

			return _result(operation.call(values.numbers[0])),
		description,
		["value"],
	)


## operation may return a DCResult to abort the fold.
func _fold_command(cmd: String, description: String, operation: Callable) -> DCDefinition:
	return DCDefinition.new(
		cmd,
		func(ctx: DCContext) -> DCResult:
			var values := await _resolve_values(ctx, 2, -1)
			if not values.success:
				return values.failure

			var result: Variant = values.numbers[0]
			for i in range(1, values.numbers.size()):
				result = operation.call(result, values.numbers[i])
				if result is DCResult:
					return result
				if not _is_finite_number(result):
					return DCResult.fail("Result is not a finite number.")

			return DCResult.ok(result),
		description,
		[DCDefinition.Param.new("numbers").describe("Two or more numbers.").rest()],
	)


func _aggregate_command(cmd: String, description: String, operation: Callable) -> DCDefinition:
	return DCDefinition.new(
		cmd,
		func(ctx: DCContext) -> DCResult:
			var values := await _resolve_values(ctx, 1, -1)
			if not values.success:
				return values.failure

			var result: Variant = values.numbers[0]
			for i in range(1, values.numbers.size()):
				result = operation.call(result, values.numbers[i])

			return _checked(result),
		description,
		[DCDefinition.Param.new("numbers").describe("One or more numbers.").rest()],
	)


func _resolve_pair(ctx: DCContext) -> _ResolvedNumbers:
	var out := await _resolve_values(ctx, 2, 2)
	if out.success:
		out.a = out.numbers[0]
		out.b = out.numbers[1]
	return out


func _resolve_values(ctx: DCContext, min_count: int, max_count: int) -> _ResolvedNumbers:
	var out := _ResolvedNumbers.new()
	var count := ctx.arg_count()

	if count < min_count or (max_count >= 0 and count > max_count):
		var expected := str(min_count) if min_count == max_count else "at least %d" % min_count
		out.failure = DCResult.fail("Requires %s argument(s), got %d." % [expected, count])
		return out

	for i in count:
		var result := await ctx.arg(i)
		if not result.success:
			out.failure = result
			return out

		var operand: Variant = result.value
		if operand is float or operand is int:
			out.numbers.append(operand)
		elif operand is String and _DCKitNS.Literal.read_number(operand) != null:
			out.numbers.append(_DCKitNS.Literal.read_number(operand))
		else:
			out.failure = DCResult.fail("'%s' is not a number." % result.value_text())
			return out

	out.success = true
	return out


class _ResolvedNumbers:
	var success := false
	var failure: DCResult
	## Each entry is an int or a float; ints keep exact 64-bit math.
	var numbers: Array = []
	var a: Variant = 0
	var b: Variant = 0
