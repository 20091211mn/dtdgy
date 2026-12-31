extends SceneTree
var main: Control
var dir := ""

func _f(n := 8) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await _f()
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	_report(name, main)


## Lists controls that stick out of the window (vertically only outside scroll views).
func _report(name: String, n: Node, in_scroll := false) -> void:
	if n is Control:
		var c := n as Control
		if not c.visible:
			return
		var r := c.get_global_rect()
		var v := c.get_viewport_rect().size
		if r.size.x > 0 and (r.position.x < -2 or r.end.x > v.x + 2 or (not in_scroll and r.end.y > v.y + 2)):
			print("OVERFLOW ", name, " ", c.get_class(), " ", r, " view ", v, " ", c.get("text") if c.get("text") != null else "")
			return
	for k in n.get_children():
		_report(name, k, in_scroll or n is ScrollContainer)

func _initialize() -> void:
	_run()

func _run() -> void:
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	main = load("res://scenes/main.tscn").instantiate()
	main.history_path = "user://h_shot.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.history_path))
	root.add_child(main)
	await _f()
	I18n.set_language("ar")
	main.country = "ly"
	main.player_name = "محمد"
	for i in 9:
		GameHistory.add({"date": "2026-12-30", "mode": "cpu", "white": "محمد", "black": "Sami", "me": 1,
			"result": ["1-0", "0-1", "1-0", "1/2-1/2"][i % 4], "pgn": "1. e4 e5", "plies": 30 + i, "cat": "rapid", "rating": 800 + i * 13 - (i % 3) * 9}, main.history_path)
	main._show("menu")
	await _shot("1_home")
	main._show("games")
	await _shot("2_games")
	main._open_setup("cpu")
	await _shot("3_setup")
	main._show("settings")
	await _shot("4_settings")
	main.settings_root.get_child(0).scroll_vertical = 640
	await _shot("4b_settings")
	main.cpu_level = 1
	main.names = ["محمد", "Sami"]
	main.cur_cat = "rapid"
	main._start_game("cpu", 1, 600, 0)
	for u in ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6"]:
		main._apply_move(main.board.move_from_uci(u), true)
		main.jobs.clear()
	await create_timer(1.0).timeout
	await _shot("5_game")
	main._on_options_pressed()
	await _shot("6_options")
	main.opts_panel.hide()
	main.names = ["عبدالرحمن المبارك ٢", "abcdefghijklmnopqrst (1234)"]
	main._refresh_cards()
	await _shot("5b_longnames")
	main._finish("1-0", "كش مات")
	await _shot("7_result")
	main._show("online")
	main.online_ratings = {"bullet": {"r": 1200, "prov": true}, "blitz": {"r": 1312, "prov": false}, "rapid": {"r": 1245, "prov": true}}
	main._online_refresh_ratings()
	main.online_status.text = "متصل باسم محمد"
	main._relayout()
	await _shot("8_online")
	I18n.set_language("en")
	main.queue_free()
	await _f()
	main = load("res://scenes/main.tscn").instantiate()
	main.history_path = "user://h_shot.json"
	root.add_child(main)
	await _f()
	I18n.set_language("en")
	main._show("menu")
	await _shot("9_home_en")
	main._show("import")
	await _shot("10_import")
	main.jobs.clear()
	await create_timer(1.0).timeout
	quit(0)
