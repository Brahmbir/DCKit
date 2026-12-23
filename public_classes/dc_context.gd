## The handle a command handler receives for one invocation: arguments, nested runs, variables and abort.
##
## Every command gets its own context. A command started from another one (see [method run_nested]) gets a child
## context that shares the root's abort state, so stopping the root stops everything under it.
##
## [b]Reading arguments[/b]: [method arg_count] (sync), [method arg] and [method all_args] (resolve, need [code]await[/code]),
## [method arg_ast_node] (the unresolved node).
##
## [b]Long-running handlers[/b]: call [method checkpoint] inside loops and use [method wait_for] instead of a bare
## [code]await[/code]. Both return [code]true[/code] to carry on and [code]false[/code] once the command was aborted:
## [codeblock]
## for i in count:
##     if not await ctx.checkpoint():
##         return DCResult.fail("aborted")
## if not await ctx.wait_for(timer.timeout):
##     return DCResult.fail("aborted")
## [/codeblock]
class_name DCContext
extends RefCounted

const Literal := preload("./helper_class/literal.gd")

# Signals
## Emitted exactly once, when abort() is first called on the root context.
signal aborted

## The command's call path for log output, e.g. "player.warp > math.add". Set by the executor.
var breadcrumb: String = ""

# Internal state
# Raw unresolved argument nodes from the parser.
# Array[CommandNode | TypeNode | StringNode | VariableNode]
# Set by the executor at construction; never modified after.
var _raw_args: Array = []

# Cache: index → DCResult. Populated on first access per index.
# Stored as Dictionary so unresolved indices are absent (not null).
var _cache: Dictionary = { }
var _pending: Dictionary = { }
# The resolver callable injected by the executor.
# Signature: func(raw_arg, root_ctx: DevConsoleCommandContext) -> DCResult
# This decouples the context from the executor class entirely.
var _resolver: Callable

# The raw-string runner callable injected by the executor (bound right after
# construction via bind_raw_runner). Lets this command run other command
# strings nested under its own abort scope. See run_nested() below.
var _raw_runner: Callable

var _aborted: bool = false
var _root_ctx: DCContext = null
var _var_resolver: Callable

# Time of the last frame yielded by checkpoint(), in ms.
var _last_yield := 0


# Construction — executor only
## Constructs a context for one command invocation.
## [param p_raw_args]  — unresolved parser nodes, one per argument.
## [param p_log]       — scoped logger for this command invocation.
## [param p_resolver]  — async callable the context uses to resolve one node.
## [param p_root]      — parent context when this is a nested command; null for root.
func _init(
	p_raw_args: Array,
	p_resolver: Callable,
	p_root: DCContext = null,
	_breadcrumb: String = "",
) -> void:
	_raw_args = p_raw_args
	_resolver = p_resolver
	_root_ctx = p_root
	breadcrumb = _breadcrumb


# Arg API
## The number of arguments this command was called with. Sync, no await needed.
func arg_count() -> int:
	return _raw_args.size()


## Resolves the argument at index [param n] and returns a [DCResult].
## The result is cached (unless [param should_cache] is false), so the underlying node runs once.
##
## Never null. On success [code]value[/code] holds the argument; on failure [code]message[/code] holds the
## error and [code]value[/code] is null. An out-of-range [param n] is a failed result, not a script error.
func arg(n: int, should_cache: bool = true) -> DCResult:
	if n < 0 or n >= _raw_args.size():
		return DCResult.fail(
			"Argument %d does not exist — command received %d argument(s)." % [n, _raw_args.size()]
		)

	if is_aborted():
		return DCResult.fail("Aborted.")

	if should_cache and _cache.has(n):
		return _cache[n]

	if should_cache and _pending.has(n):
		return await _pending[n].done

	var p := _Pending.new()
	if should_cache:
		_pending[n] = p

	var result: DCResult = await _resolver.call(_raw_args[n], _root_ctx if _root_ctx else self)

	# Cancellation may have happened while resolving.
	if is_aborted():
		result = DCResult.fail("Aborted.")

	if should_cache:
		_cache[n] = result
		_pending.erase(n)
		p.done.emit(result)

	return result


## Resolves every argument and returns one [DCResult] per argument, in order ([code]Array[DCResult][/code],
## same length as [method arg_count], empty when there are none). Each entry succeeds or fails on its own;
## the handler decides what to do with failures.
func all_args() -> Array:
	var out: Array = []
	for i in _raw_args.size():
		var result: DCResult = await arg(i)
		out.append(result)
	return out


## The unresolved argument at index [param n], exactly as the parser produced it, or null when out of range.
## For commands that must keep an argument unevaluated (var.setd). Treat it as opaque: pass it to
## [method resolve_var] as the fallback, or store it, but don't inspect it.
func arg_ast_node(n: int) -> Variant:
	if n < 0 or n >= _raw_args.size():
		return null
	return _raw_args[n]


## Runs a full command line (analyze, then execute) nested under this command, sharing its call stack and
## abort scope. Returns one [DCResult] per command in the line (never empty); a failed or unavailable run
## is a failed result.
func run_nested(raw: String) -> Array:
	if not _raw_runner.is_valid():
		return [DCResult.fail("run_nested is not available in this context.")]
	var result = await _raw_runner.call(raw)
	if result is DCResult:
		return [result]
	return result


## Resolves a variable exactly like $name does: live values run, a failing
## deferred expression is reported. With [param fallback] (an unresolved node,
## e.g. ctx.arg_ast_node(1)) a missing variable resolves the fallback instead of failing,
## the same as ${key:fallback}.
func resolve_var(key: String, fallback: Variant = null) -> DCResult:
	if not _var_resolver.is_valid():
		return DCResult.fail("resolve_var is not available in this context.")
	return await _var_resolver.call(key, fallback)


# Abort
## Whether this command has been aborted. A child context is aborted whenever its root is.
func is_aborted() -> bool:
	if _root_ctx != null:
		return _root_ctx.is_aborted()
	return _aborted


## Stops this command and everything running under it. Called by the console when the user presses Stop.
## Safe to call repeatedly; [signal aborted] is emitted once.
func abort() -> void:
	if _root_ctx != null:
		_root_ctx.abort()
		return
	if _aborted:
		return
	_aborted = true
	aborted.emit()


## Cooperative checkpoint for long loops. Yields a frame at most every ~8 ms so the UI stays responsive.
## Returns [code]true[/code] to carry on, [code]false[/code] if the command was aborted (stop and return).
## Use with [code]await[/code]: [code]if not await ctx.checkpoint(): return[/code].
func checkpoint() -> bool:
	if is_aborted():
		return false
	var now := Time.get_ticks_msec()
	if now - _last_yield < 8:
		return true
	await Engine.get_main_loop().process_frame
	_last_yield = Time.get_ticks_msec()
	return not is_aborted()


## Waits for [param exec_signal], or until the command is aborted, whichever comes first.
## Returns [code]true[/code] if the signal fired (carry on), [code]false[/code] if the abort came first
## (stop and return). Returns [code]false[/code] at once if already aborted.
func wait_for(exec_signal: Signal) -> bool:
	var abort_source := _root_ctx if _root_ctx != null else self

	if abort_source.is_aborted():
		return false

	var race := _SignalRace.new()
	var winner: int = await race.wait(exec_signal, abort_source.aborted)

	return winner == 0


# Raw-string execution
# Called by the executor right after construction — not for handler use.
func _bind_raw_runner(fn: Callable) -> void:
	_raw_runner = fn


# next to _bind_raw_runner — executor only
func _bind_var_resolver(fn: Callable) -> void:
	_var_resolver = fn


class _Pending:
	signal done(result)


class _SignalRace extends RefCounted:
	signal completed(winner: int)

	var _resolved := false


	## Waits for whichever signal fires first.
	## Returns 0 if first_signal wins, 1 if second_signal wins.
	func wait(first_signal: Signal, second_signal: Signal) -> int:
		var on_first := _listener(0, first_signal)
		var on_second := _listener(1, second_signal)

		first_signal.connect(on_first, CONNECT_ONE_SHOT)
		second_signal.connect(on_second, CONNECT_ONE_SHOT)

		var winner: int = await completed

		if first_signal.is_connected(on_first):
			first_signal.disconnect(on_first)

		if second_signal.is_connected(on_second):
			second_signal.disconnect(on_second)

		return winner


	# A listener that ignores whatever arguments its signal carries (unbind needs at least one).
	func _listener(winner: int, sig: Signal) -> Callable:
		var listener := func() -> void:
			_resolve(winner)
		var arity := _arity(sig)
		return listener.unbind(arity) if arity > 0 else listener


	func _resolve(winner: int) -> void:
		if _resolved:
			return

		_resolved = true
		completed.emit(winner)


	static func _arity(sig: Signal) -> int:
		var obj := sig.get_object()
		if obj == null:
			return 0
		for s in obj.get_signal_list():
			if s.name == sig.get_name():
				return s.args.size()
		return 0
