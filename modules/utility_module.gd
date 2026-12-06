class_name UtilityModule
extends DCModule


static func _parse_duration(text: String) -> float:
	text = text.strip_edges().to_lower()

	if text.ends_with("ms"):
		var value := text.left(-2).strip_edges()
		return float(value) / 1000.0 if value.is_valid_float() else -1.0

	if text.ends_with("s"):
		var value := text.left(-1).strip_edges()
		return float(value) if value.is_valid_float() else -1.0

	if text.ends_with("m"):
		var value := text.left(-1).strip_edges()
		return float(value) * 60.0 if value.is_valid_float() else -1.0

	if text.ends_with("h"):
		var value := text.left(-1).strip_edges()
		return float(value) * 3600.0 if value.is_valid_float() else -1.0

	# No suffix: default to seconds.
	if text.is_valid_float():
		return float(text)

	return -1.0


func get_module_id() -> String:
	return "dckit_utility"


func get_command_definitions() -> Array[DCDefinition]:
	return [_echo_cmd(), _wait_cmd(), _abort_cmd(), _time_cmd(), _type_of_cmd()]


func _echo_cmd() -> DCDefinition:
	return DCDefinition.new(
		"echo",
		func(ctx: DCContext) -> DCResult:
			if ctx.args_length() == 0:
				return DCResult.ok("")

			var parts: PackedStringArray = []

			for i in ctx.args_length():
				var result := await ctx.arg(i)
				if not result.success:
					return result

				parts.append(result.text())

			return DCResult.ok(" ".join(parts)),
		"Prints text to the console.",
		[DCDefinition.Param.new("text").describe("Text to display.").rest()],
		true,
	)


func _wait_cmd() -> DCDefinition:
	return DCDefinition \
			.new(
		"wait",
		func(ctx: DCContext) -> DCResult:
			if ctx.args_length() != 1:
				return DCResult.fail("Requires one argument.")

			var result := await ctx.arg(0)
			if not result.success:
				return result

			var duration_text := result.text()

			var seconds := _parse_duration(duration_text)

			if seconds < 0.0:
				return DCResult.fail("Invalid duration '%s'." % duration_text)

			if ctx.is_aborted():
				return DCResult.fail("Wait aborted.")

			var timer: SceneTreeTimer = Engine.get_main_loop().create_timer(seconds)

			var was_aborted := await ctx.await_or_abort(timer.timeout)

			if was_aborted:
				return DCResult.fail("Wait aborted.")

			return DCResult.done("Waited %s." % duration_text),
		"Pauses execution for a duration.",
		[DCDefinition.Param.new("duration").describe("Examples: 500ms, 2s, 1m")],
	).as_utility()


func _abort_cmd() -> DCDefinition:
	return DCDefinition.new(
		"abort",
		func(ctx: DCContext) -> DCResult:
			if ctx.args_length() == 0:
				ctx.abort()
				return DCResult.fail("Execution aborted.")

			var result := await ctx.arg(0)
			ctx.abort()
			if not result.success:
				return DCResult.fail("Execution aborted. reason: %s" % result.full_message())

			return DCResult.fail(
				"Execution aborted.%s"
				% [" reason: %s" % result.text() if not result.text().is_empty() else ""]
			),
		"Aborts the current command or script.",
		[DCDefinition.Param.new("reason").describe("Optional reason.")],
	)


func _time_cmd() -> DCDefinition:
	return DCDefinition.new(
		"time",
		func(ctx: DCContext) -> DCResult:
			if ctx.args_length() != 1:
				return DCResult.fail("Requires one nested command.")

			var start := Time.get_ticks_usec()
			var result := await ctx.arg(0)

			var elapsed_ms := float(Time.get_ticks_usec() - start) / 1000.0

			var timing := "Executed in %.3f ms." % elapsed_ms
			if not result.success:
				return DCResult.fail(_join_lines(result.full_message(), timing))

			return DCResult.ok(elapsed_ms, _join_lines(result.log_text(), timing)),
		"Measures how long a nested command takes.",
		[DCDefinition.Param.new("command").describe("Command to execute.")],
		true,
	)


# Joins with a newline only when there is text before it (a result with no text would otherwise
# leave the output starting with a blank line).
func _join_lines(text: String, line: String) -> String:
	return line if text.is_empty() else "%s\n%s" % [text, line]


func _type_of_cmd() -> DCDefinition:
	return DCDefinition.new(
		"type_of",
		func(ctx: DCContext) -> DCResult:
			if ctx.args_length() != 1:
				return DCResult.fail("Requires one value.")

			var result := await ctx.arg(0)
			if not result.success:
				return result

			var type_name := ""

			match typeof(result.value):
				TYPE_OBJECT:
					if result.value != null:
						type_name = result.value.get_class()
					else:
						type_name = "Object"
				_:
					type_name = type_string(typeof(result.value))

			return DCResult.ok(typeof(result.value), type_name),
		"Returns the type of a value.",
		[DCDefinition.Param.new("value").describe("Value to inspect.")],
		true,
	)
