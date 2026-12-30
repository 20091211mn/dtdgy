class_name GameHistory
extends RefCounted
## Finished games kept on this device (newest first), for the "My games" screen.

const PATH := "user://history.json"
const LIMIT := 100


static func load_all(path := PATH) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Array:
		return []
	return (d as Array).filter(func(e): return e is Dictionary and e.has("result") and e.has("pgn"))


static func add(entry: Dictionary, path := PATH) -> void:
	var all := load_all(path)
	all.push_front(entry)
	if all.size() > LIMIT:
		all.resize(LIMIT)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(all))
		f.close()


## "win" / "loss" / "draw" from the owner's side; "" when there is no owner (pass and play).
static func outcome(e: Dictionary) -> String:
	var me := int(e.get("me", 0))
	var r := str(e.get("result", "*"))
	if r == "1/2-1/2":
		return "draw"
	if me == 0 or (r != "1-0" and r != "0-1"):
		return ""
	return "win" if (r == "1-0") == (me > 0) else "loss"


static func stats(all: Array) -> Dictionary:
	var s := {"win": 0, "loss": 0, "draw": 0}
	for e in all:
		var o := outcome(e)
		if o != "" and int(e.get("me", 0)) != 0:
			s[o] += 1
	s["total"] = s["win"] + s["loss"] + s["draw"]
	return s
