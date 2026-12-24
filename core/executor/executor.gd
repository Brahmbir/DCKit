# executor.gd
# Async pipeline: raw String → DCResult
#
# run(raw) → DCResult
#   Single command or a chain joined by ';' (always), '&&' (if the last one succeeded) and '||' (if it failed).
#   No guarantees a frame between a; b. If b relies on a's queue_free() or call_deferred(), it needs an explicit wait.
#   Always returns one DCResult.
#   This is the user-input entry point — origin is always "user".
#
# Call-stack tracing
#   Every _execute() push/pops a _CallStack shared across the whole
#   execution tree. run_nested() inherits the caller's stack, so the breadcrumb
#   string (CallStack.breadcrumb) always shows the full ancestry:
#   "player.warp>var.get>...". It is passed to the logger as `details` and
#   exposed to handlers as ctx.breadcrumb.
#
# Depth limits
#   _CallStack tracks two independent depths, each checked in _execute()
#   before a new frame is pushed:
#
#     argument depth  — commands nested as arguments, constructor parts, or
#                        variable fallbacks (anything reached via
#                        _resolve_node). Purely structural: determined by
#                        the parsed AST, identical every time a given
#                        command string runs. Capped by MAX_ARGUMENT_DEPTH.
#
#     execution depth — commands run via the chain loop in _run_execution,
#                        including everything triggered by ctx.run_nested().
#                        Depends on handler implementation, not on the
#                        command string. Capped by MAX_EXECUTION_DEPTH.
#
#   The two never share a budget — deeply nested arguments won't fail
#   because some inner handler happens to use run_nested, and vice versa.
#   Both limits guard only against runaway recursion; total work done per
#   run() is intentionally uncapped — that's the handler author's call.
#
# Log contract
#   log_command  — fires once in run(), before execution, with the raw user
#                  string. Details are always empty at this point.
#   log_system   — fires only for chain steps (one per command in a multi-
#                  command chain) and for every ctx.run_nested() call. Carries
#                  a human-readable message. Nowhere else.
#   log_result   — fires in _execute() after the handler returns (one per
#                  command frame). Also fires for early failures in run()
#                  and for analysis failures in _run_execution().
extends RefCounted

signal command_executed(raw: String, result: DCResult)
signal command_aborted
signal state_changed

const Profiler := preload("./profiler.gd")
const Detail := _DCKitNS.Executor.StateTracker.Detail
const Spec := _DCKitNS.Registries.Spec
const Keywords := _DCKitNS.Keywords

# Bare literals, in [] and {} and as command arguments, become int / float / bool (quoted text stays a String).
# Errors shown when a run is rejected by analysis; the rest are summarised.
const MAX_REPORTED_ERRORS := 5

const CHAIN_BUDGET_USEC := 8000
const MAX_PENDING_READS := 1024 # backstop for async loops
const _ORIGIN_USER := "user"
const _ORIGIN_SCRIPT := "script"

# Call-stack safety limits — tune per project. These bound recursion depth,
# not total work (see header).
var MAX_EXECUTION_DEPTH: int = _DCKitSetting.get_max_execution_depth()
var MAX_ARGUMENT_DEPTH: int = _DCKitSetting.get_max_argument_depth()

# Owned by the backend and injected; the executor only writes to it.
var logger: _DCKitNS.Core.Tracer = null
var profiler: Profiler = null

var detail: Detail:
	get:
		return _tracker.detail
	set(value):
		_tracker.detail = value

var _tracker := _DCKitNS.Executor.StateTracker.new()

var _cmd_reg: _DCKitNS.Registries.CommandRegistry
var _vars: _DCKitNS.Core.VariableStore
var _type_reg: _DCKitNS.Registries.TypeRegistry
var _analyzer: _DCKitNS.Analyzer.Analyzer

var _active_ctx: DCContext = null

# Abort roots of script-initiated reads that are still in flight.
var _script_roots: Array[DCContext] = []

var _root_exec: _DCKitNS.Executor.Execution = null # the user's run only; nested run_nested never replaces it
var _sync_depth := 0
var _pending_reads := 0


func _init(
	cmd_reg: _DCKitNS.Registries.CommandRegistry,
	type_reg: _DCKitNS.Registries.TypeRegistry,
	vars_store: _DCKitNS.Core.VariableStore,
	analyzer: _DCKitNS.Analyzer.Analyzer,
	tracer: _DCKitNS.Core.Tracer,
) -> void:
	_cmd_reg = cmd_reg
	_vars = vars_store
	_type_reg = type_reg
	_analyzer = analyzer
	logger = tracer

	profiler = Profiler.new()

	_tracker.changed.connect(state_changed.emit)


# INFO PUBLIC Methods
func is_running() -> bool:
	return _tracker.is_running()


func get_state() -> _DCKitNS.Executor.ExecutorState:
	return _tracker.snapshot()


func reset() -> void:
	abort()
	_active_ctx = null
	_tracker.end()


func run(raw: String) -> DCResult:
	# Always log what the user typed first — even if we reject it below.
	_log_command(raw)

	if _tracker.is_running():
		var f := DCResult.fail("A command is already running.")
		_log_result(f)
		return f

	var exec := _DCKitNS.Executor.Execution.new(
		raw,
		_ORIGIN_USER,
		null,
		_DCKitNS.Executor.CallStack.new(),
	)

	_tracker.begin(exec, raw)

	var result: DCResult = await _run_execution(exec)
	if _tracker.current() == exec: # a reset() run must not end the new one
		_tracker.end()
	command_executed.emit(raw, result)
	return result


func abort() -> void:
	if _tracker.current() != null:
		_tracker.current().call_stack.aborted = true

	for root in _script_roots.duplicate():
		root.abort()
	if _active_ctx != null:
		_active_ctx.abort()
	# Between two chain steps _active_ctx is null: the flag above stops the chain before the next
	# step, so listeners must still hear about it.
	if _active_ctx != null or _tracker.is_running():
		command_aborted.emit()


## Async read for code outside a running command (autoloads, game scripts).
## Same resolver as $name, so live values behave identically.
func resolve_var(key: String) -> DCResult:
	if _sync_depth >= MAX_ARGUMENT_DEPTH or _pending_reads >= MAX_PENDING_READS:
		return DCResult.fail("Variable '$%s': recursion too deep." % key)
	var box := _Read.new()
	_pending_reads += 1
	_sync_depth += 1
	_read(key, box) # no await: returns at the first suspension
	_sync_depth -= 1
	if box.result == null:
		await box.done
	_pending_reads -= 1
	return box.result


func _read(key: String, box: _Read) -> void:
	var root := DCContext.new([], Callable()) # non-null: not a "root run"
	var exec := _DCKitNS.Executor.Execution.new(
		"",
		_ORIGIN_SCRIPT,
		root,
		_DCKitNS.Executor.CallStack.new(),
	)
	_script_roots.append(root)
	var node := _DCKitNS.Analyzer.Parser.VariableNode.new(key)
	var result: DCResult = await _resolve_variable(node, exec, root)
	_script_roots.erase(root)

	box.result = result
	box.done.emit()


func _publish() -> void:
	_tracker.publish()


# PIPELINE
# Shared by run() and ctx.run_nested(). Does NOT touch _running.
func _run_execution(exec: _DCKitNS.Executor.Execution) -> DCResult:
	var analysis: DCAnalysisResult = _analyzer.analyze(exec.raw)
	if not analysis.ok():
		var f := DCResult.fail(_format_errors(analysis.diagnostics))
		_log_result(f, exec.call_stack.breadcrumb())
		return f

	exec.commands = analysis.ast
	if exec.commands.is_empty():
		return DCResult.say("")

	# Announce each step only when there are multiple commands in the chain.
	# Single-command runs (including run_nested) are announced by their caller.
	var is_chain := exec.commands.size() > 1
	var total := exec.commands.size()
	exec.chain_total = total

	# ';' always continues, '&&' needs the last command that ran to have succeeded, '||' to have
	# failed. A skipped command does not change that status (same as sh / bash).
	var last_ok := true
	var slice_start := Time.get_ticks_usec()
	for i in total:
		if exec.call_stack.aborted or (exec.abort_root != null and exec.abort_root.is_aborted()):
			return DCResult.fail("Aborted.")
		var cmd: _DCKitNS.Analyzer.Parser.CommandNode = exec.commands[i]
		var skip: bool = (
			(cmd.link == _DCKitNS.Analyzer.Parser.Link.AND and not last_ok)
			or (cmd.link == _DCKitNS.Analyzer.Parser.Link.OR and last_ok)
		)

		if is_chain:
			var segment := _slice(exec.raw, cmd) if not exec.raw.is_empty() else cmd.name
			_log_system(
				"Chain [%d/%d]: %s%s"
				% [i + 1, total, DCResult.escape(segment), " (skipped)" if skip else ""],
				exec.call_stack.breadcrumb(),
			)

		exec.chain_index = i + 1
		_publish()
		if skip:
			continue

		var r: DCResult = await _execute(cmd, exec, _DCKitNS.Executor.CallStack.FrameKind.EXECUTION)
		exec.record(r)
		last_ok = r.success
		# very important: yield to the engine so the UI can update between chain steps
		if i < total - 1 and Time.get_ticks_usec() - slice_start >= CHAIN_BUDGET_USEC:
			await Engine.get_main_loop().process_frame
			slice_start = Time.get_ticks_usec()

	return exec.to_result()


# Pushes to the shared call stack, dispatches the handler, pops on return.
# All log calls happen while the command is on the stack so ancestry is intact.
#
# kind — _CallStack.FrameKind.EXECUTION for chain items (root run() and
#        anything ctx.run_nested() triggers), or .ARGUMENT for commands
#        resolved as arguments / constructor parts / variable fallbacks.
func _execute(
	node: _DCKitNS.Analyzer.Parser.CommandNode,
	exec: _DCKitNS.Executor.Execution,
	kind: int,
) -> DCResult:
	var definition: DCDefinition = _cmd_reg.get_definition(node.name)
	if definition == null:
		return DCResult.fail("Unknown command '%s'." % node.name)

	var handler: Callable = definition.handler if definition else Callable()

	if not handler.is_valid():
		return DCResult.fail("Unknown command '%s'." % node.name)
	# The handler field is public, so it may have been reassigned after register_method() checked it.
	var handler_problem := _DCKitNS.Registries.CommandRegistry._handler_refusal(handler)
	if not handler_problem.is_empty():
		return DCResult.fail("Command '%s': %s." % [definition.name, handler_problem])

	if kind == _DCKitNS.Executor.CallStack.FrameKind.ARGUMENT:
		if exec.call_stack.argument_depth() >= MAX_ARGUMENT_DEPTH:
			return DCResult.fail(
				"Maximum nested-argument depth (%d) exceeded at '%s'." \
						% [MAX_ARGUMENT_DEPTH, node.name]
			)
	else:
		if exec.call_stack.execution_depth() >= MAX_EXECUTION_DEPTH:
			return DCResult.fail(
				"Maximum execution depth (%d) exceeded at '%s'." \
						% [MAX_EXECUTION_DEPTH, node.name]
			)

	var is_root := exec.abort_root == null
	exec.call_stack.push(node.name, kind)
	_publish()

	var contract = _cmd_reg.contract_of(node.name)
	var resolver := func(raw_arg, ctx: DCContext) -> DCResult:
		var resolved: DCResult = await _resolve_node(raw_arg, exec, ctx)
		return _enforce(resolved, contract, node.args.find(raw_arg))

	var cmd_ctx := DCContext.new(
		node.args,
		resolver,
		null if is_root else exec.abort_root,
		exec.call_stack.breadcrumb(),
	)

	# run_nested inherits the live call stack so nesting stays visible in log ancestry.
	# log_system fires here — this is the only place run_nested is announced.
	var effective_root: DCContext = cmd_ctx if is_root else exec.abort_root
	cmd_ctx._bind_raw_runner(
		func(s: String) -> DCResult:
			_log_system("run_nested: %s" % DCResult.escape(s), cmd_ctx.breadcrumb)
			var nested := _DCKitNS.Executor.Execution.new(
				s,
				exec.origin,
				effective_root,
				exec.call_stack,
			)
			return await _run_execution(nested),
	)
	cmd_ctx._bind_var_resolver(
		func(key: String, fallback) -> DCResult:
			var var_node := _DCKitNS.Analyzer.Parser.VariableNode.new(key, fallback != null)
			var_node.fallback = fallback
			if fallback != null:
				var_node.modifier = ":" # var.get <key> <default> is forgiving, like ${key:default}
			return await _resolve_node(var_node, exec, effective_root),
	)

	if is_root:
		_active_ctx = cmd_ctx

	var profiled := profiler != null and profiler.enabled
	if profiled:
		profiler.begin(node.name)

	if definition.deprecated:
		var msg: String
		if definition.name == node.name:
			msg = "[warn]'%s' is deprecated.[warn/]" % definition.name
		else:
			msg = "[warn]Command '%s' (invoked as '%s') is deprecated.[warn/]" % [
				definition.name,
				node.name,
			]
		if not definition.deprecated_message.is_empty():
			msg += " " + definition.deprecated_message
		_log_system(msg, cmd_ctx.breadcrumb)

	# A handler takes the context or nothing (register_method() refuses anything else).
	var arity_error: String = "" if contract == null else contract.arity_error(node.args.size())
	var raw_result = (
		DCResult.fail(arity_error)
		if not arity_error.is_empty()
		else (
			await handler.call()
			if handler.get_argument_count() == 0
			else await handler.call(cmd_ctx)
		)
	)

	if profiled:
		profiler.end()

	if is_root and _active_ctx == cmd_ctx: # was: if is_root:
		_active_ctx = null

	var result := _normalise(raw_result)
	result._stamp(definition.name)

	# Don't spam the console with successful utility commands.
	match definition.log_mode:
		DCDefinition.LogMode.NORMAL:
			_log_result(result, cmd_ctx.breadcrumb)
		DCDefinition.LogMode.HIDDEN_ALL:
			pass
		DCDefinition.LogMode.HIDDEN_SUCCESS:
			if not result.success:
				_log_result(result, cmd_ctx.breadcrumb)

	exec.call_stack.pop()
	_publish()
	return result


# NODE RESOLUTION
# root_ctx passed from DCContext.arg() — the command's own context,
# used as abort parent for anything resolved under it.
func _resolve_node(node, exec: _DCKitNS.Executor.Execution, root_ctx: DCContext) -> DCResult:
	if node is _DCKitNS.Analyzer.Parser.NullNode:
		var n := DCResult.ok(null)
		n._text = "null"
		return n
	if node is _DCKitNS.Analyzer.Parser.FloatConstNode:
		var f := DCResult.ok(node.value)
		f._text = str(node.value)
		return f
	if node is _DCKitNS.Analyzer.Parser.StringNode:
		return _literal_result(node)
	if node is _DCKitNS.Analyzer.Parser.VariableNode:
		return await _resolve_variable(node, exec, root_ctx)
	if node is _DCKitNS.Analyzer.Parser.TemplateNode:
		return await _resolve_template(node, exec, root_ctx)
	if node is _DCKitNS.Analyzer.Parser.ArrayNode:
		return await _resolve_array(node, exec, root_ctx)
	if node is _DCKitNS.Analyzer.Parser.DictNode:
		return await _resolve_dict(node, exec, root_ctx)
	if node is _DCKitNS.Analyzer.Parser.TypeNode:
		return await _resolve_type(node, exec, root_ctx)
	if node is _DCKitNS.Analyzer.Parser.CommandNode:
		# Nested arg command: runs under the same exec (same stack, same origin).
		# abort_root is temporarily set to the calling command's context.
		var scoped := _DCKitNS.Executor.Execution.new("", exec.origin, root_ctx, exec.call_stack)
		scoped.commands = [node]
		var inner: DCResult = await _execute(
			node,
			scoped,
			_DCKitNS.Executor.CallStack.FrameKind.ARGUMENT,
		)
		if not inner.success:
			return inner
		if not inner.has_value():
			return DCResult.say("") # keep "no value" when the result is rebuilt
		return DCResult.ok(inner.value)

	if node is _DCKitNS.Analyzer.Parser.GroupNode:
		return await _resolve_group(node, exec, root_ctx)

	if node is _DCKitNS.Analyzer.Parser.ErrorNode:
		return DCResult.fail("Cannot evaluate an invalid expression.")
	return DCResult._from_literal("")


# ( a ; b && c ) as an argument: same link rules as the top-level chain ("A skipped command does not
# change the status"). The value is the last command that ran; if that one failed, so does the group.
func _resolve_group(node, exec: _DCKitNS.Executor.Execution, root_ctx: DCContext) -> DCResult:
	var Link := _DCKitNS.Analyzer.Parser.Link
	var last := DCResult.say("")
	var last_ok := true
	for cmd in node.commands:
		if exec.call_stack.aborted or (exec.abort_root != null and exec.abort_root.is_aborted()):
			return DCResult.fail("Aborted.")
		if (cmd.link == Link.AND and not last_ok) or (cmd.link == Link.OR and last_ok):
			continue
		var scoped := _DCKitNS.Executor.Execution.new("", exec.origin, root_ctx, exec.call_stack)
		scoped.commands = [cmd]
		last = await _execute(cmd, scoped, _DCKitNS.Executor.CallStack.FrameKind.ARGUMENT)
		last_ok = last.success
	if not last.success:
		return last
	if not last.has_value():
		return DCResult.say("")
	return DCResult.ok(last.value)


# $name  ${name}   → missing = FAIL
# ${name?}         → missing = ""
# ${name?node}     → missing = resolve the fallback node (null and "" are kept)
# ${name:}         → missing, null or "" = ""
# ${name:node}     → missing, null or "" = resolve the fallback node
func _resolve_variable(
	node: _DCKitNS.Analyzer.Parser.VariableNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	if not _vars.has(node.name):
		if node.is_silent:
			return await _fallback_or_empty(node, exec, root_ctx)
		return DCResult.fail("Variable '$%s' is not defined." % node.name)

	var value = _vars.get_stored(node.name)
	if value is Callable and not value.is_valid():
		return DCResult.fail(
			"Variable '$%s' is bound to a function that no longer exists." % node.name
		)
	var r: DCResult = await _resolve_stored(node.name, value, exec, root_ctx)
	if node.modifier == ":" and r.success and _is_empty(r.value):
		return await _fallback_or_empty(node, exec, root_ctx) # ':' also covers null and ""
	return r


func _fallback_or_empty(
	node: _DCKitNS.Analyzer.Parser.VariableNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	if node.fallback != null:
		return await _resolve_node(node.fallback, exec, root_ctx)
	return DCResult._from_literal("")


func _is_empty(v: Variant) -> bool:
	return v == null or (v is String and v.is_empty())


# The store hands back what it holds, unresolved:
#   plain value → wrapped as before
#   Callable    → called now; sync or coroutine, await handles both
#   Deferred    → its stored node is resolved in THIS reader's context
func _resolve_stored(
	name: String,
	value,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	if value is Callable:
		return _wrap_value(await value.call())
	if value is _DCKitNS.Core.VariableStore.Deferred:
		var chain := exec.call_stack.resolving
		if chain.has(name):
			return DCResult.fail("Circular variable '$%s'." % name)
		chain.append(name)
		var result: DCResult = await _resolve_node(value.node, exec, root_ctx)
		chain.erase(name)
		if not result.success:
			return DCResult.fail("Deferred '$%s': %s" % [name, result.full_message()])
		return result
	return _wrap_value(value)


# String stays a literal (as before); anything else keeps its real type.
func _wrap_value(value) -> DCResult:
	if value is String:
		return DCResult._from_literal(value)
	return DCResult.ok(value)


# Parts resolved eagerly depth-first; first failure short-circuits.
func _resolve_type(
	node: _DCKitNS.Analyzer.Parser.TypeNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	var parts: Array = []
	for part in node.parts:
		var r: DCResult = await _resolve_node(part, exec, root_ctx)
		if not r.success:
			return DCResult.fail("Constructor '%s': %s" % [node.type_name, r.full_message()])
		parts.append(r)
	var type_result = _type_reg.resolve(node.type_name, parts)
	if type_result is DCResult:
		if not type_result.success:
			return type_result
		return DCResult.ok(type_result.value)
	return DCResult.ok(type_result)


# "text ${var}" — segments are rendered with DCResult.value_text(), the form the console prints.
func _resolve_template(
	node: _DCKitNS.Analyzer.Parser.TemplateNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	var out := ""
	for seg in node.segments:
		if seg is _DCKitNS.Analyzer.Parser.StringNode:
			out += seg.value
			continue
		var r: DCResult = await _resolve_variable(seg, exec, root_ctx)
		if not r.success:
			return DCResult.fail("In string: %s" % r.full_message())
		if not r.has_value():
			return DCResult.fail("In string: %s" % _no_value_text(seg))
		out += r.value_text()
	return DCResult._from_literal(out)


# [a, b, c] → Array. Items resolve depth-first; the first failure short-circuits.
func _resolve_array(
	node: _DCKitNS.Analyzer.Parser.ArrayNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	var out: Array = []
	for i in node.items.size():
		var item = node.items[i]
		if item is _DCKitNS.Analyzer.Parser.StringNode:
			out.append(_collection_literal(item))
			continue
		var r: DCResult = await _resolve_node(item, exec, root_ctx)
		if not r.success:
			return DCResult.fail("Array item %d: %s" % [i, r.full_message()])
		if not r.has_value():
			return DCResult.fail("Array item %d: %s" % [i, _no_value_text(item)])
		out.append(r.value)
	return DCResult.ok(out)


# {key: value} → Dictionary. Keys are typed like values; quoted keys stay Strings. A repeated key keeps the last value.
func _resolve_dict(
	node: _DCKitNS.Analyzer.Parser.DictNode,
	exec: _DCKitNS.Executor.Execution,
	root_ctx: DCContext,
) -> DCResult:
	var out := { }
	for e in node.entries:
		var key: Variant
		if e.key is _DCKitNS.Analyzer.Parser.StringNode:
			key = _collection_literal(e.key)
		else:
			var k: DCResult = await _resolve_node(e.key, exec, root_ctx)
			if not k.success or not k.has_value():
				return DCResult.fail(
					"Dictionary key: %s"
					% (k.full_message() if not k.success else _no_value_text(e.key))
				)
			key = k.value

		if e.value is _DCKitNS.Analyzer.Parser.StringNode:
			out[key] = _collection_literal(e.value)
			continue
		var r: DCResult = await _resolve_node(e.value, exec, root_ctx)
		if not r.success:
			return DCResult.fail("Dictionary key '%s': %s" % [key, r.full_message()])
		if not r.has_value():
			return DCResult.fail("Dictionary key '%s': %s" % [key, _no_value_text(e.value)])
		out[key] = r.value
	return DCResult.ok(out)


# A command argument gets its natural type too: 5 → int, true → bool. Any other word stays text.
func _literal_result(node) -> DCResult:
	var r := DCResult.ok(_collection_literal(node))
	r._literal = true
	r._quoted = node.quoted
	if not node.quoted:
		r._text = node.value
	return r


# Bare literals get their natural type (see Literal.infer). Quoted text always stays a String.
func _collection_literal(node: _DCKitNS.Analyzer.Parser.StringNode) -> Variant:
	return node.literal()


# The command's contract (enum, min, max, type) on a resolved argument. null for a manual handler: it guards
# its own arguments.
func _enforce(r: DCResult, contract, index: int) -> DCResult:
	if contract == null or not r.success or index < 0:
		return r
	var rules: Dictionary = contract.rule_at(index)
	if rules.is_empty():
		return r
	var label: String = contract.name_at(index)
	if not r.has_value():
		return DCResult.fail("argument %d (%s): the command returned no value." % [index, label])
	if not r._text.is_empty() and rules.get("type", TYPE_NIL) in [TYPE_STRING, TYPE_STRING_NAME]:
		r.value = r._text
	if (
		rules.get("type", TYPE_NIL) in [TYPE_STRING, TYPE_STRING_NAME]
		and r.value != null and not (r.value is String or r.value is StringName)
	):
		r.value = r.value_text()
	var err := Spec.check(r.value, rules)
	return r if err.is_empty() else DCResult.fail("argument %d (%s): %s" % [index, label, err])


# LOGGER STUBS
# These define the interface the logger must implement.
# See the "Log contract" section in the file header for when each fires.
#
# raw:     the verbatim string the user submitted — log_command only.
# message: human-readable description of a system event — log_system only.
# details: breadcrumb string (CallStack.breadcrumb) — empty at run() entry,
#          populated once frames are pushed. The logger caps it at 100 chars.
func _log_command(raw: String, details: String = "") -> void:
	logger.log_command(raw, details)


func _log_system(message: String, details: String = "") -> void:
	logger.log_system(message, details)


func _log_result(result: DCResult, details: String = "") -> void:
	logger.log_result(result, details)


# HELPERS
func _no_value_text(node) -> String:
	if node is _DCKitNS.Analyzer.Parser.CommandNode:
		return "'%s' returned no value." % node.name
	if node is _DCKitNS.Analyzer.Parser.VariableNode:
		return "'$%s' has no value." % node.name
	return "the expression returned no value."


func _normalise(raw) -> DCResult:
	if raw is DCResult:
		return raw
	if raw == null:
		return DCResult.ok(null)
	return DCResult.ok(raw)


func _format_errors(diagnostics: Array) -> String:
	var msgs: Array = []
	var total := 0
	for d in diagnostics:
		if d.severity != DCAnalysisResult.Diagnostic.Severity.ERROR:
			continue
		total += 1
		if msgs.size() < MAX_REPORTED_ERRORS:
			msgs.append(d.message if d.hint.is_empty() else "%s %s" % [d.message, d.hint])
	if total > msgs.size():
		msgs.append("(%d more error(s) not shown.)" % (total - msgs.size()))
	return "\n".join(msgs) if not msgs.is_empty() else "Analysis failed."


func _slice(raw: String, node: _DCKitNS.Analyzer.Parser.CommandNode) -> String:
	var a := clampi(node.start_pos, 0, raw.length())
	var b := clampi(node.end_pos, a, raw.length())
	return raw.substr(a, b - a)


class _Read:
	signal done
	var result: DCResult = null
