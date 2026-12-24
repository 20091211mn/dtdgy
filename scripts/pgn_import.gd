class_name PgnImport
extends RefCounted
## Parses a PGN (as exported by chess.com / lichess) into UCI moves by replaying
## the SAN moves on our own board, so every move is validated.

const START_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"


static func _norm(s: String) -> String:
	return s.replace("+", "").replace("#", "").replace("!", "").replace("?", "").replace("0", "O").strip_edges()


## Returns {ok, error, headers, ucis, sans}.
static func parse(text: String) -> Dictionary:
	var headers := {}
	var tag := RegEx.new()
	tag.compile("\\[(\\w+)\\s+\"([^\"]*)\"\\]")
	for m in tag.search_all(text):
		headers[m.get_string(1)] = m.get_string(2)
	var variant := str(headers.get("Variant", "Standard")).to_lower()
	if variant != "standard" and variant != "chess" and variant != "":
		return {"ok": false, "error": "UNSUPPORTED_VARIANT"}
	if headers.has("FEN") and str(headers["FEN"]).split(" ")[0] != START_FEN.split(" ")[0]:
		return {"ok": false, "error": "UNSUPPORTED_FEN"}
	var body := tag.sub(text, " ", true)
	for pat in ["\\{[^}]*\\}", ";[^\\n]*", "\\$\\d+"]:
		var r := RegEx.new()
		r.compile(pat)
		body = r.sub(body, " ", true)
	var var_re := RegEx.new()
	var_re.compile("\\([^()]*\\)")
	for i in 6:
		body = var_re.sub(body, " ", true)
	var num := RegEx.new()
	num.compile("\\d+\\.+")
	body = num.sub(body, " ", true)
	var board := ChessBoard.new()
	var ucis: Array = []
	var sans: Array = []
	for tok in body.split(" ", false):
		var t := String(tok).strip_edges()
		if t == "" or t in ["1-0", "0-1", "1/2-1/2", "*", "½-½"]:
			continue
		var want := _norm(t)
		var found := -1
		for m in board.legal_moves():
			if _norm(board.san(m)) == want:
				found = m
				break
		if found < 0:
			return {"ok": false, "error": "ILLEGAL", "ply": ucis.size() + 1, "token": t}
		var info := board.play(found)
		ucis.append(info["uci"])
		sans.append(info["san"])
	if ucis.is_empty():
		return {"ok": false, "error": "EMPTY"}
	return {"ok": true, "headers": headers, "ucis": ucis, "sans": sans}


## Extracts the numeric game id (and live/daily) from any chess.com game link.
static func link_info(link: String) -> Dictionary:
	var l := link.strip_edges().to_lower()
	if not l.contains("chess.com"):
		return {}
	var re := RegEx.new()
	re.compile("(\\d{6,})")
	var all := re.search_all(l)
	if all.is_empty():
		return {}
	return {"id": all[all.size() - 1].get_string(1), "kind": "daily" if l.contains("daily") else "live"}
