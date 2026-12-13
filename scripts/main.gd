extends Control
## Main scene: menu, lobby (LAN / Bluetooth), the game screen with clocks, move
## list, evaluation bar and chess.com-style move classification marks.

const W := ChessBoard.WHITE
const B := ChessBoard.BLACK
const BG := Color("#302e2b")
const PANEL := Color("#262522")
const GREEN := Color("#81b64c")
const TIME_CONTROLS := [
	["1 + 0  Bullet", 60, 0], ["3 + 0  Blitz", 180, 0], ["3 + 2  Blitz", 180, 2],
	["5 + 0  Blitz", 300, 0], ["10 + 0  Rapid", 600, 0], ["15 + 10  Rapid", 900, 10],
	["30 + 0  Classical", 1800, 0], ["No clock", 0, 0],
]
const SETTINGS := "user://settings.cfg"

# --- game state
var board := ChessBoard.new()
var mode := "local"          # "local", "cpu", "net" or "online"
var cpu_level := 1
var board_theme := "green"
var sound_on := true
var theme_opt: OptionButton
var sound_chk: CheckButton
var online: OnlineClient
var online_root: Control
var online_status: Label
var online_url_edit: LineEdit
var online_rating_lbl: Label
var online_tc_box: GridContainer
var online_cancel: Button
var online_lb: RichTextLabel
var online_game_id := ""
var online_ratings := {}
var online_searching := false
var online_token := ""
var level_opt: OptionButton
var my_color := 0            # W / B in net games, 0 for local (hot-seat)
var names := ["White", "Black"]
var base_s := 600
var inc_s := 0
var clock := [600000.0, 600000.0]
var game_active := false
var game_id := 0
var result_code := ""
var snaps: Array = []
var fens: Array = []
var sans: Array = []
var ucis: Array = []
var move_lr: Array = []
var checks: Array = []
var classes: Array = []
var evals: Array = []
var view_ply := 0
var jobs: Array = []
var job_busy := false
var rematch_me := false
var rematch_opp := false
var host_params := {}
var player_name := "Player"

# --- ui
var menu_root: Control
var lobby_root: Control
var game_root: Control
var board_view: BoardView
var eval_bar: EvalBar
var game_box: BoxContainer
var board_col: VBoxContainer
var board_area: HBoxContainer
var side: VBoxContainer
var cards: Array = []        # [top, bottom] card dictionaries
var move_list: RichTextLabel
var info_label: RichTextLabel
var review_label: RichTextLabel
var compact := false
var result_panel: PanelContainer
var result_label: Label
var rematch_btn: Button
var name_edit: LineEdit
var time_opt: OptionButton
var color_opt: OptionButton
var lobby_status: Label
var lobby_ip: LineEdit
var lobby_list: ItemList
var lobby_connect: Button
var lobby_kind := ""
var toast_label: Label
var confirm_dlg: ConfirmationDialog
var confirm_action: Callable
var confirm_cancel: Callable
var sounds := {}
var players: Array = []


func _ready() -> void:
	I18n.install()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		player_name = str(cfg.get_value("main", "name", "Player"))
		online_token = str(cfg.get_value("main", "online_token", ""))
		board_theme = str(cfg.get_value("main", "board_theme", "green"))
		sound_on = bool(cfg.get_value("main", "sound_on", true))
		OnlineClient.saved_url = str(cfg.get_value("main", "server_url", ""))
		I18n.set_language(str(cfg.get_value("main", "lang", I18n.default_language())))
	else:
		I18n.set_language(I18n.default_language())
	theme = Theme.new()
	theme.default_font_size = 18
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_sounds()
	_build_menu()
	_build_lobby()
	_build_online()
	_build_game()
	_build_dialogs()
	online = OnlineClient.new()
	online.token = online_token
	if OnlineClient.saved_url != "":
		online.url = OnlineClient.saved_url
	add_child(online)
	online.message.connect(_on_online_message)
	online.closed.connect(_on_online_closed)
	resized.connect(_relayout)
	get_window().size_changed.connect(_relayout)
	Net.connected.connect(_on_net_connected)
	Net.disconnected.connect(_on_net_disconnected)
	Net.message.connect(_on_net_message)
	Net.hosts_changed.connect(_refresh_lobby_hosts)
	Net.connect_failed.connect(func(r): _toast(tr("Connection failed") + ": " + r))
	_show("menu")
	_relayout()
	AppInfo.mark_ok()


func _process(delta: float) -> void:
	if not game_active or base_s <= 0 or sans.size() < 2:
		return
	var idx := ChessBoard.ci(board.turn)
	clock[idx] -= delta * 1000.0
	if clock[idx] <= 0.0:
		clock[idx] = 0.0
		if mode == "local" or (mode != "online" and board.turn == my_color):
			_timeout(board.turn)
	_update_clocks()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not game_root.visible or not ev.pressed:
		return
	if ev.keycode == KEY_LEFT:
		_goto(view_ply - 1)
	elif ev.keycode == KEY_RIGHT:
		_goto(view_ply + 1)
	elif ev.keycode == KEY_HOME:
		_goto(0)
	elif ev.keycode == KEY_END:
		_goto(sans.size())


# ================================================================ UI helpers

func _flat(color: Color, radius: int = 6, pad: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


func _btn(text: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	var col := GREEN if primary else Color("#3c3a37")
	b.add_theme_stylebox_override("normal", _flat(col))
	b.add_theme_stylebox_override("hover", _flat(col.lightened(0.1)))
	b.add_theme_stylebox_override("pressed", _flat(col.darkened(0.15)))
	b.add_theme_stylebox_override("disabled", _flat(Color("#2b2926")))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#6d6b69"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _show(which: String) -> void:
	menu_root.visible = which == "menu"
	lobby_root.visible = which == "lobby"
	online_root.visible = which == "online"
	game_root.visible = which == "game"


func _toast(text: String) -> void:
	toast_label.text = text
	toast_label.visible = true
	var tw := create_tween()
	toast_label.modulate.a = 1.0
	tw.tween_interval(2.2)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): toast_label.visible = false)


func _confirm(text: String, action: Callable, cancel_action: Callable = Callable()) -> void:
	confirm_dlg.dialog_text = text
	confirm_action = action
	confirm_cancel = cancel_action
	confirm_dlg.popup_centered(Vector2i(420, 160))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("main", "name", player_name)
	cfg.set_value("main", "lang", I18n.language)
	cfg.set_value("main", "online_token", online_token)
	cfg.set_value("main", "board_theme", board_theme)
	cfg.set_value("main", "sound_on", sound_on)
	if online != null:
		cfg.set_value("main", "server_url", online.url)
	cfg.save(SETTINGS)


# ================================================================ menu & lobby

func _build_menu() -> void:
	menu_root = MarginContainer.new()
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side_name in ["left", "right", "top", "bottom"]:
		menu_root.add_theme_constant_override("margin_" + side_name, 16)
	add_child(menu_root)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_root.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(400, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)

	var title := Label.new()
	title.text = "♞  Chess"
	title.add_theme_font_size_override("font_size", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.text = player_name
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.text_changed.connect(func(t): player_name = t if t.strip_edges() != "" else "Player")
	v.add_child(name_edit)

	var look := HBoxContainer.new()
	look.add_theme_constant_override("separation", 10)
	theme_opt = OptionButton.new()
	theme_opt.custom_minimum_size = Vector2(0, 48)
	theme_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var names_t := ["Green board", "Brown board", "Blue board", "Purple board"]
	for tn in names_t:
		theme_opt.add_item(tn)
	theme_opt.select(maxi(BoardView.THEMES.keys().find(board_theme), 0))
	theme_opt.item_selected.connect(func(i):
		board_theme = BoardView.THEMES.keys()[i]
		if board_view != null:
			board_view.set_theme_name(board_theme)
		_save_settings())
	look.add_child(theme_opt)
	sound_chk = CheckButton.new()
	sound_chk.text = "Sound"
	sound_chk.button_pressed = sound_on
	sound_chk.toggled.connect(func(on):
		sound_on = on
		_save_settings())
	look.add_child(sound_chk)
	v.add_child(look)

	time_opt = OptionButton.new()
	time_opt.custom_minimum_size = Vector2(0, 48)
	for tc in TIME_CONTROLS:
		time_opt.add_item(tc[0])
	time_opt.select(4)
	v.add_child(time_opt)

	color_opt = OptionButton.new()
	color_opt.custom_minimum_size = Vector2(0, 48)
	color_opt.add_item("Play as White")
	color_opt.add_item("Play as Black")
	color_opt.add_item("Random side")
	color_opt.select(2)
	v.add_child(color_opt)

	level_opt = OptionButton.new()
	level_opt.custom_minimum_size = Vector2(0, 48)
	for lv in ["Beginner", "Casual", "Strong"]:
		level_opt.add_item(lv)
	level_opt.select(1)
	v.add_child(level_opt)
	v.add_child(_btn("Play online", _open_online, true))
	v.add_child(_btn("Play vs computer", _start_cpu))
	v.add_child(_btn("Play on this device", _start_local))
	v.add_child(_btn("Host LAN game", func(): _open_lobby("host_lan")))
	v.add_child(_btn("Join LAN game", func(): _open_lobby("join_lan")))
	v.add_child(_btn("Host Bluetooth game", func(): _open_lobby("host_bt")))
	v.add_child(_btn("Join Bluetooth game", func(): _open_lobby("join_bt")))
	v.add_child(_btn("English / العربية", _toggle_language))
	v.add_child(_btn("Check for updates", _manual_update))
	var ver := Label.new()
	ver.text = "Build %d" % AppInfo.current_build()
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.modulate = Color(1, 1, 1, 0.45)
	v.add_child(ver)


func _manual_update() -> void:
	Engine.set_meta("manual_update", true)
	get_tree().change_scene_to_file("res://scenes/boot.tscn")


func _toggle_language() -> void:
	I18n.set_language("ar" if I18n.language == "en" else "en")
	_save_settings()
	_refresh_all(false)


func _selected_time() -> Array:
	return TIME_CONTROLS[time_opt.selected]


func _chosen_color() -> int:
	match color_opt.selected:
		0: return W
		1: return B
		_: return W if randi() % 2 == 0 else B


func _build_lobby() -> void:
	lobby_root = CenterContainer.new()
	lobby_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(lobby_root)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _flat(PANEL, 10, 18))
	pc.custom_minimum_size = Vector2(380, 0)
	lobby_root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	lobby_status = Label.new()
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_status.custom_minimum_size = Vector2(340, 0)
	v.add_child(lobby_status)
	lobby_ip = LineEdit.new()
	lobby_ip.placeholder_text = "Host IP address, e.g. 192.168.1.20"
	lobby_ip.custom_minimum_size = Vector2(0, 48)
	v.add_child(lobby_ip)
	lobby_list = ItemList.new()
	lobby_list.custom_minimum_size = Vector2(0, 160)
	lobby_list.item_activated.connect(_on_lobby_item)
	v.add_child(lobby_list)
	lobby_connect = _btn("Connect", _lobby_connect_pressed, true)
	v.add_child(lobby_connect)
	v.add_child(_btn("Back", _close_lobby))
	lobby_root.visible = false


func _open_lobby(kind: String) -> void:
	lobby_kind = kind
	Net.player_name = player_name
	_save_settings()
	lobby_ip.visible = kind == "join_lan"
	lobby_list.visible = kind.begins_with("join")
	lobby_connect.visible = kind == "join_lan"
	lobby_list.clear()
	if kind.ends_with("bt") and OS.get_name() == "Android":
		OS.request_permissions()
	match kind:
		"host_lan":
			var tc := _selected_time()
			host_params = {"color": _chosen_color(), "base": tc[1], "inc": tc[2]}
			var err := Net.host_lan()
			if err != OK:
				_toast(tr("Could not start the server") + " (%s)" % error_string(err))
				return
			var ips := ", ".join(Net.local_ips())
			lobby_status.text = tr("Waiting for an opponent on your network...") + "\n" + tr("Your address") + ": " + ips
		"join_lan":
			lobby_status.text = tr("Pick a game found on your network or type the host address.")
			Net.start_discovery()
			_refresh_lobby_hosts()
		"host_bt":
			var tc2 := _selected_time()
			host_params = {"color": _chosen_color(), "base": tc2[1], "inc": tc2[2]}
			if Net.host_bluetooth() != OK:
				lobby_status.text = tr("Bluetooth needs an Android build with the ChessBluetooth plugin (see README).")
			else:
				lobby_status.text = tr("Waiting for an opponent over Bluetooth... Pair the devices first in system settings.")
		"join_bt":
			if not Net.bluetooth_available():
				lobby_status.text = tr("Bluetooth needs an Android build with the ChessBluetooth plugin (see README).")
			else:
				lobby_status.text = tr("Tap the paired device that is hosting.")
				for dev in Net.bluetooth_paired_devices():
					var parts := String(dev).split("|")
					lobby_list.add_item("%s  (%s)" % [parts[0], parts[1] if parts.size() > 1 else ""])
					lobby_list.set_item_metadata(lobby_list.item_count - 1, parts[1] if parts.size() > 1 else "")
	_show("lobby")
	_refresh_lobby_hosts()


func _close_lobby() -> void:
	Net.stop_discovery()
	Net.close()
	_show("menu")


func _refresh_lobby_hosts() -> void:
	if lobby_kind != "join_lan" or not lobby_root.visible:
		return
	lobby_list.clear()
	if Net.found_hosts.is_empty():
		lobby_list.add_item(tr("Searching..."))
		lobby_list.set_item_disabled(0, true)
		return
	for ip in Net.found_hosts:
		lobby_list.add_item("%s  (%s)" % [Net.found_hosts[ip]["name"], ip])
		lobby_list.set_item_metadata(lobby_list.item_count - 1, ip)


func _on_lobby_item(idx: int) -> void:
	var target := str(lobby_list.get_item_metadata(idx))
	if lobby_kind == "join_lan":
		lobby_ip.text = target
		_lobby_connect_pressed()
	elif lobby_kind == "join_bt":
		lobby_status.text = tr("Connecting...")
		Net.join_bluetooth(target)


func _lobby_connect_pressed() -> void:
	if lobby_kind != "join_lan":
		return
	var err := Net.join_lan(lobby_ip.text)
	if err != OK:
		_toast(tr("Invalid address"))
	else:
		lobby_status.text = tr("Connecting...")


# ================================================================ network flow

func _on_net_connected() -> void:
	Net.stop_discovery()
	if not Net.is_host:
		Net.send({"t": "hello", "name": player_name})
		lobby_status.text = tr("Connected. Waiting for the host to start...")
	else:
		lobby_status.text = tr("Opponent connected.")


func _on_net_disconnected() -> void:
	if game_active:
		_finish("*", tr("Opponent disconnected"))
	elif lobby_root.visible:
		lobby_status.text = tr("Disconnected.")


func _on_net_message(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"hello":
			if Net.is_host:
				_host_start(str(d.get("name", "Guest")), int(host_params["color"]))
		"start":
			var host_color := int(d.get("host_color", W))
			var my := -host_color
			var host_name := str(d.get("name", "Host"))
			var guest_name := str(d.get("guest", player_name))
			names = [host_name if host_color == W else guest_name, host_name if host_color == B else guest_name]
			_start_game("net", my, int(d.get("base", 600)), int(d.get("inc", 0)))
		"move":
			if not game_active:
				return
			var m := board.move_from_uci(str(d.get("uci", "")))
			if m < 0 or board.turn == my_color:
				return
			clock[ChessBoard.ci(board.turn)] = float(d.get("clock", clock[ChessBoard.ci(board.turn)]))
			_apply_move(m, true)
		"resign":
			if game_active:
				_finish("1-0" if my_color == W else "0-1", tr("%s wins by resignation") % names[ChessBoard.ci(my_color)])
		"flag":
			if game_active:
				_finish("1-0" if my_color == W else "0-1", tr("%s wins on time") % names[ChessBoard.ci(my_color)])
		"draw_offer":
			if game_active:
				_confirm(tr("Your opponent offers a draw. Accept?"),
					func():
						Net.send({"t": "draw_accept"})
						_finish("1/2-1/2", tr("Draw agreed")),
					func(): Net.send({"t": "draw_decline"}))
		"draw_accept":
			if game_active:
				_finish("1/2-1/2", tr("Draw agreed"))
		"draw_decline":
			_toast(tr("Draw declined"))
		"rematch":
			rematch_opp = true
			_try_rematch()


var _guest_name := "Guest"


func _host_start(guest_name: String, host_color: int) -> void:
	_guest_name = guest_name
	var base: int = host_params["base"]
	var inc: int = host_params["inc"]
	Net.send({"t": "start", "host_color": host_color, "base": base, "inc": inc,
			"name": player_name, "guest": guest_name})
	names = [player_name if host_color == W else guest_name, player_name if host_color == B else guest_name]
	_start_game("net", host_color, base, inc)


func _try_rematch() -> void:
	if rematch_me and rematch_opp:
		rematch_me = false
		rematch_opp = false
		if Net.is_host:
			var hc := -int(host_params.get("color", W))
			host_params["color"] = hc
			_host_start(_guest_name, hc)
	elif rematch_opp:
		_toast(tr("Your opponent wants a rematch"))


# ================================================================ game screen

func _make_card() -> Dictionary:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _flat(Color("#302e2b"), 6, 4))
	var h := HBoxContainer.new()
	pc.add_child(h)
	var nbox := VBoxContainer.new()
	nbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nbox.add_theme_constant_override("separation", 0)
	h.add_child(nbox)
	var nm := Label.new()
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_theme_font_size_override("font_size", 24)
	nm.clip_text = true
	nbox.add_child(nm)
	var capbox := HBoxContainer.new()
	capbox.add_theme_constant_override("separation", -6)
	capbox.custom_minimum_size = Vector2(0, 22)
	nbox.add_child(capbox)
	var capn := Label.new()
	capn.add_theme_font_size_override("font_size", 16)
	capn.add_theme_color_override("font_color", Color("#a7a6a2"))
	capbox.add_child(capn)
	var cp := PanelContainer.new()
	cp.custom_minimum_size = Vector2(130, 0)
	h.add_child(cp)
	var ck := Label.new()
	ck.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ck.add_theme_font_size_override("font_size", 30)
	cp.add_child(ck)
	return {"panel": pc, "name": nm, "clock": ck, "clock_panel": cp, "cap": capbox, "capn": capn}


func _build_game() -> void:
	game_root = MarginContainer.new()
	game_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	game_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side_name in ["left", "right", "top", "bottom"]:
		game_root.add_theme_constant_override("margin_" + side_name, 8)
	add_child(game_root)

	game_box = BoxContainer.new()
	game_box.add_theme_constant_override("separation", 20)
	game_root.add_child(game_box)

	board_col = VBoxContainer.new()
	board_col.add_theme_constant_override("separation", 10)
	game_box.add_child(board_col)
	cards = [_make_card(), _make_card()]
	board_col.add_child(cards[0]["panel"])
	board_area = HBoxContainer.new()
	board_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.add_theme_constant_override("separation", 8)
	board_col.add_child(board_area)
	eval_bar = EvalBar.new()
	eval_bar.size_flags_vertical = Control.SIZE_FILL
	board_area.add_child(eval_bar)
	var ar := AspectRatioContainer.new()
	ar.ratio = 1.0
	ar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.add_child(ar)
	board_view = BoardView.new()
	board_view.set_theme_name(board_theme)
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_view.can_pick = _can_pick
	board_view.legal_from = _legal_from
	board_view.move_requested.connect(_on_move_requested)
	ar.add_child(board_view)
	board_col.add_child(cards[1]["panel"])

	side = VBoxContainer.new()
	side.add_theme_constant_override("separation", 14)
	game_box.add_child(side)
	move_list = RichTextLabel.new()
	move_list.bbcode_enabled = true
	move_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	move_list.custom_minimum_size = Vector2(0, 100)
	move_list.meta_underlined = false
	move_list.add_theme_stylebox_override("normal", _flat(PANEL, 10, 16))
	move_list.meta_clicked.connect(func(meta): _goto(int(str(meta))))
	move_list.layout_direction = Control.LAYOUT_DIRECTION_LTR
	move_list.text_direction = Control.TEXT_DIRECTION_LTR
	move_list.add_theme_font_size_override("normal_font_size", 22)
	move_list.add_theme_font_size_override("bold_font_size", 22)
	side.add_child(move_list)
	review_label = RichTextLabel.new()
	review_label.bbcode_enabled = true
	review_label.fit_content = true
	review_label.scroll_active = false
	review_label.visible = false
	review_label.add_theme_stylebox_override("normal", _flat(PANEL, 6, 10))
	review_label.add_theme_font_size_override("normal_font_size", 20)
	review_label.add_theme_font_size_override("bold_font_size", 20)
	side.add_child(review_label)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.scroll_active = false
	info_label.custom_minimum_size = Vector2(0, 84)
	info_label.add_theme_font_size_override("normal_font_size", 24)
	info_label.add_theme_font_size_override("bold_font_size", 24)
	info_label.add_theme_stylebox_override("normal", _flat(PANEL, 10, 16))
	side.add_child(info_label)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	side.add_child(nav)
	for spec in [["⏮", 0], ["◀", -1], ["▶", 1], ["⏭", 9999]]:
		var b := _btn(spec[0], Callable())
		b.custom_minimum_size.y = 56
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var step: int = spec[1]
		b.pressed.connect(func():
			if step == 0: _goto(0)
			elif step == 9999: _goto(sans.size())
			else: _goto(view_ply + step))
		nav.add_child(b)

	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	side.add_child(acts)
	var flip_btn := _btn("Flip", func(): board_view.flipped = not board_view.flipped; _refresh_all(false))
	var draw_btn := _btn("Draw", _on_draw_pressed)
	var res_btn := _btn("Resign", _on_resign_pressed)
	var menu_btn := _btn("Menu", _on_menu_pressed)
	for b in [flip_btn, draw_btn, res_btn, menu_btn]:
		b.custom_minimum_size.y = 56
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(b)

	# result overlay
	result_panel = PanelContainer.new()
	result_panel.add_theme_stylebox_override("panel", _flat(Color("#262522ee"), 12, 20))
	result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	result_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	result_panel.add_child(rv)
	result_label = Label.new()
	result_label.add_theme_font_size_override("font_size", 26)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.custom_minimum_size = Vector2(320, 0)
	rv.add_child(result_label)
	rematch_btn = _btn("Rematch", _on_rematch_pressed, true)
	rv.add_child(rematch_btn)
	rv.add_child(_btn("Copy PGN", func(): DisplayServer.clipboard_set(_pgn()); _toast(tr("PGN copied"))))
	rv.add_child(_btn("Review game", func(): result_panel.hide()))
	rv.add_child(_btn("Menu", _on_menu_pressed))
	result_panel.hide()
	add_child(result_panel)

	toast_label = Label.new()
	toast_label.add_theme_stylebox_override("normal", _flat(Color("#000000cc"), 8, 12))
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_label.offset_top = -90
	toast_label.visible = false
	add_child(toast_label)
	game_root.visible = false


func _build_dialogs() -> void:
	confirm_dlg = ConfirmationDialog.new()
	confirm_dlg.confirmed.connect(func():
		if confirm_action.is_valid():
			confirm_action.call())
	confirm_dlg.canceled.connect(func():
		if confirm_cancel.is_valid():
			confirm_cancel.call())
	add_child(confirm_dlg)


func _is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.get_environment("FORCE_MOBILE") != ""


func _set_margins(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.add_theme_constant_override("margin_left", int(l))
	c.add_theme_constant_override("margin_top", int(t))
	c.add_theme_constant_override("margin_right", int(r))
	c.add_theme_constant_override("margin_bottom", int(b))


func _relayout() -> void:
	if game_box == null:
		return
	var win := get_window()
	var px := Vector2(win.size)
	var mobile := _is_mobile()
	var sc := clampf(minf(px.x, px.y) / (480.0 if mobile else 700.0), 1.0, 4.0)
	if absf(win.content_scale_factor - sc) > 0.02:
		win.content_scale_factor = sc
	var lsz := px / sc                      # logical size after scaling
	var top := 0.0
	var bottom := 0.0
	if mobile:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0:
			top = maxf(float(safe.position.y), 0.0)
			bottom = maxf(px.y - float(safe.position.y + safe.size.y), 0.0)
		top = maxf(top / sc, 16.0)
		bottom = maxf(bottom / sc, 16.0)
	else:
		top = 8.0
		bottom = 8.0
	var m := 14.0
	_set_margins(game_root, m, top, m, bottom)
	_set_margins(menu_root, 16.0, top + 8.0, 16.0, bottom + 8.0)
	var portrait := lsz.y > lsz.x * 1.05
	var want_compact := portrait or lsz.y < 820.0
	if want_compact != compact:
		compact = want_compact
		if not classes.is_empty():
			_refresh_review()
	game_box.vertical = portrait
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.size_flags_vertical = Control.SIZE_FILL
	if portrait:
		var avail := lsz.x - 2.0 * m - 20.0
		board_area.custom_minimum_size = Vector2(0, avail)
		board_col.custom_minimum_size = Vector2.ZERO
		board_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		side.custom_minimum_size = Vector2.ZERO
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		var bs := maxf(lsz.y - top - bottom - 2.0 * 78.0 - 12.0, 200.0)
		board_area.custom_minimum_size = Vector2(bs + 20.0, bs)
		board_col.custom_minimum_size = Vector2(bs + 20.0, 0)
		board_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		board_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.custom_minimum_size = Vector2(360, 0)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# ================================================================ starting games

func _start_local() -> void:
	player_name = name_edit.text if name_edit.text.strip_edges() != "" else "Player"
	_save_settings()
	names = [tr("White"), tr("Black")]
	var tc := _selected_time()
	_start_game("local", 0, tc[1], tc[2])


func _start_cpu() -> void:
	player_name = name_edit.text if name_edit.text.strip_edges() != "" else "Player"
	_save_settings()
	cpu_level = level_opt.selected
	var color := _chosen_color()
	var lname: String = tr(["Beginner", "Casual", "Strong"][cpu_level])
	var comp := "%s (%s)" % [tr("Computer"), lname]
	names = [player_name, comp] if color == W else [comp, player_name]
	var tc := _selected_time()
	_start_game("cpu", color, tc[1], tc[2])


func _cpu_turn() -> bool:
	return mode == "cpu" and game_active and board.turn != my_color


func _maybe_cpu_move() -> void:
	if not _cpu_turn() or view_ply != sans.size():
		return
	var fen := board.to_fen()
	var gid := game_id
	var ply := sans.size()
	var lvl := cpu_level
	WorkerThreadPool.add_task(func():
		var a := Analyzer.new()
		var m := a.pick_move(fen, lvl)
		_on_cpu_done.call_deferred(gid, ply, m))


func _on_cpu_done(gid: int, ply: int, m: int) -> void:
	await get_tree().create_timer(0.35).timeout
	if gid != game_id or not _cpu_turn() or sans.size() != ply or m < 0:
		return
	_apply_move(m, false)


func _start_game(new_mode: String, color: int, base: int, inc: int) -> void:
	mode = new_mode
	my_color = color
	base_s = base
	inc_s = inc
	game_id += 1
	jobs.clear()
	board = ChessBoard.new()
	snaps = [board.sq.duplicate()]
	fens = [board.to_fen()]
	sans = []
	ucis = []
	move_lr = []
	checks = []
	classes = []
	evals = [0]
	view_ply = 0
	clock = [base * 1000.0, base * 1000.0]
	game_active = true
	result_code = ""
	rematch_me = false
	rematch_opp = false
	result_panel.hide()
	board_view.flipped = (color == B)
	rematch_btn.disabled = false
	_show("game")
	_relayout()
	_refresh_all(false)
	_sfx("notify")
	_maybe_cpu_move()


func _can_pick(s: int) -> bool:
	if not game_active or view_ply != sans.size():
		return false
	if mode != "local" and board.turn != my_color:
		return false
	var p := board.sq[s]
	return p != 0 and (p > 0) == (board.turn > 0)


func _legal_from(s: int) -> PackedInt32Array:
	var res := PackedInt32Array()
	for m in board.legal_moves():
		if (m & 63) == s:
			res.append(m)
	return res


func _on_move_requested(from: int, to: int, promo: int) -> void:
	if not game_active:
		return
	var m := ChessBoard.make_move_int(from, to, promo)
	for lm in board.legal_moves():
		if lm == m:
			_apply_move(m, false)
			return


func _apply_move(m: int, remote: bool) -> void:
	var mover := board.turn
	var fen_before := board.to_fen()
	var info := board.play(m)
	sans.append(info["san"])
	ucis.append(info["uci"])
	snaps.append(board.sq.duplicate())
	fens.append(board.to_fen())
	move_lr.append(Vector2i(info["from"], info["to"]))
	checks.append(info["check"])
	classes.append({})
	evals.append(evals[evals.size() - 1])
	if not remote and base_s > 0 and sans.size() > 2:
		clock[ChessBoard.ci(mover)] += inc_s * 1000.0
	if mode == "net" and not remote:
		Net.send({"t": "move", "uci": info["uci"], "clock": clock[ChessBoard.ci(mover)]})
	elif mode == "online" and not remote:
		online.send({"t": "move", "uci": info["uci"]})
	view_ply = sans.size()
	_enqueue_job(fen_before, info["uci"], sans.size())
	var reason := board.result_reason()
	if reason == "":
		_sfx("check" if info["check"] else ("capture" if info["capture"] else ("castle" if info["castle"] else "move")))
	_refresh_all(true)
	if reason != "" and mode != "online":
		_end_by_rules(reason)
	elif reason == "":
		_maybe_cpu_move()


func _end_by_rules(reason: String) -> void:
	match reason:
		"checkmate":
			var white_wins := board.turn == B
			_finish("1-0" if white_wins else "0-1", tr("Checkmate! %s wins") % names[0 if white_wins else 1])
		"stalemate":
			_finish("1/2-1/2", tr("Stalemate - draw"))
		"insufficient":
			_finish("1/2-1/2", tr("Draw by insufficient material"))
		"fifty":
			_finish("1/2-1/2", tr("Draw by the 50-move rule"))
		"repetition":
			_finish("1/2-1/2", tr("Draw by threefold repetition"))


func _finish(code: String, headline: String) -> void:
	if not game_active:
		return
	game_active = false
	result_code = code
	result_label.text = headline
	result_panel.show()
	rematch_btn.disabled = mode == "net" and Net.mode == Net.Mode.NONE
	rematch_btn.text = tr("New game") if mode == "online" else tr("Rematch")
	board_view.clear_selection()
	board_view.interactive = false
	_sfx("end")
	_refresh_all(false)


func _timeout(loser: int) -> void:
	var white_wins := loser == B
	_finish("1-0" if white_wins else "0-1", tr("%s wins on time") % names[0 if white_wins else 1])
	if mode == "net":
		Net.send({"t": "flag"})


func _on_resign_pressed() -> void:
	if not game_active:
		return
	if mode == "online":
		_confirm(tr("Do you want to resign?"), func(): online.send({"t": "resign"}))
		return
	_confirm(tr("Do you want to resign?"), func():
		var loser: int = board.turn if mode == "local" else my_color
		var white_wins := loser == B
		_finish("1-0" if white_wins else "0-1", tr("%s wins by resignation") % names[0 if white_wins else 1])
		if mode == "net":
			Net.send({"t": "resign"}))


func _on_draw_pressed() -> void:
	if not game_active:
		return
	if mode == "local":
		_confirm(tr("Agree to a draw?"), func(): _finish("1/2-1/2", tr("Draw agreed")))
	elif mode == "online":
		online.send({"t": "draw", "kind": "offer"})
		_toast(tr("Draw offer sent"))
	elif mode == "cpu":
		var cp_white: int = evals[evals.size() - 1]
		var comp_cp := -cp_white if my_color == W else cp_white   # computer's view
		if comp_cp <= 30 and sans.size() >= 20:
			_finish("1/2-1/2", tr("Draw agreed"))
		else:
			_toast(tr("Computer declined the draw"))
	else:
		Net.send({"t": "draw_offer"})
		_toast(tr("Draw offer sent"))


func _on_rematch_pressed() -> void:
	if mode == "online":
		result_panel.hide()
		_show("online")
		return
	if mode == "local":
		var tc := [base_s, inc_s]
		_start_game("local", 0, tc[0], tc[1])
	elif mode == "cpu":
		var nc := -my_color
		names = [names[1], names[0]]
		_start_game("cpu", nc, base_s, inc_s)
	else:
		rematch_me = true
		Net.send({"t": "rematch"})
		_toast(tr("Rematch requested"))
		_try_rematch()


func _on_menu_pressed() -> void:
	if game_active:
		_confirm(tr("Leave the game? It counts as a loss in online games."), _leave)
	else:
		_leave()


func _leave() -> void:
	if mode == "online":
		if game_active:
			online.send({"t": "resign"})
		online.close_connection()
		online_searching = false
	game_active = false
	game_id += 1
	jobs.clear()
	Net.stop_discovery()
	Net.close()
	result_panel.hide()
	_show("menu")


# ================================================================ online play

const ONLINE_TCS := [[60, 0, "1 + 0"], [120, 1, "2 + 1"], [180, 0, "3 + 0"], [300, 0, "5 + 0"], [600, 0, "10 + 0"], [900, 10, "15 + 10"]]


func _build_online() -> void:
	online_root = MarginContainer.new()
	online_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side_name in ["left", "right", "top", "bottom"]:
		online_root.add_theme_constant_override("margin_" + side_name, 16)
	add_child(online_root)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	online_root.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(400, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var title := Label.new()
	title.text = "Play online"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	online_status = Label.new()
	online_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(online_status)
	online_rating_lbl = Label.new()
	online_rating_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	online_rating_lbl.add_theme_font_size_override("font_size", 22)
	v.add_child(online_rating_lbl)
	online_tc_box = GridContainer.new()
	online_tc_box.columns = 2
	online_tc_box.add_theme_constant_override("h_separation", 10)
	online_tc_box.add_theme_constant_override("v_separation", 10)
	for tc in ONLINE_TCS:
		var b := _btn(tc[2], func(): _online_queue(tc[0], tc[1]), true)
		b.custom_minimum_size = Vector2(190, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		online_tc_box.add_child(b)
	v.add_child(online_tc_box)
	online_cancel = _btn("Cancel search", func():
		online.send({"t": "cancel"}))
	online_cancel.visible = false
	v.add_child(online_cancel)
	v.add_child(_btn("Leaderboard", func(): online.send({"t": "leaderboard", "cat": "blitz"})))
	online_lb = RichTextLabel.new()
	online_lb.bbcode_enabled = true
	online_lb.fit_content = true
	online_lb.scroll_active = false
	online_lb.visible = false
	v.add_child(online_lb)
	online_url_edit = LineEdit.new()
	online_url_edit.placeholder_text = "Server address"
	online_url_edit.custom_minimum_size = Vector2(0, 44)
	online_url_edit.text_submitted.connect(func(t): _online_set_url(t))
	online_url_edit.focus_exited.connect(func(): _online_set_url(online_url_edit.text))
	v.add_child(online_url_edit)
	v.add_child(_btn("Back", func():
		online.close_connection()
		online_searching = false
		_show("menu")))


func _online_set_url(t: String) -> void:
	t = t.strip_edges()
	if t == "" or t == online.url:
		return
	online.url = t
	_save_settings()
	online.close_connection()
	_online_connect()


func _open_online() -> void:
	online_url_edit.text = online.url
	online_lb.visible = false
	_show("online")
	_online_connect()
	_relayout()


func _online_connect() -> void:
	online.wanted_name = player_name
	online.token = online_token
	online.auto_reconnect = true
	online_status.text = tr("Connecting...")
	online_tc_box.modulate.a = 0.4
	online.open_connection()


func _online_queue(base: int, inc: int) -> void:
	if not online.is_open():
		_toast(tr("Connection failed"))
		return
	online_searching = true
	online.send({"t": "queue", "base": base, "inc": inc})


func _online_refresh_ratings() -> void:
	var parts: Array = []
	for cat in ["bullet", "blitz", "rapid"]:
		if online_ratings.has(cat):
			var r: Dictionary = online_ratings[cat]
			parts.append("%s %d%s" % [tr(String(cat).capitalize()), int(r["r"]), "?" if r.get("prov", false) else ""])
	online_rating_lbl.text = "   ".join(parts)


func _on_online_closed() -> void:
	online_tc_box.modulate.a = 0.4
	online_searching = false
	online_cancel.visible = false
	if game_active and mode == "online":
		_toast(tr("Disconnected."))
	else:
		online_status.text = tr("Connection failed")


func _online_name(n: String, r: int, prov: bool) -> String:
	return "%s (%d%s)" % [n, r, "?" if prov else ""]


func _online_sync(d: Dictionary) -> void:
	var moves: Array = d["moves"] if d.get("moves") is Array else []
	var cur := (online_game_id == str(d["id"]) and mode == "online" and game_active)
	if not cur:
		online_game_id = str(d["id"])
		var color: int = int(d["color"])
		names = [_online_name(d["white"], int(d["wr"]), d["wprov"]), _online_name(d["black"], int(d["br"]), d["bprov"])]
		_start_game("online", W if color > 0 else B, int(d["base"]), int(d["inc"]))
	for u in moves.slice(sans.size()):
		_online_play_uci(str(u))
	clock = [float(d["wms"]), float(d["bms"])]
	_update_clocks()


func _online_play_uci(u: String) -> bool:
	for m in board.legal_moves():
		if board.uci(m) == u:
			_apply_move(m, true)
			return true
	return false


func _on_online_message(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"welcome":
			online_token = str(d["token"])
			player_name = str(d["name"])
			if name_edit != null:
				name_edit.text = player_name
			_save_settings()
			online_ratings = d["ratings"]
			_online_refresh_ratings()
			online_status.text = tr("Connected as %s") % player_name
			online_tc_box.modulate.a = 1.0
		"queued":
			online_searching = true
			online_status.text = tr("Searching...")
			online_cancel.visible = true
			online_tc_box.modulate.a = 0.4
		"unqueued":
			online_searching = false
			online_cancel.visible = false
			online_status.text = tr("Connected as %s") % player_name
			online_tc_box.modulate.a = 1.0
		"game":
			online_searching = false
			online_cancel.visible = false
			_online_sync(d)
		"move":
			if mode == "online" and game_active:
				if int(d["ply"]) > sans.size():
					_online_play_uci(str(d["uci"]))
				clock = [float(d["wms"]), float(d["bms"])]
				_update_clocks()
		"end":
			if mode != "online" or not game_active:
				return
			clock = [float(d["wms"]), float(d["bms"])]
			_online_end(d)
		"draw_offer":
			if game_active and mode == "online":
				_confirm(tr("Your opponent offers a draw. Accept?"),
					func(): online.send({"t": "draw", "kind": "accept"}),
					func(): online.send({"t": "draw", "kind": "decline"}))
		"draw_declined":
			_toast(tr("Draw declined"))
		"opp_left":
			_toast(tr("Opponent disconnected"))
		"opp_back":
			_toast(tr("Opponent connected."))
		"leaderboard":
			var t := "[center][b]%s[/b][/center]\n" % tr("Blitz")
			var i := 1
			for row in d["rows"]:
				t += "%d. %s  [b]%d[/b]\n" % [i, row["name"], int(row["r"])]
				i += 1
			if d["rows"].is_empty():
				t += "-"
			online_lb.text = t
			online_lb.visible = true
		"error":
			_toast(str(d.get("msg", "")))


func _online_end(d: Dictionary) -> void:
	var result := str(d["result"])
	var reason := str(d["reason"])
	var headline := ""
	var white_name: String = names[0]
	var black_name: String = names[1]
	match reason:
		"aborted":
			headline = tr("Game aborted")
		"checkmate":
			headline = tr("Checkmate! %s wins") % (white_name if result == "1-0" else black_name)
		"timeout":
			headline = tr("%s wins on time") % (white_name if result == "1-0" else black_name)
		"resignation":
			headline = tr("%s wins by resignation") % (white_name if result == "1-0" else black_name)
		"abandoned":
			headline = tr("Opponent disconnected")
		"stalemate":
			headline = tr("Stalemate - draw")
		"insufficient material", "timeout vs insufficient material":
			headline = tr("Draw by insufficient material")
		"fifty-move rule":
			headline = tr("Draw by the 50-move rule")
		"repetition":
			headline = tr("Draw by threefold repetition")
		_:
			headline = tr("Draw agreed")
	if d.has("wdelta"):
		var mine: int = int(d["wdelta"]) if my_color == W else int(d["bdelta"])
		var now_r: int = int(d["wr"]) if my_color == W else int(d["br"])
		headline += "\n%d (%s%d)" % [now_r, "+" if mine >= 0 else "", mine]
	_finish(result, headline)
	online.send({"t": "ping"})


# ================================================================ analysis queue

func _enqueue_job(fen: String, uci: String, ply: int) -> void:
	jobs.append({"gid": game_id, "fen": fen, "uci": uci, "ply": ply})
	_run_jobs()


func _run_jobs() -> void:
	if job_busy or jobs.is_empty():
		return
	var j: Dictionary = jobs.pop_front()
	if j["gid"] != game_id:
		_run_jobs()
		return
	job_busy = true
	var ply: int = j["ply"]
	var prev_cls := ""
	if ply >= 2 and classes[ply - 2].has("cls"):
		prev_cls = classes[ply - 2]["cls"]
	var sans_copy: Array = sans.slice(0, ply)
	var fen: String = j["fen"]
	var uci: String = j["uci"]
	var gid: int = j["gid"]
	WorkerThreadPool.add_task(func():
		var a := Analyzer.new()
		var r := a.classify(fen, uci, prev_cls, sans_copy)
		_on_job_done.call_deferred(gid, ply, r))


func _on_job_done(gid: int, ply: int, r: Dictionary) -> void:
	job_busy = false
	if gid == game_id and ply - 1 < classes.size():
		classes[ply - 1] = r
		evals[ply] = r["cp"]
		_refresh_all(false)
	_run_jobs()


# ================================================================ refresh

func _goto(ply: int) -> void:
	view_ply = clampi(ply, 0, sans.size())
	_refresh_all(false)


func _king_square(snap: PackedInt32Array, color: int) -> int:
	for s in 64:
		if snap[s] == ChessBoard.KING * color:
			return s
	return -1


func _refresh_all(animate: bool) -> void:
	if snaps.is_empty():
		return
	var snap: PackedInt32Array = snaps[view_ply]
	var lf := -1
	var lt := -1
	var chk := -1
	if view_ply > 0:
		lf = move_lr[view_ply - 1].x
		lt = move_lr[view_ply - 1].y
		if checks[view_ply - 1]:
			chk = _king_square(snap, W if view_ply % 2 == 0 else B)
	board_view.set_state(snap, lf, lt, chk, animate and view_ply == sans.size())
	board_view.interactive = game_active and view_ply == sans.size() and (mode == "local" or board.turn == my_color)
	if view_ply > 0 and classes[view_ply - 1].has("cls"):
		board_view.set_badge(classes[view_ply - 1]["cls"], lt)
	else:
		board_view.clear_badge()
	var cp: int = evals[view_ply]
	eval_bar.set_eval(cp, _eval_label(cp), board_view.flipped)
	_refresh_cards()
	_refresh_move_list()
	_refresh_review()
	_refresh_info()


const REVIEW_ORDER := ["brilliant", "great", "best", "excellent", "good", "book",
	"inaccuracy", "mistake", "miss", "blunder"]


func _refresh_review() -> void:
	var counts := [{}, {}]
	var loss_sum := [0.0, 0.0]
	var n := [0, 0]
	for i in classes.size():
		var c: Dictionary = classes[i]
		if not c.has("cls"):
			continue
		var si := i % 2
		counts[si][c["cls"]] = int(counts[si].get(c["cls"], 0)) + 1
		loss_sum[si] += float(c["loss"])
		n[si] += 1
	if n[0] + n[1] == 0 or game_active:
		review_label.visible = false
		return
	review_label.visible = true
	var acc := []
	for si in 2:
		if n[si] == 0:
			acc.append("--")
		else:
			var avg: float = loss_sum[si] / n[si] * 100.0
			acc.append("%d%%" % int(round(clampf(103.1668 * exp(-0.04354 * avg) - 3.1669, 0.0, 100.0))))
	if compact:
		var lines := ""
		for si in 2:
			lines += "[b]%s[/b]  %s   " % [names[si], acc[si]]
			for cls in REVIEW_ORDER:
				var k := int(counts[si].get(cls, 0))
				if k > 0:
					var cs: Array = BoardView.CLS_STYLE[cls]
					lines += "%s%d " % [_badge_img(cls, 16), k]
			lines += "\n"
		review_label.text = lines.strip_edges()
		return
	var t := "[table=3]"
	t += "[cell] [/cell][cell][center][b]%s[/b][/center][/cell][cell][center][b]%s[/b][/center][/cell]" % [names[0], names[1]]
	t += "[cell]%s[/cell][cell][center][b]%s[/b][/center][/cell][cell][center][b]%s[/b][/center][/cell]" % [tr("Accuracy"), acc[0], acc[1]]
	for cls in REVIEW_ORDER:
		var a := int(counts[0].get(cls, 0))
		var b2 := int(counts[1].get(cls, 0))
		if a + b2 == 0:
			continue
		var st: Array = BoardView.CLS_STYLE[cls]
		t += "[cell]%s %s[/cell][cell][center]%d[/center][/cell][cell][center]%d[/center][/cell]" % [_badge_img(cls, 18), tr(String(cls).capitalize()), a, b2]
	t += "[/table]"
	review_label.text = t


func _eval_label(cp: int) -> String:
	if view_ply == 0:
		return "0.0"
	return Analyzer.eval_text(cp)


func _refresh_cards() -> void:
	var bottom_color := B if board_view.flipped else W
	for i in 2:
		var color := -bottom_color if i == 0 else bottom_color
		var idx := ChessBoard.ci(color)
		cards[i]["name"].text = ("○ " if color == W else "● ") + str(names[idx])
		cards[i]["color"] = color
	_update_clocks()


func _fmt_clock(ms: float) -> String:
	if base_s <= 0:
		return "--:--"
	var t := maxf(ms, 0.0) / 1000.0
	if t < 10.0:
		return "0:%04.1f" % t
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _update_clocks() -> void:
	for i in 2:
		var card: Dictionary = cards[i]
		if not card.has("color"):
			continue
		var color: int = card["color"]
		var running: bool = game_active and board.turn == color and sans.size() >= 2 and base_s > 0
		card["clock"].text = _fmt_clock(clock[ChessBoard.ci(color)])
		var cp: PanelContainer = card["clock_panel"]
		cp.add_theme_stylebox_override("panel", _flat(Color("#ffffff") if running else Color("#1f1e1b"), 4, 6))
		card["clock"].add_theme_color_override("font_color", Color("#262522") if running else Color("#c3c2c1"))


const PIECE_PTS := {"p": 1, "n": 3, "b": 3, "r": 5, "q": 9}
const START_COUNT := {"p": 8, "n": 2, "b": 2, "r": 2, "q": 1}


func _update_captured() -> void:
	if fens.is_empty():
		return
	var fen: String = fens[clampi(view_ply, 0, fens.size() - 1)]
	var counts := {}
	for ch in fen.split(" ")[0]:
		if ch != "/" and not ch.is_valid_int():
			counts[ch] = int(counts.get(ch, 0)) + 1
	var pts := {W: 0, B: 0}   # points captured BY this colour
	var lost := {W: [], B: []}  # piece letters lost BY each colour (captured by the other)
	for pc in "pnbrq":
		var w_have := int(counts.get(pc.to_upper(), 0))
		var b_have := int(counts.get(pc, 0))
		for _i in maxi(int(START_COUNT[pc]) - w_have, 0):
			lost[W].append(pc)
			pts[B] += int(PIECE_PTS[pc])
		for _i in maxi(int(START_COUNT[pc]) - b_have, 0):
			lost[B].append(pc)
			pts[W] += int(PIECE_PTS[pc])
	for i in 2:
		var card: Dictionary = cards[i]
		if not card.has("color"):
			continue
		var color: int = card["color"]
		var capbox: HBoxContainer = card["cap"]
		for ch in capbox.get_children():
			if ch != card["capn"]:
				capbox.remove_child(ch)
				ch.queue_free()
		var opp := -color
		# pieces this colour has captured = pieces the opponent lost
		var prefix := "b" if color == W else "w"
		for pc in lost[opp]:
			var path := "res://assets/pieces/%s%s.png" % [prefix, pc]
			if ResourceLoader.exists(path):
				var tr_ := TextureRect.new()
				tr_.texture = load(path)
				tr_.custom_minimum_size = Vector2(22, 22)
				tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				capbox.add_child(tr_)
				capbox.move_child(tr_, capbox.get_child_count() - 2 if capbox.get_child_count() > 1 else 0)
		var diff := int(pts[color]) - int(pts[opp])
		card["capn"].text = ("  +%d" % diff) if diff > 0 else ""


func _refresh_move_list() -> void:
	_update_captured()
	var t := ""
	for i in sans.size():
		if i % 2 == 0:
			t += "[color=#8b8987]%d.[/color] " % (i / 2 + 1)
		var mark := ""
		if classes[i].has("cls") and BoardView.CLS_STYLE.has(classes[i]["cls"]):
			var st: Array = BoardView.CLS_STYLE[classes[i]["cls"]]
			mark = " " + _badge_img(classes[i]["cls"], 16)
		var label := "%s%s" % [sans[i], mark]
		if i + 1 == view_ply:
			t += "[bgcolor=#4b4845][url=%d] %s [/url][/bgcolor]" % [i + 1, label]
		else:
			t += "[url=%d]%s[/url]" % [i + 1, label]
		t += "   " if i % 2 == 0 else "\n"
	move_list.text = t
	move_list.scroll_to_line.call_deferred(maxi(move_list.get_line_count() - 1, 0))


func _refresh_info() -> void:
	var t := ""
	if view_ply == 0:
		t = tr("Tap or drag a piece to move. Use the arrows to review the game.")
	else:
		var c: Dictionary = classes[view_ply - 1]
		if c.has("cls"):
			var cls: String = c["cls"]
			var st: Array = BoardView.CLS_STYLE[cls]
			t = "%s [color=%s][b]%s[/b][/color] %s" % [_badge_img(cls, 22), st[1], sans[view_ply - 1], tr(_cls_text(cls))]
			if cls in ["inaccuracy", "mistake", "miss", "blunder"] and str(c["best_san"]) != "":
				t += "\n[color=#a7a6a2]" + tr("Best was") + " [b]" + str(c["best_san"]) + "[/b][/color]"
		else:
			t = "[color=#a7a6a2]" + tr("Analyzing...") + "[/color]"
	info_label.text = t


func _badge_img(cls: String, px: int) -> String:
	var path := "res://assets/badges/%s.png" % cls
	if not ResourceLoader.exists(path):
		var st: Array = BoardView.CLS_STYLE[cls]
		return "[color=%s]%s[/color]" % [st[1], st[0]]
	return "[img=%dx%d]%s[/img]" % [px, px, path]


func _cls_text(cls: String) -> String:
	match cls:
		"brilliant": return "is brilliant"
		"great": return "is a great move"
		"best": return "is the best move"
		"excellent": return "is excellent"
		"good": return "is good"
		"book": return "is a book move"
		"inaccuracy": return "is an inaccuracy"
		"mistake": return "is a mistake"
		"miss": return "is a miss"
		"blunder": return "is a blunder"
	return ""


# ================================================================ PGN & sound

func _pgn() -> String:
	var res := result_code if result_code != "" else "*"
	var s := '[Event "Casual game"]\n[Site "dtdgy chess"]\n[Date "%s"]\n[White "%s"]\n[Black "%s"]\n[Result "%s"]\n\n' % [
		Time.get_date_string_from_system().replace("-", "."), names[0], names[1], res]
	for i in sans.size():
		if i % 2 == 0:
			s += "%d. " % (i / 2 + 1)
		s += sans[i] + " "
	return s + res


func _synth(freq: float, dur: float, noise: float, decay: float, vol: float = 0.8) -> AudioStreamWAV:
	var rate := 44100
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * decay)
		var v := (sin(TAU * freq * t) * (1.0 - noise) + randf_range(-1.0, 1.0) * noise) * env * vol
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _build_sounds() -> void:
	sounds = {
		"move": _synth(170.0, 0.09, 0.45, 42.0),
		"capture": _synth(120.0, 0.16, 0.65, 26.0, 1.0),
		"castle": _synth(150.0, 0.14, 0.5, 30.0),
		"check": _synth(640.0, 0.28, 0.1, 10.0, 0.6),
		"end": _synth(330.0, 0.6, 0.0, 4.0, 0.6),
		"notify": _synth(880.0, 0.12, 0.0, 22.0, 0.4),
	}
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func _sfx(sfx_name: String) -> void:
	if not sound_on or not sounds.has(sfx_name):
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[sfx_name]
			p.play()
			return
