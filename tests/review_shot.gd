extends SceneTree
var main: Control
func _frames(n: int = 6) -> void:
	for i in n:
		await process_frame
func _shot(name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOT_DIR"), name])
func _initialize() -> void:
	_run()
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	await _shot("r1_menu")
	main._show("import")
	await _shot("r2_import")
	main._load_pgn('[White "alice"]\n[Black "bob"]\n[WhiteElo "1200"]\n[BlackElo "1180"]\n\n1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. c3 Nf6 5. d4 exd4 6. cxd4 Bb4+ 7. Nc3 Nxe4 8. O-O Nxc3 9. bxc3 Bxc3 10. Ba3 d5 1-0')
	var waited := 0.0
	while waited < 90.0:
		var done := 0
		for c in main.classes:
			if c.has("cls"):
				done += 1
		if done == main.classes.size():
			break
		await create_timer(0.5).timeout
		waited += 0.5
	main._goto(11)
	await _frames(20)
	print("SIZES root ", main.game_root.size, " side ", main.side.size, " scroll ", main.review_scroll.size, " wrap ", main.side_wrap.size, " box ", main.game_box.size, " bar-bottom?")
	await _shot("r3_review")
	print("classes done in ", waited, "s, ply ", main.sans.size(), " active ", main.game_active)
	quit()
