class_name UciEngine
extends RefCounted
## Talks UCI to a native Stockfish process (bundled on Android).
## analyze_all() runs in a worker thread and reports each position through
## the callback (called on the main thread via call_deferred).

var pid := -1
var _in: FileAccess
var _err: FileAccess
var ready := false


func start(path: String) -> bool:
	if path == "" or not FileAccess.file_exists(path):
		return false
	var p := OS.execute_with_pipe(path, [])
	if p.is_empty() or not p.has("stdio"):
		return false
	pid = int(p["pid"])
	_in = p["stdio"]
	_err = p["stderr"]
	_send("uci")
	if not _wait_for("uciok", 8000):
		stop()
		return false
	var threads := clampi(OS.get_processor_count() / 2, 1, 4)
	_send("setoption name Threads value %d" % threads)
	_send("setoption name Hash value 32")
	_send("setoption name MultiPV value 2")
	_send("isready")
	ready = _wait_for("readyok", 8000)
	if not ready:
		stop()
	return ready


func _send(line: String) -> void:
	if _in != null:
		_in.store_string(line + "\n")
		_in.flush()


func _wait_for(token: String, timeout_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_ms:
		if not _in.is_open():
			return false
		var line := _in.get_line()
		if line.begins_with(token):
			return true
		if line == "" and not OS.is_process_running(pid):
			return false
	return false


func stop() -> void:
	ready = false
	if pid > 0:
		OS.kill(pid)
	pid = -1
	_in = null
	_err = null


## Blocking: analyses one position. Returns {cp (side to move), cp2 (2nd best or null), best} or {}.
func analyze(fen: String, movetime_ms: int) -> Dictionary:
	if not ready:
		return {}
	_send("position fen " + fen)
	_send("go movetime %d" % movetime_ms)
	var scores := {}
	var best := ""
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < movetime_ms + 15000:
		var line := _in.get_line()
		if line.begins_with("bestmove"):
			var parts := line.split(" ")
			best = parts[1] if parts.size() > 1 else ""
			break
		if line.begins_with("info") and line.contains(" score ") and line.contains(" pv "):
			var tok := line.split(" ")
			var mpv := 1
			var sc := 0
			var have := false
			for i in tok.size():
				if tok[i] == "multipv" and i + 1 < tok.size():
					mpv = int(tok[i + 1])
				elif tok[i] == "score" and i + 2 < tok.size():
					var v := int(tok[i + 2])
					if tok[i + 1] == "cp":
						sc = v
						have = true
					elif tok[i + 1] == "mate":
						sc = (10000 - absi(v) * 10) * (1 if v > 0 else -1)
						have = true
			if have:
				scores[mpv] = sc
	if best == "" or best == "(none)" or not scores.has(1):
		return {}
	return {"cp": int(scores[1]), "cp2": (int(scores[2]) if scores.has(2) else null), "best": best}
