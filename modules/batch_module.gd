## Optional module: the `bat` command (script runner).
## Reads a script file line by line and feeds each line to the Executor
## via ctx.run_nested(), so script lines share the calling command's call
##
##   bat <path>  — execute a script file
##
## Rules
##   • Nested bat is fully supported.
##   • Lines beginning with '#' are comments; empty lines are skipped.
##   • When ctx.is_aborted(), the loop stops after the current line completes.
extends DCModule

const SCRIPT_CACHE_MSEC := 2000
const MAX_SCAN_DEPTH := 8

var _root_folder := ""
var _script_cache: Array[String] = []
var _script_cache_msec := -SCRIPT_CACHE_MSEC

var _predefined_files: Dictionary[String, String] = {
	#"init": "res://batch_file/init.txt",
	#"dev": "res://batch_file/dev_tools.txt"
}


func get_module_id() -> String:
	return "dckit_batch"


## Needs no services, but still has to initialise: the batch root comes
## from a project setting, so it is resolved here, not in a field initializer.
func initialize(_services: Services) -> void:
	_root_folder = _resolve_batch_root(_DCKitSetting.get_batch_directory())


func get_command_definitions() -> Array[DCDefinition]:
	return [_bat()]


# PUBLIC
func register_file_alias(name: String, file_path: String) -> void:
	_predefined_files[name] = file_path


# Runs a script file.
# exec_ctx — the ExecutionContext for script-frame nesting / recursion depth.
# ctx      — the DCContext from the calling handler. Lines are dispatched via
#            ctx.run_nested(), so they share this command's call stack (log
#            ancestry) and abort scope (ctx.is_aborted()).
func run(path: String, ctx: DCContext) -> DCResult:
	var requested := path
	path = _resolve_script_path(path)

	if not _is_allowed(requested, path):
		return DCResult.fail(
			(
				"'%s' is outside the batch folder. Turn on the 'batch_allow_outside_root' "
				+ "project setting to run scripts from other locations."
			)
			% requested
		)

	if not FileAccess.file_exists(path):
		return DCResult.fail("File not found '%s'." % path)

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return DCResult.fail("Could not open '%s'." % path)

	var lines: Array[ScriptLine] = []
	var actual_line := 0

	while not file.eof_reached():
		actual_line += 1
		var raw_line := file.get_line()
		if actual_line == 1 and raw_line.begins_with("\ufeff"):
			raw_line = raw_line.substr(1) # UTF-8 BOM: not whitespace, it would end up in the command name
		var cmd_line := raw_line.strip_edges()
		if cmd_line.is_empty() or cmd_line.begins_with("#"):
			continue
		lines.append(ScriptLine.new(actual_line, cmd_line))

	file.close()

	var last_result := DCResult.say("")
	var slice_start := Time.get_ticks_usec()

	for entry: ScriptLine in lines:
		if Time.get_ticks_usec() - slice_start >= _DCKitNS.Executor.Executor.CHAIN_BUDGET_USEC:
			await Engine.get_main_loop().process_frame
			slice_start = Time.get_ticks_usec()
		if ctx.is_aborted():
			return DCResult.fail("Script '%s' aborted at line %d." % [path, entry.line_number])

		# run_nested shares this command's call stack and abort scope, so nested
		# commands show up as "bat > <cmd>" in the log and respect ctx.abort().
		var results: Array = await ctx.run_nested(entry.command)
		last_result = results.back() if not results.is_empty() else DCResult.say("")

		if not last_result.success:
			return DCResult.fail(
				"Script '%s' failed at line %d: %s"
				% [path, entry.line_number, last_result.full_message()]
			)

	return (
		DCResult.say("Script '%s' completed successfully." % DCResult.escape(path))
		if last_result.success
		else last_result
	)


func _bat() -> DCDefinition:
	return DCDefinition.new(
		"bat",
		func(ctx: DCContext) -> DCResult:
			if ctx.arg_count() < 1:
				return DCResult.fail("Requires a file path.")
			var r0 := await ctx.arg(0)
			if not r0.success:
				return r0
			return await run(r0.value_text(), ctx),
		"Executes a [b]bat.txt[/b] script file line by line.\n\n"
		+ "Lines beginning with [code]#[/code] are comments. "
		+ "Nested [b]bat[/b] calls are fully supported.\n"
		+ "Scripts must be inside the batch folder unless the "
		+ "[code]batch_allow_outside_root[/code] project setting is on.",
		[
			DCDefinition
			.Param
			.new("path")
			.describe("Path to the script file. Relative paths resolve from the configured root folder.")
			.completions(
				func() -> Array[String]:
					return _script_names(),
			)
		],
		true,
	)


func _resolve_batch_root(path: String) -> String:
	if OS.has_feature("editor"):
		if path.begins_with("res://") or path.begins_with("user://"):
			return ProjectSettings.globalize_path(path)
		return path

	var exe_dir := OS.get_executable_path().get_base_dir()

	# res:// → strip prefix, resolve relative to exe dir
	if path.begins_with("res://"):
		return exe_dir.path_join(path.trim_prefix("res://"))

	# user:// → strip user data root, resolve relative to exe dir
	if path.begins_with("user://"):
		var user_root := ProjectSettings.globalize_path("user://")
		var abs := ProjectSettings.globalize_path(path)
		if abs.begins_with(user_root):
			return exe_dir.path_join(abs.trim_prefix(user_root))
		return abs

	# Absolute path → use as-is; never feed an absolute path into path_join
	if path.is_absolute_path():
		return path

	# Relative path → resolve relative to exe dir
	return exe_dir.path_join(path)


# INTERNAL
## Scripts must sit inside the batch folder (".." and absolute paths included), unless the
## project setting allows more. File aliases are registered by game code, so they are trusted.
## Symlinks are not resolved, so a link inside the folder can still point outside it.
func _is_allowed(requested: String, resolved: String) -> bool:
	if _predefined_files.has(requested) or _DCKitSetting.get_batch_allow_outside_root():
		return true
	var root := _normalized(_root_folder)
	return not root.is_empty() and _normalized(resolved).begins_with(root + "/")


static func _normalized(path: String) -> String:
	var clean := path.replace("\\", "/").simplify_path().trim_suffix("/")
	return clean.to_lower() if OS.get_name() == "Windows" else clean


func _resolve_script_path(path: String) -> String:
	if _predefined_files.has(path):
		path = _predefined_files[path]

	# res:// and user:// → normalize to a native OS path,
	# same logic as _resolve_batch_root (editor: globalize, exported: exe-relative).
	if path.begins_with("res://") or path.begins_with("user://"):
		var ext := path.get_extension()
		if ext.is_empty() or ext.to_lower() in ["i", "ignore"]:
			path += ".txt"
		return _resolve_batch_root(path)

	# Native absolute path → use as-is.
	if path.is_absolute_path():
		return path

	# Relative path → add .txt if bare name, then anchor to the root folder.
	var ext := path.get_extension()
	if ext.is_empty() or ext.to_lower() in ["i", "ignore"]:
		path += ".txt"
	return _root_folder.path_join(path)


## Script names for completion. The folder scan is cached briefly because completion asks on every keystroke.
func _script_names() -> Array[String]:
	var now := Time.get_ticks_msec()
	if now - _script_cache_msec >= SCRIPT_CACHE_MSEC:
		var out: Array[String] = []
		for alias in _predefined_files:
			out.append(alias)
		_collect_scripts(_root_folder, "", out)
		out.sort()
		_script_cache = out
		_script_cache_msec = now
	return _script_cache


func _collect_scripts(folder: String, relative: String, out: Array[String], depth := 0) -> void:
	if depth > MAX_SCAN_DEPTH: # also stops symlink loops
		return
	var dir := DirAccess.open(folder)
	if dir == null:
		return

	dir.list_dir_begin()

	while true:
		var name := dir.get_next()
		if name.is_empty():
			break
		if name.begins_with("."):
			continue

		# Extension check catches: folder.ignore, folder.i, script.i, script.ignore
		var ext := name.get_extension().to_lower()
		if ext == "i" or ext == "ignore":
			continue

		# Basename check catches double-extension files: script.ignore.txt, script.i.txt
		var base := name.get_basename().to_lower()
		if base.ends_with(".i") or base.ends_with(".ignore"):
			continue

		var rel := name if relative.is_empty() else relative.path_join(name)
		var full := folder.path_join(name)

		if dir.current_is_dir():
			_collect_scripts(full, rel, out, depth + 1)
		elif ext == "txt":
			out.append("%s" % rel.get_basename())

	dir.list_dir_end()


class ScriptLine:
	var line_number: int
	var command: String


	func _init(p_line: int, p_cmd: String) -> void:
		line_number = p_line
		command = p_cmd
