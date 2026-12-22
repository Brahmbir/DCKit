## Writes the log to one file per session under the log directory, keeping only the newest few.
## WARNING: commands are written as typed, so passwords, tokens and other sensitive input end up in
## these files. Turn off DCKit's "logging/enabled" setting if that is not acceptable.
extends RefCounted

const _SUFFIX := "_session.log"

## A session file stops growing here, so a runaway command cannot fill the disk.
const MAX_SESSION_BYTES := 8 * 1024 * 1024

var enabled: bool = true

var _log_dir: String = "user://DCKit/logs"
var _max_files: int = 5
var _file: FileAccess


func configure(log_dir: String, max_files: int, is_enabled: bool) -> void:
	_log_dir = log_dir
	_max_files = maxi(max_files, 0)
	enabled = is_enabled and _max_files > 0


# Starts a fresh session file, deleting the oldest ones beyond max_files.
func open_session() -> void:
	_file = null
	if not enabled or _max_files == 0:
		return

	var absolute_path := ProjectSettings.globalize_path(_log_dir)
	var err := DirAccess.make_dir_recursive_absolute(absolute_path)
	if err != OK:
		_DCKitNS.warn(
			"LogFileWriter.open_session()",
			"could not create '%s' (err %d)" % [_log_dir, err],
		)
		return

	_rotate()

	var stamp := Time.get_datetime_string_from_system(false, true) \
			.replace(":", "-") \
			.replace(" ", "_")
	var path := _log_dir.path_join("%s_%d%s" % [stamp, OS.get_process_id(), _SUFFIX])
	var copy := 1
	while FileAccess.file_exists(path): # a second session in the same second must not overwrite the first
		copy += 1
		path = _log_dir.path_join("%s_%d_%d%s" % [stamp, OS.get_process_id(), copy, _SUFFIX])

	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_DCKitNS.warn("LogFileWriter.open_session()", "could not create '%s'" % path)


# The file stays open for the whole session; flush keeps it safe on a crash.
func append(line: String) -> void:
	if not enabled or _file == null:
		return
	if _file.get_position() >= MAX_SESSION_BYTES:
		_file.store_line("---- log truncated: the session file reached its size limit ----")
		_stop("the session file reached its size limit; later lines are not written")
	elif not _file.store_line(line):
		_stop("could not write to the session file")
	else:
		_file.flush()


# Closes the file first: the warning is itself logged, and must not come back here.
func _stop(reason: String) -> void:
	_file.flush()
	_file = null
	_DCKitNS.warn("LogFileWriter.append()", reason)


func _rotate() -> void:
	var files: Array = []
	for f in DirAccess.get_files_at(_log_dir):
		if f.ends_with(_SUFFIX):
			files.append(f)
	files.sort()

	while not files.is_empty() and files.size() >= _max_files:
		DirAccess.remove_absolute(_log_dir.path_join(files.pop_front()))
