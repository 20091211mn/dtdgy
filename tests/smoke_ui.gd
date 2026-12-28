extends SceneTree
## Runs the real main scene headless: plays moves through the UI code path and waits for
## the background analysis to label them. godot --headless --path . --script res://tests/smoke_ui.gd

var main: Control
var frame := 0
var elapsed := 0.0
var fails := 0
var moves := ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6", "f3g5", "d7d5", "e4d5", "c6a5"]


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


var finished := false
var quit_frames := 0


func _process(delta: float) -> bool:
	if finished:
		quit_frames += 1
		if quit_frames > 5:
			quit(fails)
		return false
	frame += 1
	elapsed += delta
	if frame == 1:
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		return false
	if frame == 3:
		main._start_game("local", 0, 600, 2)
		for u in moves:
			var m: int = main.board.move_from_uci(u)
			check(m >= 0, "legal " + u)
			main._on_move_requested(m & 63, (m >> 6) & 63, (m >> 12) & 7)
		check(main.sans.size() == moves.size(), "moves applied: " + str(main.sans))
		main._goto(3)
		main._goto(main.sans.size())
		I18n.set_language("ar")
		main._refresh_all(false)
		I18n.set_language("en")
		main._refresh_all(false)
		return false
	if frame > 3:
		var done := 0
		for c in main.classes:
			if c.has("cls"):
				done += 1
		if done == moves.size() or elapsed > 60.0:
			check(done == moves.size(), "all moves analysed (%d/%d)" % [done, moves.size()])
			var labels: Array = []
			for c in main.classes:
				labels.append(c.get("cls", "?"))
			print("classes: ", labels)
			check(main.classes[0]["cls"] == "book", "1.e4 labelled book")
			check(main._pgn().contains("1. e4 e5 2. Nf3 Nc6"), "PGN export")
			main._on_resign_pressed()
			main.confirm_action.call()
			check(not main.game_active, "resign ends game")
			main._start_game("net", main.W, 0, 0)
			main.premove_on = true
			main._on_move_requested(12, 28, 0)
			check(main._premove_allowed(), "premove allowed on opponent turn")
			check(main._can_pick(6), "can pick knight for premove")
			main._on_move_requested(6, 21, 0)
			check(main.pm_from == 6 and main.sans.size() == 1, "premove queued")
			main._apply_move(main.board.move_from_uci("e7e5"), true)
			main._run_premove()
			check(main.sans.size() == 3 and main.sans[2] == "Nf3", "premove executed: " + str(main.sans))
			print("FAILS: ", fails)
			root.remove_child(main)
			main.free()
			finished = true
			return false
	return false
