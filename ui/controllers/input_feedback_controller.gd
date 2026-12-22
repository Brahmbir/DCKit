extends RefCounted
## Runs the analyzer on the console input line and fans the result out to the
## diagnostics view, the signature-help view, and the completion provider.

signal analysis_changed(analysis) # DCAnalysisResult
signal scope_changed(scope) # DCAnalysisResult.Scope

const DiagnosticsView = preload("./diagnostics_view.gd")
const SignatureHelpView = preload("./signature_help_view.gd")

## Lines up to this length are analyzed on every keystroke; longer ones once typing pauses.
const LIVE_LENGTH := 512
const PAUSE_SECONDS := 0.15

## Most recent analysis, for UI and tooling. The executor runs its own analysis on submit.
var latest_analysis = null # DCAnalysisResult

## Read once from project settings. A switched-off feature is skipped, not just hidden.
var diagnostics_enabled: bool # error panel
var signature_help_enabled: bool # info panel

var diagnostics_view: DiagnosticsView
var signature_help_view: SignatureHelpView
var completion_provider: _DCKitNS.Core.AutoComplete = null

var _analyzer_ref: WeakRef
var _current_text := ""
var _current_cursor := -1
var _last_scope_key: Array = []
var _request := 0 # only the newest delayed analysis runs
var _pending := false


func _init(analyzer) -> void:
	_analyzer_ref = weakref(analyzer)
	diagnostics_view = DiagnosticsView.new()
	signature_help_view = SignatureHelpView.new()

	diagnostics_enabled = _DCKitSetting.get_feedback_error_panel()
	signature_help_enabled = _DCKitSetting.get_feedback_info_panel()


func set_completion_provider(provider: _DCKitNS.Core.AutoComplete) -> void:
	completion_provider = provider


## True while `text` is exactly what `latest_analysis` was computed from, so its fix offsets apply.
func is_current(text: String) -> bool:
	return latest_analysis != null and text == _current_text


#region Input events
func handle_text_changed(text: String, cursor_pos: int) -> void:
	_request += 1
	var tree := Engine.get_main_loop() as SceneTree
	_pending = text.length() > LIVE_LENGTH and tree != null
	if not _pending:
		_analyze(text, cursor_pos)
		return

	_current_cursor = cursor_pos
	if completion_provider != null:
		completion_provider.update(null, text, cursor_pos) # old offsets would no longer fit
	# Runs while the game is paused and ignores time_scale.
	var timer := tree.create_timer(PAUSE_SECONDS, true, false, true)
	timer.timeout.connect(_on_typing_paused.bind(_request, text))


func _on_typing_paused(request: int, text: String) -> void:
	if request != _request:
		return
	_pending = false
	_analyze(text, _current_cursor)


func _analyze(text: String, cursor_pos: int) -> void:
	var analyzer = _analyzer_ref.get_ref() as _DCKitNS.Analyzer.Analyzer
	if analyzer == null:
		_DCKitNS.error("InputFeedbackController.handle_text_changed()", "analyzer is null")
		return

	_current_text = text
	_current_cursor = cursor_pos
	latest_analysis = analyzer.analyze(text, cursor_pos)

	if diagnostics_enabled:
		_refresh_diagnostics()
	if signature_help_enabled:
		_refresh_signature_help(true)
	_refresh_completions()

	analysis_changed.emit(latest_analysis)
	scope_changed.emit(latest_analysis.scope)


func handle_cursor_moved(cursor_pos: int) -> void:
	if latest_analysis == null:
		return
	# A caret event right after a text change reports the same position
	# and was already handled.
	if cursor_pos == _current_cursor:
		return
	if _pending:
		_current_cursor = cursor_pos # picked up by the delayed analysis
		return

	var analyzer = _analyzer_ref.get_ref() as _DCKitNS.Analyzer.Analyzer
	if analyzer == null:
		_DCKitNS.error("InputFeedbackController.handle_cursor_moved()", "analyzer is null")
		return

	_current_cursor = cursor_pos
	latest_analysis.scope = analyzer.scope_at(latest_analysis.ast, cursor_pos)

	if signature_help_enabled:
		_refresh_signature_help()
	_refresh_completions()

	scope_changed.emit(latest_analysis.scope)
#endregion


#region Refresh helpers
func _refresh_diagnostics() -> void:
	diagnostics_view.update(latest_analysis.diagnostics)


## Skips the rebuild when the scope points at the same definition and the same
## argument/part slot as last time, unless `force` is set.
func _refresh_signature_help(force := false) -> void:
	var scope = latest_analysis.scope
	var key := _scope_key(scope)
	if not force and key == _last_scope_key:
		return
	_last_scope_key = key
	signature_help_view.update(scope)


func _refresh_completions() -> void:
	if completion_provider != null:
		completion_provider.update(latest_analysis, _current_text, _current_cursor)


func _scope_key(scope) -> Array:
	if scope == null:
		return []
	return [
		scope.kind,
		scope.get_active(),
		scope.arg_index,
		scope.part_index,
		scope.index,
		scope.key,
		scope.path,
	]
#endregion
