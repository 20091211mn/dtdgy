extends SceneTree
## Takes UI screenshots for visual review. Needs a real (virtual) display, e.g. under xvfb:
##   SHOT_DIR=shots SHOT_TAG=phone FORCE_MOBILE=1 xvfb-run godot --rendering-method gl_compatibility \
##     --resolution 540x1200 --path . --script res://tests/screenshots.gd

var main: Control
var dir := "shots"
var tag := "shot"


func _frames(n: int = 6) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png("%s/%s_%s.png" % [dir, tag, name])
	print("saved ", name, " ", img.get_size())


func _initialize() -> void:
	_run()


func _run() -> void:
	var d := OS.get_environment("SHOT_DIR")
	if d != "":
		dir = d
	var t := OS.get_environment("SHOT_TAG")
	if t != "":
		tag = t
	Engine.set_meta("boot_demo", true)
	var boot: Node = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	await _frames(6)
	await _shot("0_boot")
	boot.queue_free()
	Engine.remove_meta("boot_demo")
	await _frames(3)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	await _shot("1_menu")
	main._open_setup("cpu")
	await _shot("1b_setup")
	main._show("settings")
	await _shot("1c_settings")
	main._show("menu")
	I18n.set_language("ar")
	await _frames(4)
	await _shot("2_menu_ar")
	I18n.set_language("en")
	main._open_lobby("join_lan")
	await _shot("3_lobby")
	main._close_lobby()
	main._start_game("local", 0, 600, 2)
	await _frames(4)
	var moves := ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6", "f3g5", "d7d5", "e4d5", "c6a5"]
	for u in moves:
		var m: int = main.board.move_from_uci(u)
		main._on_move_requested(m & 63, (m >> 6) & 63, (m >> 12) & 7)
	var waited := 0.0
	while waited < 40.0:
		var done := 0
		for c in main.classes:
			if c.has("cls"):
				done += 1
		if done == moves.size():
			break
		await create_timer(0.25).timeout
		waited += 0.25
	main._goto(7)
	await _shot("4_game_move7")
	main._goto(10)
	main.board_view.selected = 12
	await _shot("5_game_end")
	I18n.set_language("ar")
	await _frames(4)
	await _shot("6_game_ar")
	I18n.set_language("en")
	main._finish("1-0", "Checkmate! White wins")
	await _shot("7_result")
	main._leave()
	main._start_game("cpu", ChessBoard.BLACK, 600, 0)
	var w2 := 0.0
	while main.sans.size() < 1 and w2 < 30.0:
		await create_timer(0.25).timeout
		w2 += 0.25
	await create_timer(0.5).timeout
	await _shot("8_cpu")
	main._leave()
	main.online_ratings = {"bullet": {"r": 1200, "prov": true}, "blitz": {"r": 1312, "prov": false}, "rapid": {"r": 1245, "prov": true}}
	main._online_refresh_ratings()
	main._show("online")
	main.online_status.text = "Connected as Player"
	main.online_tc_box.modulate.a = 1.0
	main._relayout()
	await create_timer(0.4).timeout
	await _shot("9_online")
	quit(0)
