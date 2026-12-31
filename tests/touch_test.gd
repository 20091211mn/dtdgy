extends SceneTree
# Simulates a finger on a phone: a swipe that starts on a card must scroll and
# must not press it; a plain tap must still press it.
var fails := 0

func check(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1

func _f(n := 4) -> void:
	for i in n:
		await process_frame

func _touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = root.get_final_transform() * pos
	e.pressed = down
	Input.parse_input_event(e)

func _swipe(from: Vector2, dy: float) -> void:
	_touch(from, true)
	await _f()
	var last := from
	for i in range(1, 9):
		var p := from + Vector2(0, dy * i / 8.0)
		var e := InputEventScreenDrag.new()
		e.position = root.get_final_transform() * p
		e.relative = root.get_final_transform().basis_xform(p - last)
		last = p
		Input.parse_input_event(e)
		await _f(2)
	_touch(last, false)
	await _f(8)

func _initialize() -> void:
	_run()

func _run() -> void:
	Input.emulate_touch_from_mouse = true   # a phone has a touchscreen
	print("touchscreen: ", DisplayServer.is_touchscreen_available())
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _f(12)
	for screen in ["menu", "settings"]:
		main._show(screen)
		await _f(8)
		var scr: Control = main.menu_root if screen == "menu" else main.settings_root
		var sc: ScrollContainer = scr.get_child(0)
		var pressed := [0]
		var targets := sc.find_children("*", "BaseButton", true, false).filter(func(b):
			return (b as Control).is_visible_in_tree() and sc.get_global_rect().encloses((b as Control).get_global_rect()))
		check(targets.size() > 0, screen + ": has buttons on screen")
		for b in targets:
			b.pressed.connect(func(): pressed[0] += 1)
		var tried := 0
		var scrolled := 0
		for b in targets.slice(-3):
			sc.scroll_vertical = 0
			await _f()
			await _swipe((b as Control).get_global_rect().get_center(), -180)
			tried += 1
			if sc.scroll_vertical > 40:
				scrolled += 1
		check(scrolled == tried, "%s: swipe on a button scrolls (%d/%d)" % [screen, scrolled, tried])
		check(pressed[0] == 0, "%s: swipe presses nothing (%d)" % [screen, pressed[0]])
	# a tap still works
	main._show("menu")
	await _f(8)
	var msc: ScrollContainer = main.menu_root.get_child(0)
	msc.scroll_vertical = 0
	await _f(8)
	var bs := msc.find_children("*", "Button", true, false)
	var tapped := [0]
	bs[0].pressed.connect(func(): tapped[0] += 1)
	var at: Vector2 = bs[0].get_global_rect().get_center()
	_touch(at, true)
	await _f()
	_touch(at, false)
	await _f(8)
	check(tapped[0] == 1, "tap presses the card once (%d)" % tapped[0])
	print("TOUCH FAILS: ", fails)
	quit(1 if fails else 0)
