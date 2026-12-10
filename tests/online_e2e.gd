extends SceneTree
## Two real Main scenes play through the real chess server (SERVER env, default ws://127.0.0.1:18080/ws).

var a: Control
var b: Control
var fails := 0
var frame := 0
var t := 0.0
var step := 0
var done := false
var qf := 0
var wait_t := 0.0
var server_url := ""
var started := false


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _initialize() -> void:
	var url := OS.get_environment("SERVER")
	if url == "":
		url = "ws://127.0.0.1:18080/ws"
	a = load("res://scenes/main.tscn").instantiate()
	b = load("res://scenes/main.tscn").instantiate()
	root.add_child(a)
	root.add_child(b)
	server_url = url


func _white() -> Control:
	return a if a.my_color == 1 else b


func _black() -> Control:
	return b if a.my_color == 1 else a


func _process(delta: float) -> bool:
	if done:
		if qf < 5 and (a.job_busy or b.job_busy) and t < 38.0:
			t += delta
			return false
		qf += 1
		if qf == 5:
			a.queue_free()
			b.queue_free()
			a = null
			b = null
		if qf > 8:
			quit(fails)
		return false
	if not started:
		started = true
		for m in [a, b]:
			m.online.url = server_url
			m._open_online()
		return false
	t += delta
	wait_t += delta
	if t > 40.0:
		check(false, "timeout in step %d" % step)
		done = true
		return false
	match step:
		0:
			if a.online.is_open() and b.online.is_open() and a.online_ratings.has("blitz") and b.online_ratings.has("blitz"):
				check(true, "both connected and logged in")
				a._online_queue(300, 0)
				b._online_queue(300, 0)
				step = 1
		1:
			if a.game_active and b.game_active:
				check(a.mode == "online" and a.my_color == -b.my_color, "matched with opposite colours")
				check(a.names[0] != a.names[1], "two distinct names: %s vs %s" % [a.names[0], a.names[1]])
				step = 2
				wait_t = 0.0
		2:
			var seq := [[12, 28], [52, 36], [6, 21], [57, 42]]
			var n: int = _white().sans.size()
			if n < 4:
				var mover := _white() if n % 2 == 0 else _black()
				if wait_t > 0.4 and mover.board.turn == mover.my_color:
					mover._on_move_requested(seq[n][0], seq[n][1], 0)
					wait_t = 0.0
			elif a.sans.size() == 4 and b.sans.size() == 4:
				check(a.fens[4] == b.fens[4], "both clients agree on the position")
				_black().online.send({"t": "resign"})
				step = 3
		3:
			if not a.game_active and not b.game_active:
				check(_white().result_code == "1-0", "white wins by resignation: " + _white().result_code)
				check("(" in _white().result_label.text, "result shows rating change: " + _white().result_label.text.replace("\n", " | "))
				done = true
	return false
