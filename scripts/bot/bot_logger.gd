extends Logger
## Copies every printed line and error to the test link (Godot 4.5+, scripts/bot/bot_link.gd).
## Logging can happen on any thread, so lines are queued here and sent from the link's _process.

var _mutex := Mutex.new()
var _lines: Array = []
var _dropped := 0


func _log_message(message: String, error: bool) -> void:
	_push({"k": "err" if error else "out", "text": message.strip_edges(false, true)})


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array) -> void:
	var kinds := ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"]
	var bt := ""
	for b in script_backtraces:
		if b != null and b.has_method("format"):
			bt += str(b.format())
	_push({"k": "error", "type": kinds[error_type] if error_type < kinds.size() else "ERROR",
		"text": rationale if rationale != "" else code, "code": code, "where": "%s:%d %s" % [file, line, function], "trace": bt.left(1500)})


func _push(d: Dictionary) -> void:
	_mutex.lock()
	# The same error over and over (some engine errors repeat every frame): count it instead.
	var last: Dictionary = _lines[-1] if not _lines.is_empty() else {}
	if not last.is_empty() and last.get("text") == d.get("text") and last.get("where") == d.get("where"):
		last["n"] = int(last.get("n", 1)) + 1
	elif _lines.size() < 500:
		_lines.append(d)
	else:
		_dropped += 1
	_mutex.unlock()


func take() -> Array:
	_mutex.lock()
	var out := _lines
	if _dropped > 0:
		out.append({"k": "err", "text": "(%d more log lines dropped)" % _dropped})
		_dropped = 0
	_lines = []
	_mutex.unlock()
	return out
