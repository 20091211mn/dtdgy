class_name ChessCom
extends Node
## Fetches a game from chess.com by its link. Uses the public data API
## (api.chess.com/pub, monthly archives of a player) to get the PGN. When no
## username is given it first asks chess.com's game page endpoint who played.

signal finished(ok: bool, pgn: String, message: String)

const UA := "ChessApp/1.0 (github.com/20091211mn/dtdgy)"
var http: HTTPRequest
var busy := false


func _ready() -> void:
	http = HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)


func _get_json(url: String) -> Variant:
	if http.request(url, ["User-Agent: " + UA, "Accept: application/json"]) != OK:
		return null
	var r: Array = await http.request_completed
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS or int(r[1]) != 200:
		return null
	return JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())


## kind = "live" | "daily". months = ["2024/05", ...] to search for each name.
func fetch(link: String, username: String) -> void:
	if busy:
		return
	busy = true
	var res := await _fetch(link, username.strip_edges().to_lower())
	busy = false
	finished.emit(res["ok"], res.get("pgn", ""), res.get("msg", ""))


func _fetch(link: String, username: String) -> Dictionary:
	var info := PgnImport.link_info(link)
	if info.is_empty():
		return {"ok": false, "msg": "BAD_LINK"}
	var id: String = info["id"]
	var names: Array = []
	var preferred := ""
	if username != "":
		names.append(username)
	else:
		var d = await _get_json("https://www.chess.com/callback/%s/game/%s" % [info["kind"], id])
		if d is Dictionary and d.get("game") is Dictionary:
			var h = d["game"].get("pgnHeaders", {})
			if h is Dictionary:
				for k in ["White", "Black"]:
					if str(h.get(k, "")) != "":
						names.append(str(h[k]).to_lower())
				var dt := str(h.get("Date", "")).split(".")
				if dt.size() >= 2:
					preferred = "%s/%s" % [dt[0], dt[1]]
		if names.is_empty():
			return {"ok": false, "msg": "NEED_USERNAME"}
	for n in names:
		var arch = await _get_json("https://api.chess.com/pub/player/%s/games/archives" % n)
		if not (arch is Dictionary) or not (arch.get("archives") is Array):
			continue
		var urls: Array = arch["archives"].duplicate()
		urls.reverse()  # newest first
		if preferred != "":
			urls.sort_custom(func(a, b): return (str(a).ends_with(preferred)) and not str(b).ends_with(preferred))
		var tried := 0
		for u in urls:
			tried += 1
			if tried > 14:
				break
			var month = await _get_json(str(u))
			if not (month is Dictionary) or not (month.get("games") is Array):
				continue
			for g in month["games"]:
				if g is Dictionary and str(g.get("url", "")).ends_with("/" + id) and str(g.get("pgn", "")) != "":
					return {"ok": true, "pgn": str(g["pgn"])}
	return {"ok": false, "msg": "NOT_FOUND"}
