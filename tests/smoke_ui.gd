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
var drain := false
var drain_t := 0.0
var quit_frames := 0


func _process(delta: float) -> bool:
	if finished:
		quit_frames += 1
		if quit_frames > 5:
			quit(fails)
		return false
	if drain:
		drain_t += delta
		if (not main.job_busy and main.jobs.is_empty() and drain_t > 0.3) or drain_t > 20.0:
			print("FAILS: ", fails)
			root.remove_child(main)
			main.free()
			finished = true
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
			var im := Image.create(300, 180, false, Image.FORMAT_RGBA8)
			for yy in 180:
				for xx in 300:
					im.set_pixel(xx, yy, Color((xx * 7 % 255) / 255.0, (yy * 13 % 255) / 255.0, 0.5))
			im.save_png("user://t_photo.png")
			check(main._set_photo_from_file("user://t_photo.png"), "photo imported")
			check(main.photo_b64.length() > 100 and main.photo_b64.length() <= 20000, "photo size " + str(main.photo_b64.length()))
			check(main._tex_from_b64(main.photo_b64) != null, "photo decodes")
			main.net_opp = {"av": 5, "cc": "ly", "ph": main.photo_b64}
			main._start_game("net", main.W, 0, 0)
			check(main._profile_for(-1)["cc"] == "ly" and main._profile_for(-1)["av"] == 5, "opponent profile in net mode")
			main._refresh_cards()
			main._show_profile(0)
			check(main.prof_panel.visible, "profile popup opens")
			main._remove_photo()
			main._on_move_requested(12, 28, 0)
			var sync: Dictionary = main._spec_sync_msg()
			sync = JSON.parse_string(JSON.stringify(sync))
			main._spec_start(sync)
			check(main.mode == "spectate" and main.sans == ["e4"], "spectator synced: " + str(main.sans))
			main._on_net_message({"t": "spec_move", "uci": "e7e5", "wms": 1000.0, "bms": 900.0, "_from": 1})
			check(main.sans.size() == 2, "spectator got move")
			check(not main._can_pick(8) and not main.board_view.interactive, "spectator cannot move")
			check(main._profile_for(-1)["av"] == 5, "spectator sees both profiles")
			main._on_net_message({"t": "spec_end", "code": "1-0", "headline": "x", "_from": 1})
			check(not main.game_active, "spectator game ended")
			main._online_sync({"id": "g1", "color": 0, "white": "A", "black": "B", "wr": 800, "br": 900, "wprov": false, "bprov": false,
				"base": 300, "inc": 0, "moves": ["d2d4"], "wms": 1000, "bms": 1000})
			check(main.mode == "spectate" and main.sans.size() == 1, "online spectate sync")
			main._on_online_message({"t": "move", "uci": "d7d5", "wms": 900.0, "bms": 900.0, "ply": 2})
			check(main.sans.size() == 2, "online spectate move")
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
			main.board.load_fen("8/P7/8/8/8/8/k6K/8 w - - 0 1")
			main.my_color = main.W
			main.board_view.auto_queen = true
			main.board_view.snap = main.board.sq.duplicate()
			var got_promo := [-1]
			main.board_view.move_requested.connect(func(_f, _t, pr): got_promo[0] = pr)
			main.board_view._attempt(48, 56)
			check(got_promo[0] == 5, "auto-queen promotes to queen: " + str(got_promo[0]))
			main.history_path = "user://h_test.json"
			DirAccess.remove_absolute(ProjectSettings.globalize_path(main.history_path))
			main.names = ["A", "B"]
			main._start_game("local", main.W, 0, 0)
			for u in ["f2f3", "e7e5", "g2g4", "d8h4"]:
				main._apply_move(main.board.move_from_uci(u), true)
			var h := GameHistory.load_all(main.history_path)
			check(h.size() == 1 and h[0]["result"] == "0-1", "finished game saved to history")
			check(main.result_panel.visible and main.result_title.text != "", "result sheet shown")
			main._show("games")
			check(main.games_root.visible and main.nav_bar.visible and not main.result_panel.visible, "my games screen")
			check(PgnImport.parse(h[0]["pgn"])["ok"], "saved PGN can be reviewed")
			main._show("menu")
			main.game_active = false
			main.jobs.clear()
			drain = true
			return false
			return false
	return false
