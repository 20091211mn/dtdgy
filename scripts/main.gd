extends Control
## Main scene: menu, lobby (LAN / Bluetooth), the game screen with clocks, move
## list, evaluation bar and chess.com-style move classification marks.

const W := ChessBoard.WHITE
const B := ChessBoard.BLACK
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
var board_theme := "royal"
const COUNTRIES := ["ly","sa","eg","ae","iq","sy","jo","ps","lb","kw","qa","bh","om","ye","sd","tn","dz","ma","tr","us","gb","fr","de","es","it","br","in","pk"]
const COUNTRY_NAMES := {"ly":"Libya","sa":"Saudi Arabia","eg":"Egypt","ae":"UAE","iq":"Iraq","sy":"Syria","jo":"Jordan","ps":"Palestine","lb":"Lebanon","kw":"Kuwait","qa":"Qatar","bh":"Bahrain","om":"Oman","ye":"Yemen","sd":"Sudan","tn":"Tunisia","dz":"Algeria","ma":"Morocco","tr":"Turkey","us":"United States","gb":"United Kingdom","fr":"France","de":"Germany","es":"Spain","it":"Italy","br":"Brazil","in":"India","pk":"Pakistan"}
const CPU_RATING := [600, 1100, 1600]
var avatar_id := 1
var country := ""
var local_ratings := {"bullet": 800, "blitz": 800, "rapid": 800}
var local_games := {"bullet": 0, "blitz": 0, "rapid": 0}
var cur_cat := "rapid"
var setup_preview: Label
var opp_prof := {}
var net_opp := {}


## Profile data from the other device is untrusted: cap sizes and types.
func _clean_prof(d: Dictionary) -> Dictionary:
	var ph := str(d.get("ph", ""))
	if ph.length() > 24000:
		ph = ""
	var cc := str(d.get("cc", "")).to_lower().left(2)
	return {"av": clampi(int(d.get("av", 0)), 0, 12), "cc": cc, "ph": ph}


func _clean_name(n: String, fallback: String) -> String:
	n = n.strip_edges().left(20)
	return fallback if n == "" else n
var join_spectate := false
var spectate_src := ""
var live_list: ItemList
var lobby_watch: Button
var photo_b64 := ""
var photo_preview: TextureRect
var photo_dlg: FileDialog
var _tex_cache := {}
var prof_panel: Control
var prof_av: TextureRect
var prof_name: Label
var prof_info: Label
const PHOTO_PATH := "user://photo.jpg"
var bt_perm_asked := false
var sound_on := true
var premove_on := false
var auto_queen := false
var show_dots := true
var pm_from := -1
var pm_to := -1
var pm_promo := 0
var opts_panel: Control
var haptics_on := true
var piece_set := ""
const PIECE_SETS := [["", "Classic"], ["merida", "Merida"], ["chessnut", "Chessnut"], ["celtic", "Celtic"], ["spatial", "Spatial"]]
var toggle_nodes := {}
var online: OnlineClient
var online_root: Control
var online_status: Label
var online_url_edit: LineEdit
var online_rating_lbl: Label
var online_tc_box: VBoxContainer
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
var draw_btn: Button
var hint_btn: Button
var undo_btn: Button
var low_warned := [false, false]
var job_busy := false
var rematch_me := false
var rematch_opp := false
var host_params := {}
var player_name := "Player"

# --- ui
var menu_root: Control
var games_root: Control
var home_box: VBoxContainer
var games_box: VBoxContainer
var nav_bar: PanelContainer
var nav_buttons := {}
var bg_rect: TextureRect
var bot_buttons: Array = []
var result_title: Label
var result_emblem: PanelContainer
var result_icon: TextureRect
var rating_note := ""
var history_path := GameHistory.PATH
var preview_board: BoardView
const BOTS := [["Noor", "Beginner", 2], ["Sami", "Casual", 5], ["Idris", "Strong", 9]]
var setup_root: Control
var settings_root: Control
var import_root: Control
var import_link: LineEdit
var import_user: LineEdit
var import_pgn: TextEdit
var import_status: Label
var import_btn: Button
var chesscom: ChessCom
var resign_btn: Button
var review_scroll: ScrollContainer
var setup_mode := "cpu"
var setup_title: Label
var setup_side_box: Control
var setup_level_box: Control
var setup_actions: VBoxContainer
var screen_roots: Array = []
var lobby_root: Control
var game_root: Control
var board_view: BoardView
var eval_bar: EvalBar
var game_box: BoxContainer
var board_col: VBoxContainer
var board_area: HBoxContainer
var side: VBoxContainer
var side_wrap: MarginContainer
var cards: Array = []        # [top, bottom] card dictionaries
var move_list: RichTextLabel
var move_strip: RichTextLabel
var side_spacer: Control
var portrait_ui := false
var _review_shown := false
var bar_buttons: Array = []
var info_label: RichTextLabel
var review_label: RichTextLabel
var eval_graph: EvalGraph
var compact := false
var result_panel: Control
var result_label: Label
var rematch_btn: Button
var name_edit: LineEdit
var time_opt: OptionButton
var color_opt: OptionButton
var lobby_status: Label
var lobby_title: Label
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


## A finger that starts on a button or card inside a scrolling screen must be able
## to scroll it: pass the touch up to the ScrollContainer, which then cancels the
## press once the finger has moved past the dead zone.
func _make_touch_friendly(n: Node) -> void:
	if n is ScrollContainer:
		(n as ScrollContainer).scroll_deadzone = 16
	if n is OptionButton:
		(n as OptionButton).action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	if not n is Control or n is ScrollBar or n is ItemList or n is TextEdit:
		return
	if n is RichTextLabel and (n as RichTextLabel).scroll_active:
		return
	var p := n.get_parent()
	while p != null and p != self:
		if p is ScrollContainer:
			var c := n as Control
			if c.mouse_filter == Control.MOUSE_FILTER_STOP:
				c.mouse_filter = Control.MOUSE_FILTER_PASS
			return
		p = p.get_parent()


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_make_touch_friendly):
		get_tree().node_added.disconnect(_make_touch_friendly)


func _ready() -> void:
	get_tree().node_added.connect(_make_touch_friendly)
	I18n.install()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		player_name = str(cfg.get_value("main", "name", "Player"))
		online_token = str(cfg.get_value("main", "online_token", ""))
		board_theme = str(cfg.get_value("main", "board_theme", "royal"))
		if int(cfg.get_value("main", "ui_ver", 1)) < 2:
			board_theme = "royal"
		avatar_id = clampi(int(cfg.get_value("main", "avatar", 1)), 1, 12)
		country = str(cfg.get_value("main", "country", ""))
		for k in ["bullet", "blitz", "rapid"]:
			local_ratings[k] = int(cfg.get_value("main", "lr_" + k, cfg.get_value("main", "local_rating", 800)))
			local_games[k] = int(cfg.get_value("main", "lg_" + k, 0))
		sound_on = bool(cfg.get_value("main", "sound_on", true))
		haptics_on = bool(cfg.get_value("main", "haptics", true))
		premove_on = bool(cfg.get_value("main", "premove", false))
		auto_queen = bool(cfg.get_value("main", "auto_queen", false))
		show_dots = bool(cfg.get_value("main", "show_dots", true))
		piece_set = str(cfg.get_value("main", "piece_set", ""))
		I18n.set_language(str(cfg.get_value("main", "lang", I18n.default_language())))
	if FileAccess.file_exists(PHOTO_PATH):
		photo_b64 = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(PHOTO_PATH))
	else:
		I18n.set_language(I18n.default_language())
	theme = UI.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grad := Gradient.new()
	grad.set_color(0, UI.BG_TOP)
	grad.set_color(1, UI.BG)
	grad.set_offset(1, 0.6)
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	bg_rect = TextureRect.new()
	bg_rect.texture = gt
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)
	_build_sounds()
	_build_menu()
	_build_games()
	_build_setup()
	_build_settings()
	_build_import()
	_build_lobby()
	_build_online()
	_build_game()
	_build_dialogs()
	_build_nav()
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
	_show(str(Engine.get_meta("open_screen", "menu")))
	Engine.remove_meta("open_screen")
	_relayout()
	AppInfo.mark_ok()


func _process(delta: float) -> void:
	if not game_active or base_s <= 0 or sans.size() < 2:
		return
	var idx := ChessBoard.ci(board.turn)
	clock[idx] -= delta * 1000.0
	if clock[idx] < 10000.0 and not low_warned[idx] and base_s >= 30 and (mode == "local" or board.turn == my_color):
		low_warned[idx] = true
		_sfx("lowtime")
	if clock[idx] <= 0.0:
		clock[idx] = 0.0
		if mode == "local" or (mode != "online" and mode != "spectate" and board.turn == my_color):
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
	b.custom_minimum_size = Vector2(0, 56)
	if primary:
		b.theme_type_variation = "Primary"
		b.custom_minimum_size = Vector2(0, 64)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _show(which: String) -> void:
	menu_root.visible = which == "menu"
	games_root.visible = which == "games"
	setup_root.visible = which == "setup"
	settings_root.visible = which == "settings"
	import_root.visible = which == "import"
	lobby_root.visible = which == "lobby"
	online_root.visible = which == "online"
	game_root.visible = which == "game"
	if nav_bar:
		nav_bar.visible = which in ["menu", "games", "settings"]
		for k in nav_buttons:
			var on: bool = k == which
			var b: Button = nav_buttons[k]
			for n in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(n, UI.GOLD if on else UI.MUTED)
	if which == "menu":
		_refresh_home()
	elif which == "games":
		_refresh_games()
	if which != "game":
		if result_panel:
			result_panel.hide()
		if opts_panel:
			opts_panel.hide()
		if prof_panel:
			prof_panel.hide()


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
	cfg.set_value("main", "ui_ver", 2)
	cfg.set_value("main", "avatar", avatar_id)
	cfg.set_value("main", "country", country)
	for k in ["bullet", "blitz", "rapid"]:
		cfg.set_value("main", "lr_" + k, local_ratings[k])
		cfg.set_value("main", "lg_" + k, local_games[k])
	cfg.set_value("main", "sound_on", sound_on)
	if online != null:
		cfg.set_value("main", "haptics", haptics_on)
	cfg.set_value("main", "piece_set", piece_set)
	cfg.set_value("main", "premove", premove_on)
	cfg.set_value("main", "auto_queen", auto_queen)
	cfg.set_value("main", "show_dots", show_dots)
	cfg.save(SETTINGS)


# ================================================================ menu & lobby

func _screen_shell(title_text: String, back: Callable) -> Dictionary:
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_set_margins(root, 16, 16, 16, 16)
	add_child(root)
	screen_roots.append(root)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(holder)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(440, 0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 14)
	holder.add_child(col)
	var title: Label = null
	if back.is_valid():
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		var bk := Button.new()
		bk.icon = UI.icon("right" if I18n.language == "ar" else "left")
		bk.custom_minimum_size = Vector2(52, 52)
		bk.add_theme_constant_override("icon_max_width", 22)
		bk.pressed.connect(back)
		hb.add_child(bk)
		title = UI.label(title_text, 27, UI.TEXT, 800)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(title)
		col.add_child(hb)
	return {"root": root, "col": col, "title": title}


func _tex_from_b64(b64: String) -> Texture2D:
	if b64 == "":
		return null
	if _tex_cache.has(b64):
		return _tex_cache[b64]
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(b64)) != OK or img.is_empty():
		return null
	var t := ImageTexture.create_from_image(img)
	_tex_cache[b64] = t
	return t


## Centre-crop to a square, shrink to 96px and store as a small JPEG (sent to opponents).
func _set_photo_from_file(path: String) -> bool:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return false
	var side := mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	img.convert(Image.FORMAT_RGB8)
	for px in [96, 72, 56]:
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		for q in [0.8, 0.6, 0.4]:
			var buf := img.save_jpg_to_buffer(q)
			var b64 := Marshalls.raw_to_base64(buf)
			if b64.length() <= 20000:
				var f := FileAccess.open(PHOTO_PATH, FileAccess.WRITE)
				if f:
					f.store_buffer(buf)
					f.close()
				photo_b64 = b64
				return true
	return false


func _remove_photo() -> void:
	photo_b64 = ""
	if FileAccess.file_exists(PHOTO_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PHOTO_PATH))
	_after_photo_change()


func _after_photo_change() -> void:
	if photo_preview:
		var t := _tex_from_b64(photo_b64)
		photo_preview.texture = t if t else load("res://assets/avatars/a%d.png" % avatar_id)
	if online.is_open():
		online.send({"t": "profile", "avatar": avatar_id, "country": country, "photo": photo_b64})
	_refresh_cards()


func _pick_photo() -> void:
	if photo_dlg == null:
		photo_dlg = FileDialog.new()
		photo_dlg.use_native_dialog = true
		photo_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		photo_dlg.access = FileDialog.ACCESS_FILESYSTEM
		photo_dlg.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp ; Images"])
		photo_dlg.title = tr("Upload photo")
		photo_dlg.file_selected.connect(func(path: String):
			if _set_photo_from_file(path):
				_after_photo_change()
			else:
				_toast(tr("Could not read the image")))
		add_child(photo_dlg)
	photo_dlg.popup_centered_ratio(0.9)


func _section(text: String) -> Label:
	return UI.label(text, 17, UI.MUTED, 800)


## Card with a small gold heading; returns the box to fill.
func _group(parent: Control, heading: String) -> VBoxContainer:
	var pc := UI.card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	if heading != "":
		v.add_child(UI.label(tr(heading), 17, UI.GOLD, 800))
	parent.add_child(pc)
	return v


func _avatar_texture() -> Texture2D:
	var t := _tex_from_b64(photo_b64)
	return t if t else load("res://assets/avatars/a%d.png" % avatar_id)


## Square picture in a rounded frame.
func _framed(tex: Texture2D, px: int, ring := UI.GOLD) -> PanelContainer:
	var pc := PanelContainer.new()
	var st := UI.box(Color(ring, 0.18), 18, 3, 3)
	st.set_border_width_all(2)
	st.border_color = ring
	pc.add_theme_stylebox_override("panel", st)
	var r := UI.texture_rect(tex, px)
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pc.add_child(r)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


## A tappable card row: icon badge, title, subtitle and a chevron.
func _nav_row(icon_name: String, color: Color, title: String, sub: String, cb: Callable) -> PanelContainer:
	var pc := UI.card(UI.SURFACE, 14, 10)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)
	h.add_child(UI.icon_badge(icon_name, color))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UI.label(tr(title), 20, UI.TEXT, 800))
	v.add_child(UI.label(tr(sub), 15, UI.MUTED))
	h.add_child(v)
	h.add_child(UI.icon_rect("left" if I18n.language == "ar" else "right", 16, UI.MUTED))
	return UI.tappable(pc, cb)


func _hidden_opt(items: Array, selected: int) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.select(selected)
	o.visible = false
	add_child(o)
	return o


func _chip_row(labels: Array, selected: int, on_pick: Callable, columns: int, icons: Array = []) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var grp := ButtonGroup.new()
	for i in labels.size():
		var b := Button.new()
		b.theme_type_variation = "Chip"
		b.text = labels[i]
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = i == selected
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 56)
		if i < icons.size() and icons[i] != "":
			b.icon = UI.icon(icons[i]) if icons[i] in ["flip"] else load("res://assets/pieces/%s.png" % icons[i])
			b.add_theme_constant_override("icon_max_width", 30)
		var idx := i
		b.pressed.connect(func(): on_pick.call(idx))
		grid.add_child(b)
	return grid


func _build_menu() -> void:
	var sh := _screen_shell("", Callable())
	menu_root = sh["root"]
	home_box = sh["col"]
	_refresh_home()


func _refresh_home() -> void:
	if home_box == null:
		return
	for c in home_box.get_children():
		home_box.remove_child(c)
		c.queue_free()
	var v := home_box

	# profile header
	var prof := UI.card(Color("#1b2338"), 14, 12, 22)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prof.add_child(pv)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 14)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(ph)
	ph.add_child(_framed(_avatar_texture(), 60))
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", -4)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.alignment = BoxContainer.ALIGNMENT_CENTER
	nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nv.add_child(UI.label(player_name, 23, UI.TEXT, 800))
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 6)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if country != "" and ResourceLoader.exists("res://assets/flags/%s.png" % country):
		var fl := UI.texture_rect(load("res://assets/flags/%s.png" % country), 24)
		sub.add_child(fl)
		sub.add_child(UI.label(tr(COUNTRY_NAMES[country]), 15, UI.MUTED))
	else:
		sub.add_child(UI.label(tr("Tap to edit your profile"), 15, UI.MUTED))
	nv.add_child(sub)
	ph.add_child(nv)
	ph.add_child(UI.icon_rect("settings", 24, UI.MUTED))
	var rr := HBoxContainer.new()
	rr.add_theme_constant_override("separation", 8)
	rr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in [["bullet", "Bullet", UI.ORANGE], ["blitz", "Blitz", UI.GOLD], ["rapid", "Rapid", UI.GREEN]]:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.22), 14, 8, 4))
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ph2 := HBoxContainer.new()
		ph2.alignment = BoxContainer.ALIGNMENT_CENTER
		ph2.add_theme_constant_override("separation", 8)
		ph2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph2.add_child(UI.icon_rect(k[0], 20, k[2]))
		var pv2 := VBoxContainer.new()
		pv2.add_theme_constant_override("separation", -8)
		pv2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv2.add_child(UI.label(str(local_ratings[k[0]]), 19, UI.TEXT, 800))
		pv2.add_child(UI.label(tr(k[1]), 12, UI.MUTED))
		ph2.add_child(pv2)
		pill.add_child(ph2)
		rr.add_child(pill)
	pv.add_child(rr)
	v.add_child(UI.tappable(prof, func(): _show("settings")))

	# hero: play online
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hero.custom_minimum_size = Vector2(0, 150)
	var art := Widgets.Hero.new()
	art.art = load(BoardView.piece_path(piece_set, "wn"))
	art.mirrored = I18n.language == "ar"
	hero.add_child(art)
	var hm := MarginContainer.new()
	_set_margins(hm, 22, 18, 22, 18)
	hm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_theme_constant_override("separation", -4)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(UI.label(tr("Play online"), 31, UI.INK, 900))
	hv.add_child(UI.label(tr("Rated games against real players"), 15, Color(UI.INK, 0.8), 700))
	var go := PanelContainer.new()
	go.add_theme_stylebox_override("panel", UI.box(UI.INK, 14, 20, 4))
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	go.add_child(UI.label(tr("Play now"), 17, UI.GOLD, 800))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(gap)
	hv.add_child(go)
	hm.add_child(hv)
	hero.add_child(hm)
	v.add_child(UI.tappable(hero, _open_online))

	# quick games against the computer
	v.add_child(_section(tr("Quick game vs computer")))
	var qr := HBoxContainer.new()
	qr.add_theme_constant_override("separation", 10)
	for q in [["1 + 0", "Bullet", "bullet", UI.ORANGE, 0], ["5 + 0", "Blitz", "blitz", UI.GOLD, 3], ["10 + 0", "Rapid", "rapid", UI.GREEN, 4]]:
		var qc := UI.card(UI.SURFACE, 8, 10)
		qc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qv := VBoxContainer.new()
		qv.add_theme_constant_override("separation", -4)
		qv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var qi := UI.icon_rect(q[2], 28, q[3])
		qi.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		qv.add_child(qi)
		for part in [[q[0], 20, UI.TEXT, 800], [tr(q[1]), 13, UI.MUTED, 600]]:
			var l := UI.label(part[0], part[1], part[2], part[3])
			if part[0] == q[0]:
				l.text_direction = Control.TEXT_DIRECTION_LTR
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			qv.add_child(l)
		qc.add_child(qv)
		var idx: int = q[4]
		qr.add_child(UI.tappable(qc, func():
			time_opt.select(idx)
			color_opt.select(2)
			_start_cpu()))
	v.add_child(qr)

	v.add_child(_section(tr("Ways to play")))
	v.add_child(_nav_row("computer", UI.BLUE, "Vs computer", "Choose your opponent, side and time", func(): _open_setup("cpu")))
	v.add_child(_nav_row("people", UI.ORANGE, "Pass & play", "Two players on this phone", func(): _open_setup("local")))
	v.add_child(_nav_row("wifi", UI.TEAL, "LAN", "Play or watch on the same Wi-Fi", func(): _open_setup("lan")))
	v.add_child(_nav_row("bluetooth", UI.PURPLE, "Bluetooth", "Play nearby without internet", func(): _open_setup("bt")))
	v.add_child(_nav_row("search", UI.GREEN, "Game review", "Analyse a chess.com game or PGN", func(): _show("import")))

	var ver := UI.label("Build %d" % AppInfo.current_build(), 13, Color(1, 1, 1, 0.28))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ver)


func _build_nav() -> void:
	nav_bar = PanelContainer.new()
	var st := UI.panel(Color("#141a2b"), 24, 8, 4, UI.LINE, 14)
	nav_bar.add_theme_stylebox_override("panel", st)
	nav_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	nav_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	nav_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	nav_bar.custom_minimum_size = Vector2(440, 0)
	var h := HBoxContainer.new()
	nav_bar.add_child(h)
	for it in [["menu", "home", "Home"], ["games", "trophy", "My games"], ["settings", "settings", "Settings"]]:
		var b := Button.new()
		b.theme_type_variation = "Bar"
		b.icon = UI.icon(it[1])
		b.text = tr(it[2])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 62)
		var id: String = it[0]
		b.pressed.connect(func(): _show(id))
		h.add_child(b)
		nav_buttons[id] = b
	add_child(nav_bar)
	move_child(nav_bar, toast_label.get_index())


func _build_games() -> void:
	var sh := _screen_shell("", Callable())
	games_root = sh["root"]
	games_box = sh["col"]
	games_root.visible = false


func _refresh_games() -> void:
	if games_box == null:
		return
	for c in games_box.get_children():
		games_box.remove_child(c)
		c.queue_free()
	var all := GameHistory.load_all(history_path)
	var st := GameHistory.stats(all)
	games_box.add_child(UI.label(tr("My games"), 28, UI.TEXT, 800))

	var sum := _group(games_box, "")
	var nums := HBoxContainer.new()
	for it in [["Wins", st["win"], UI.GREEN], ["Draws", st["draw"], UI.MUTED], ["Losses", st["loss"], UI.RED]]:
		var c := VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", -8)
		for part in [[str(it[1]), 30, it[2], 900], [tr(it[0]), 14, UI.MUTED, 600]]:
			var l := UI.label(part[0], part[1], part[2], part[3])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.add_child(l)
		nums.add_child(c)
	sum.add_child(nums)
	var bar := Widgets.RecordBar.new()
	bar.win = st["win"]
	bar.draw_n = st["draw"]
	bar.loss = st["loss"]
	sum.add_child(bar)

	for cat in ["rapid", "blitz", "bullet"]:
		var vals: Array = []
		for e in all:
			if str(e.get("mode", "")) == "cpu" and str(e.get("cat", "")) == cat and e.has("rating"):
				vals.push_front(int(e["rating"]))
		if vals.size() >= 2:
			var g := _group(games_box, "")
			g.add_child(UI.label("%s %s: %d" % [tr(cat.capitalize()), tr("rating"), vals[-1]], 17, UI.GOLD, 800))
			var chart := Widgets.RatingChart.new()
			chart.values = vals.slice(-30)
			g.add_child(chart)
			break

	if all.is_empty():
		var empty := _group(games_box, "")
		var l := UI.label(tr("No games yet. Your finished games will appear here for review."), 17, UI.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_child(l)
		return
	games_box.add_child(_section(tr("Recent games - tap to review")))
	var mode_info := {"cpu": ["computer", UI.BLUE], "local": ["people", UI.ORANGE], "net": ["wifi", UI.TEAL], "online": ["bolt", UI.GOLD]}
	for e in all.slice(0, 30):
		var mi: Array = mode_info.get(str(e.get("mode", "")), ["computer", UI.MUTED])
		var pc := UI.card(UI.SURFACE, 12, 8)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(h)
		h.add_child(UI.icon_badge(mi[0], mi[1], 48))
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", -6)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var who := UI.label("%s - %s" % [e.get("white", "?"), e.get("black", "?")], 17, UI.TEXT, 800)
		who.clip_text = true
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nv.add_child(who)
		nv.add_child(UI.label("%s  ·  %d %s" % [e.get("date", ""), ceili(int(e.get("plies", 0)) / 2.0), tr("moves")], 14, UI.MUTED))
		h.add_child(nv)
		var o := GameHistory.outcome(e)
		var tag := PanelContainer.new()
		var tc: Color = {"win": UI.GREEN, "loss": UI.RED}.get(o, UI.MUTED)
		tag.add_theme_stylebox_override("panel", UI.box(Color(tc, 0.16), 10, 10, 2))
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var res := str(e.get("result", "*"))
		tag.add_child(UI.label(tr({"win": "Won", "loss": "Lost", "draw": "Draw"}[o]) if o != "" else res, 14, tc, 800))
		h.add_child(tag)
		var pgn := str(e.get("pgn", ""))
		games_box.add_child(UI.tappable(pc, func(): _load_pgn(pgn)))


func _record_game(code: String) -> void:
	if not mode in ["local", "cpu", "net", "online"] or sans.size() < 2 or code == "*":
		return
	var cat := time_category(base_s, inc_s)
	var e := {"date": Time.get_date_string_from_system(), "mode": mode, "white": names[0], "black": names[1],
		"me": 0 if mode == "local" else my_color, "result": code, "pgn": _pgn(), "plies": sans.size(), "cat": cat}
	if mode == "cpu":
		e["rating"] = local_ratings[cat]
	GameHistory.add(e, history_path)


func _build_setup() -> void:
	time_opt = _hidden_opt(TIME_CONTROLS.map(func(tc): return tc[0]), 4)
	color_opt = _hidden_opt(["Play as White", "Play as Black", "Random side"], 2)
	level_opt = _hidden_opt(["Beginner", "Casual", "Strong"], 1)
	var sh := _screen_shell("", func(): _show("menu"))
	setup_root = sh["root"]
	setup_title = sh["title"]
	var col: VBoxContainer = sh["col"]
	col.add_theme_constant_override("separation", 14)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	lv.add_child(_section(tr("Choose your opponent")))
	var bots := HBoxContainer.new()
	bots.add_theme_constant_override("separation", 10)
	var bgrp := ButtonGroup.new()
	bot_buttons = []
	for i in BOTS.size():
		var bt := Button.new()
		bt.theme_type_variation = "Tile"
		bt.toggle_mode = true
		bt.button_group = bgrp
		bt.button_pressed = i == 1
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.custom_minimum_size = Vector2(0, 156)
		var bv := VBoxContainer.new()
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", -4)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var av := UI.texture_rect(load("res://assets/avatars/a%d.png" % BOTS[i][2]), 62)
		av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bv.add_child(av)
		for part in [[BOTS[i][0], 19, UI.TEXT, 800], [tr(BOTS[i][1]), 13, UI.MUTED, 600], [str(CPU_RATING[i]), 15, UI.GOLD, 800]]:
			var l := UI.label(part[0], part[1], part[2], part[3])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bv.add_child(l)
		bt.add_child(bv)
		var bi := i
		bt.pressed.connect(func(): level_opt.select(bi); _refresh_setup_preview())
		bots.add_child(bt)
		bot_buttons.append(bt)
	lv.add_child(bots)
	setup_level_box = lv
	col.add_child(lv)

	var sd := VBoxContainer.new()
	sd.add_theme_constant_override("separation", 8)
	sd.add_child(_section(tr("Side")))
	sd.add_child(_chip_row(["White", "Random", "Black"], 1, func(i): color_opt.select(0 if i == 0 else (2 if i == 1 else 1)), 3, ["wk", "flip", "bk"]))
	setup_side_box = sd
	col.add_child(sd)

	var tm := VBoxContainer.new()
	tm.add_theme_constant_override("separation", 8)
	tm.add_child(_section(tr("Time")))
	var labels: Array = []
	for tc in TIME_CONTROLS:
		var tp := str(tc[0]).split("  ")
		labels.append("∞" if tc[1] == 0 else "%s\n%s" % [tp[0], tr(tp[1])])
	var tgrid := _chip_row(labels, 4, func(i): time_opt.select(i); _refresh_setup_preview(), 4)
	for chip in tgrid.get_children():
		(chip as Button).text_direction = Control.TEXT_DIRECTION_LTR
	tm.add_child(tgrid)
	col.add_child(tm)
	setup_preview = Label.new()
	setup_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_preview.add_theme_font_size_override("font_size", 18)
	setup_preview.add_theme_color_override("font_color", UI.MUTED)
	setup_preview.layout_direction = Control.LAYOUT_DIRECTION_LTR
	col.add_child(setup_preview)

	setup_actions = VBoxContainer.new()
	setup_actions.add_theme_constant_override("separation", 12)
	col.add_child(setup_actions)


func _open_setup(m: String) -> void:
	setup_mode = m
	var titles := {"cpu": "Play vs computer", "local": "Play on this device", "lan": "Play over LAN", "bt": "Play over Bluetooth"}
	setup_title.text = tr(titles[m])
	setup_level_box.visible = m == "cpu"
	setup_side_box.visible = m != "local"
	for c in setup_actions.get_children():
		setup_actions.remove_child(c)
		c.queue_free()
	match m:
		"cpu":
			setup_actions.add_child(_btn("Start game", _start_cpu, true))
		"local":
			setup_actions.add_child(_btn("Start game", _start_local, true))
		"lan":
			setup_actions.add_child(_btn("Host game", func(): _open_lobby("host_lan"), true))
			setup_actions.add_child(_btn("Join game", func(): _open_lobby("join_lan")))
		"bt":
			setup_actions.add_child(_btn("Host game", func(): _open_lobby("host_bt"), true))
			setup_actions.add_child(_btn("Join game", func(): _open_lobby("join_bt")))
	_refresh_setup_preview()
	_show("setup")


func _build_settings() -> void:
	var sh := _screen_shell("", Callable())
	settings_root = sh["root"]
	var v: VBoxContainer = sh["col"]
	v.add_child(UI.label(tr("Settings"), 28, UI.TEXT, 800))
	var pg := _group(v, "Profile")
	pg.add_child(_section(tr("Your name")))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.text = player_name
	name_edit.max_length = 16
	name_edit.text_changed.connect(func(t):
		player_name = t if t.strip_edges() != "" else "Player"
		_save_settings())
	pg.add_child(name_edit)

	pg.add_child(_section(tr("Profile photo")))
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 12)
	photo_preview = UI.texture_rect(_avatar_texture(), 64)
	photo_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	prow.add_child(photo_preview)
	var pbtn := _btn(tr("Upload photo"), _pick_photo)
	pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(pbtn)
	var rbtn := _btn(tr("Remove"), _remove_photo)
	prow.add_child(rbtn)
	pg.add_child(prow)

	pg.add_child(_section(tr("Avatar")))
	var agrid := GridContainer.new()
	agrid.columns = 6
	agrid.add_theme_constant_override("h_separation", 8)
	agrid.add_theme_constant_override("v_separation", 8)
	var agrp := ButtonGroup.new()
	for i in range(1, 13):
		var ab := Button.new()
		ab.theme_type_variation = "Chip"
		ab.toggle_mode = true
		ab.button_group = agrp
		ab.button_pressed = i == avatar_id
		ab.icon = load("res://assets/avatars/a%d.png" % i)
		ab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ab.expand_icon = true
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.custom_minimum_size = Vector2(0, 60)
		for cn in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
			ab.add_theme_color_override(cn, Color.WHITE)
		ab.add_theme_constant_override("icon_max_width", 44)
		var aid := i
		ab.pressed.connect(func():
			avatar_id = aid
			_after_photo_change()
			_save_settings())
		agrid.add_child(ab)
	pg.add_child(agrid)

	pg.add_child(_section(tr("Country")))
	var copt := OptionButton.new()
	copt.add_item(tr("None"), 0)
	var csel := 0
	for ci in COUNTRIES.size():
		var cc: String = COUNTRIES[ci]
		copt.add_icon_item(load("res://assets/flags/%s.png" % cc), tr(COUNTRY_NAMES[cc]), ci + 1)
		if cc == country:
			csel = ci + 1
	copt.select(csel)
	copt.custom_minimum_size = Vector2(0, 52)
	copt.item_selected.connect(func(idx):
		country = "" if idx == 0 else COUNTRIES[idx - 1]
		_refresh_cards()
		_save_settings()
		if online.is_open():
			online.send({"t": "profile", "avatar": avatar_id, "country": country, "photo": photo_b64}))
	pg.add_child(copt)

	var ap := _group(v, "Board and pieces")
	preview_board = BoardView.new()
	preview_board.custom_minimum_size = Vector2(240, 240)
	preview_board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_board.set_theme_name(board_theme)
	preview_board.piece_set = piece_set
	preview_board.set_state(ChessBoard.new().sq.duplicate(), 12, 28, -1)
	ap.add_child(preview_board)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var grp := ButtonGroup.new()
	for k in BoardView.THEMES.keys():
		var b := Button.new()
		b.theme_type_variation = "Chip"
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = k == board_theme
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
		var lc := Color(BoardView.THEMES[k][0])
		var dc := Color(BoardView.THEMES[k][1])
		img.fill_rect(Rect2i(0, 0, 20, 20), lc)
		img.fill_rect(Rect2i(20, 20, 20, 20), lc)
		img.fill_rect(Rect2i(20, 0, 20, 20), dc)
		img.fill_rect(Rect2i(0, 20, 20, 20), dc)
		b.icon = ImageTexture.create_from_image(img)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 40)
		for cn in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(cn, Color.WHITE)
		var key: String = k
		b.pressed.connect(func():
			board_theme = key
			preview_board.set_theme_name(key)
			if board_view != null:
				board_view.set_theme_name(key)
			_save_settings())
		grid.add_child(b)
	ap.add_child(grid)

	var pgrid := GridContainer.new()
	pgrid.columns = 5
	pgrid.add_theme_constant_override("h_separation", 10)
	var pgrp := ButtonGroup.new()
	for ps in PIECE_SETS:
		var pb := Button.new()
		pb.theme_type_variation = "Chip"
		pb.toggle_mode = true
		pb.button_group = pgrp
		pb.button_pressed = ps[0] == piece_set
		pb.icon = load(BoardView.piece_path(ps[0], "wn"))
		pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pb.add_theme_constant_override("icon_max_width", 48)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 66)
		for cn in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
			pb.add_theme_color_override(cn, Color.WHITE)
		var pname: String = ps[0]
		pb.pressed.connect(func():
			piece_set = pname
			preview_board.set_piece_set(pname)
			if board_view != null:
				board_view.set_piece_set(pname)
			_refresh_cards()
			_save_settings())
		pgrid.add_child(pb)
	ap.add_child(pgrid)

	var gp := _group(v, "Gameplay")
	_add_toggles(gp, false)

	var gen := _group(v, "General")
	var lang := _btn("English / العربية", _toggle_language)
	lang.icon = UI.icon("globe")
	gen.add_child(lang)
	var upd := _btn("Check for updates", _manual_update)
	upd.icon = UI.icon("refresh")
	gen.add_child(upd)


## The same switches appear in Settings and in the in-game Options sheet.
func _add_toggles(parent: Control, in_game: bool) -> void:
	var toggles := [
		["premove", "Premoves", func(on): premove_on = on; _clear_premove(); _refresh_all(false)],
		["auto_queen", "Auto-queen", func(on): auto_queen = on; board_view.auto_queen = on],
		["dots", "Show legal moves", func(on): show_dots = on; board_view.show_dots = on; board_view.queue_redraw()],
		["sound", "Sound", func(on): sound_on = on],
		["haptics", "Vibration", func(on): haptics_on = on],
	]
	for tg in toggles:
		var key: String = tg[0]
		var apply: Callable = tg[2]
		var cb := CheckButton.new()
		cb.text = tr(tg[1])
		cb.custom_minimum_size = Vector2(0, 46)
		cb.button_pressed = _toggle_value(key)
		cb.toggled.connect(func(on):
			apply.call(on)
			_save_settings()
			for other in toggle_nodes.get(key, []):
				other.set_pressed_no_signal(on))
		if not toggle_nodes.has(key):
			toggle_nodes[key] = []
		toggle_nodes[key].append(cb)
		parent.add_child(cb)


func _toggle_value(key: String) -> bool:
	match key:
		"premove": return premove_on
		"auto_queen": return auto_queen
		"dots": return show_dots
		"sound": return sound_on
	return haptics_on


func _manual_update() -> void:
	Engine.set_meta("manual_update", true)
	get_tree().change_scene_to_file("res://scenes/boot.tscn")


func _toggle_language() -> void:
	I18n.set_language("ar" if I18n.language == "en" else "en")
	_save_settings()
	# screens are built once with translated text, so rebuild the scene
	if get_tree().current_scene == self:
		Engine.set_meta("open_screen", "settings")
		get_tree().reload_current_scene()


func _selected_time() -> Array:
	return TIME_CONTROLS[time_opt.selected]


func _chosen_color() -> int:
	match color_opt.selected:
		0: return W
		1: return B
		_: return W if randi() % 2 == 0 else B


func _build_import() -> void:
	var sh := _screen_shell(tr("Game review"), func(): _show("menu"))
	import_root = sh["root"]
	var v: VBoxContainer = sh["col"]
	var info := Label.new()
	info.text = tr("Free move-by-move review of any chess.com game. Paste the game link, or paste the PGN.")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(info)
	import_link = LineEdit.new()
	import_link.placeholder_text = "https://www.chess.com/game/live/..."
	v.add_child(import_link)
	import_user = LineEdit.new()
	import_user.placeholder_text = tr("chess.com username (optional, helps find the game)")
	v.add_child(import_user)
	var or_lbl := Label.new()
	or_lbl.text = tr("or paste PGN")
	or_lbl.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(or_lbl)
	import_pgn = TextEdit.new()
	import_pgn.custom_minimum_size = Vector2(0, 150)
	import_pgn.placeholder_text = "1. e4 e5 2. Nf3 Nc6 ..."
	v.add_child(import_pgn)
	import_btn = _btn("Review game", _import_pressed, true)
	v.add_child(import_btn)
	import_status = Label.new()
	import_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	import_status.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(import_status)
	chesscom = ChessCom.new()
	add_child(chesscom)
	chesscom.finished.connect(_on_chesscom_done)
	import_root.visible = false


func _import_pressed() -> void:
	var pgn := import_pgn.text.strip_edges()
	if pgn != "":
		_load_pgn(pgn)
		return
	var link := import_link.text.strip_edges()
	if link == "":
		import_status.text = tr("Paste a game link or a PGN first.")
		return
	if PgnImport.link_info(link).is_empty():
		import_status.text = tr("This does not look like a chess.com game link.")
		return
	import_btn.disabled = true
	import_status.text = tr("Fetching the game from chess.com...")
	chesscom.fetch(link, import_user.text)


func _on_chesscom_done(ok: bool, pgn: String, msg: String) -> void:
	import_btn.disabled = false
	if ok:
		_load_pgn(pgn)
		return
	match msg:
		"NEED_USERNAME":
			import_status.text = tr("Could not read the game from the link. Type the chess.com username of one of the players, or paste the PGN (Share > PGN on chess.com).")
		"NOT_FOUND":
			import_status.text = tr("Game not found in the player's recent games. Check the username, or paste the PGN.")
		_:
			import_status.text = tr("That link is not valid.")


func _load_pgn(text: String) -> void:
	var p := PgnImport.parse(text)
	if not p["ok"]:
		match p["error"]:
			"ILLEGAL":
				import_status.text = tr("Could not read the PGN (move %d: %s).") % [int(p["ply"]), str(p["token"])]
			"UNSUPPORTED_VARIANT", "UNSUPPORTED_FEN":
				import_status.text = tr("Only standard chess games from the starting position are supported.")
			_:
				import_status.text = tr("No moves found in the PGN.")
		return
	var h: Dictionary = p["headers"]
	var wn := str(h.get("White", tr("White")))
	var bn := str(h.get("Black", tr("Black")))
	if h.has("WhiteElo"):
		wn += " (%s)" % h["WhiteElo"]
	if h.has("BlackElo"):
		bn += " (%s)" % h["BlackElo"]
	names = [wn, bn]
	_start_game("review", W, 0, 0)
	use_sf = true
	for u in p["ucis"]:
		var before := board.to_fen()
		var m := board.move_from_uci(u)
		_apply_move(m, true)
		if not use_sf:
			_enqueue_job(before, u, sans.size())
	game_active = false
	result_panel.hide()
	draw_btn.visible = false
	hint_btn.visible = false
	undo_btn.visible = false
	resign_btn.visible = false
	view_ply = 0
	_refresh_all(false)
	import_status.text = ""
	_toast(tr("Analyzing the game... results appear move by move."))
	var epath := Net.engine_path() if OS.get_name() == "Android" else ""
	if epath != "" and _native_review(game_id, epath):
		return
	_toast(tr("Analyzing with the online Stockfish..."))
	_sf_review(game_id)


var use_sf := false
var nat_thread: Thread
var nat_eng: UciEngine
var nat_cps: Array = []
var nat_cp2: Array = []
var nat_best: Array = []


## Real Stockfish running on the phone (bundled in the APK). Returns false if it can't start.
func _native_review(gid: int, path: String) -> bool:
	var eng := UciEngine.new()
	if not eng.start(path):
		eng.stop()
		return false
	nat_eng = eng
	nat_cps = []
	nat_cp2 = []
	nat_best = []
	var fen_list: Array = fens.duplicate()
	_toast(tr("Analyzing with Stockfish on your device..."))
	nat_thread = Thread.new()
	nat_thread.start(func():
		for i in fen_list.size():
			if gid != game_id:
				break
			var b := ChessBoard.new()
			b.load_fen(fen_list[i])
			var res := {}
			if b.legal_moves().is_empty():
				res = {"cp": (-10000 if b.in_check() else 0), "cp2": null, "best": ""}
			else:
				res = eng.analyze(fen_list[i], 450)
			_native_result.call_deferred(gid, i, res, b.turn)
			if res.is_empty():
				break
		eng.stop())
	return true


func _native_result(gid: int, i: int, res: Dictionary, turn: int) -> void:
	if gid != game_id:
		return
	if res.is_empty():
		_toast(tr("Online engine unavailable, using the built-in engine."))
		for k in range(maxi(i - 1, 0), sans.size()):
			_enqueue_job(fens[k], ucis[k], k + 1)
		return
	var cp_w: int = int(res["cp"]) * turn
	nat_cps.append(cp_w)
	nat_cp2.append(null if res["cp2"] == null else int(res["cp2"]) * turn)
	nat_best.append(str(res["best"]))
	evals[i] = cp_w
	if i >= 1:
		var prev_cls := ""
		if i >= 2 and classes[i - 2].has("cls"):
			prev_cls = classes[i - 2]["cls"]
		var us: int = 1 if (i - 1) % 2 == 0 else -1
		var c2 = nat_cp2[i - 1]
		classes[i - 1] = Analyzer.new().classify_from_evals(fens[i - 1], ucis[i - 1], prev_cls, sans.slice(0, i),
			nat_cps[i - 1] * us, nat_cps[i] * us, nat_best[i - 1], null if c2 == null else int(c2) * us)
	_refresh_all(false)


func _sf_eval(fen: String) -> Variant:
	var b := ChessBoard.new()
	b.load_fen(fen)
	if b.legal_moves().is_empty():
		var cp := -10000 * b.turn if b.in_check() else 0
		return {"cp": cp, "best": ""}
	for attempt in 3:
		var r = await chesscom.eval_position(fen)
		if r != null:
			return r
		await get_tree().create_timer(1.5).timeout
	return null


## Real Stockfish evaluations (chess-api.com) of every position, then the same
## win-probability classification as chess.com. Falls back to the built-in engine.
func _sf_review(gid: int) -> void:
	var n := sans.size()
	var cps: Array = []
	var bests: Array = []
	for i in n + 1:
		if gid != game_id:
			return
		var r = await _sf_eval(fens[i])
		if gid != game_id:
			return
		if r == null:
			_toast(tr("Online engine unavailable, using the built-in engine."))
			use_sf = false
			for k in range(i, n):
				_enqueue_job(fens[k], ucis[k], k + 1)
			return
		cps.append(int(r["cp"]))
		bests.append(str(r["best"]))
		evals[i] = cps[i]
		if i >= 1:
			var prev_cls := ""
			if i >= 2 and classes[i - 2].has("cls"):
				prev_cls = classes[i - 2]["cls"]
			var a := Analyzer.new()
			var us: int = 1 if (i - 1) % 2 == 0 else -1
			classes[i - 1] = a.classify_from_evals(fens[i - 1], ucis[i - 1], prev_cls, sans.slice(0, i), cps[i - 1] * us, cps[i] * us, bests[i - 1])
		_refresh_all(false)


func _build_lobby() -> void:
	var sh := _screen_shell("Play over LAN", _close_lobby)
	lobby_root = sh["root"]
	lobby_title = sh["title"]
	var v: VBoxContainer = sh["col"]
	lobby_status = Label.new()
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_status.add_theme_color_override("font_color", UI.MUTED)
	var sc := UI.card()
	sc.add_child(lobby_status)
	v.add_child(sc)
	lobby_ip = LineEdit.new()
	lobby_ip.placeholder_text = "Host IP address, e.g. 192.168.1.20"
	v.add_child(lobby_ip)
	lobby_list = ItemList.new()
	lobby_list.custom_minimum_size = Vector2(0, 200)
	lobby_list.add_theme_stylebox_override("panel", UI.box(UI.SURFACE, 14, 12, 12))
	lobby_list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	lobby_list.add_theme_stylebox_override("selected", UI.box(UI.RAISED, 10, 10, 8))
	lobby_list.add_theme_stylebox_override("selected_focus", UI.box(UI.RAISED, 10, 10, 8))
	lobby_list.add_theme_font_size_override("font_size", 22)
	lobby_list.item_activated.connect(_on_lobby_item)
	v.add_child(lobby_list)
	lobby_connect = _btn("Connect", _lobby_connect_pressed, true)
	v.add_child(lobby_connect)
	lobby_watch = _btn("Watch game", _lobby_watch_pressed)
	v.add_child(lobby_watch)
	lobby_root.visible = false


## True when the Bluetooth plugin is loaded and Bluetooth is on. Otherwise shows why
## (and asks Android to switch Bluetooth on, then retries automatically).
func _bt_ready(kind: String) -> bool:
	if OS.get_name() == "iOS":
		lobby_status.text = tr("Bluetooth play is not available on iPhone. Use LAN (same Wi-Fi or hotspot) or Online.")
		_show("lobby")
		return false
	if not Net.bluetooth_plugin_loaded():
		lobby_status.text = tr("Bluetooth plugin is not in this build. Install the latest APK (Android only).")
		_show("lobby")
		return false
	if Net.bluetooth_available():
		return true
	lobby_status.text = tr("Turn on Bluetooth to continue.")
	_show("lobby")
	Net.bluetooth_request_enable()
	_wait_bt_on(kind, 0)
	return false


func _wait_bt_on(kind: String, n: int) -> void:
	await get_tree().create_timer(1.0).timeout
	if lobby_kind != kind or not lobby_root.visible:
		return
	if Net.bluetooth_available():
		_open_lobby(kind)
	elif n < 40:
		_wait_bt_on(kind, n + 1)


func _open_lobby(kind: String) -> void:
	lobby_kind = kind
	lobby_title.text = "Play over Bluetooth" if kind.ends_with("bt") else "Play over LAN"
	Net.player_name = player_name
	_save_settings()
	lobby_ip.visible = kind == "join_lan"
	lobby_list.visible = kind.begins_with("join")
	lobby_connect.visible = kind == "join_lan"
	lobby_watch.visible = kind == "join_lan"
	lobby_list.clear()
	if kind.ends_with("bt") and OS.get_name() == "Android" and not bt_perm_asked:
		var granted := OS.get_granted_permissions()
		if not ("android.permission.BLUETOOTH_CONNECT" in granted):
			bt_perm_asked = true
			lobby_status.text = tr("Allow the Bluetooth permission, then the game continues.")
			_show("lobby")
			get_tree().on_request_permissions_result.connect(func(_p, _g): _open_lobby(kind), CONNECT_ONE_SHOT)
			OS.request_permissions()
			return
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
			if not _bt_ready(kind):
				return
			if Net.host_bluetooth() != OK:
				lobby_status.text = tr("Bluetooth could not start.")
			else:
				lobby_status.text = tr("Waiting for an opponent over Bluetooth... Pair the devices first in system settings.")
		"join_bt":
			if not _bt_ready(kind):
				return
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
		var live: bool = Net.found_hosts[ip].get("live", false)
		lobby_list.add_item("%s%s  (%s)" % ["[LIVE] " if live else "", Net.found_hosts[ip]["name"], ip])
		lobby_list.set_item_metadata(lobby_list.item_count - 1, ip)


func _on_lobby_item(idx: int) -> void:
	var target := str(lobby_list.get_item_metadata(idx))
	if lobby_kind == "join_lan":
		lobby_ip.text = target
		join_spectate = bool(Net.found_hosts.get(target, {}).get("live", false))
		_lobby_join_ip()
	elif lobby_kind == "join_bt":
		lobby_status.text = tr("Connecting...")
		Net.join_bluetooth(target)


func _lobby_watch_pressed() -> void:
	join_spectate = true
	_lobby_join_ip()


func _lobby_connect_pressed() -> void:
	join_spectate = false
	_lobby_join_ip()


func _lobby_join_ip() -> void:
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
	if not Net.is_host and join_spectate:
		Net.send({"t": "watch", "name": player_name})
		lobby_status.text = tr("Connected. Waiting for the game...")
	elif not Net.is_host:
		Net.send({"t": "hello", "name": player_name, "av": avatar_id, "cc": country, "ph": photo_b64})
		lobby_status.text = tr("Connected. Waiting for the host to start...")
	else:
		lobby_status.text = tr("Opponent connected.")


func _on_net_disconnected() -> void:
	if mode == "spectate" and game_active:
		_finish("*", tr("Game ended"))
	elif game_active:
		_finish("*", tr("Opponent disconnected"))
	elif lobby_root.visible:
		lobby_status.text = tr("Disconnected.")


func _on_net_message(d: Dictionary) -> void:
	var from := int(d.get("_from", 0))
	if Net.is_host and Net.mode == Net.Mode.LAN:
		if str(d.get("t", "")) == "watch":
			Net.add_spectator(from)
			if game_active and mode == "net":
				Net.send_to(from, _spec_sync_msg())
			else:
				Net.send_to(from, {"t": "spec_none"})
			return
		if from != Net.player_peer:
			return
	match str(d.get("t", "")):
		"spec_none":
			lobby_status.text = tr("No game is being played on this host right now.")
		"spec_sync":
			_spec_start(d)
		"spec_move":
			if mode == "spectate" and game_active:
				var sm := board.move_from_uci(str(d.get("uci", "")))
				if sm >= 0:
					_apply_move(sm, true)
				clock = [float(d.get("wms", clock[0])), float(d.get("bms", clock[1]))]
				_update_clocks()
		"spec_end":
			if mode == "spectate" and game_active:
				_finish(str(d.get("code", "*")), str(d.get("headline", "")))
		"hello":
			if Net.is_host:
				net_opp = _clean_prof(d)
				_host_start(_clean_name(str(d.get("name", "")), "Guest"), int(host_params["color"]))
		"start":
			var host_color := int(d.get("host_color", W))
			var my := -host_color
			net_opp = _clean_prof(d)
			var host_name := _clean_name(str(d.get("name", "")), "Host")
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


func _spec_sync_msg() -> Dictionary:
	var w := _profile_for(W)
	var b := _profile_for(B)
	return {"t": "spec_sync", "white": names[0], "black": names[1], "base": base_s, "inc": inc_s,
		"moves": ucis.duplicate(), "wms": clock[0], "bms": clock[1],
		"wav": w["av"], "bav": b["av"], "wcc": w["cc"], "bcc": b["cc"], "wph": w["ph"], "bph": b["ph"]}


func _spec_start(d: Dictionary) -> void:
	spectate_src = "lan"
	opp_prof = {"wav": int(d.get("wav", 0)), "bav": int(d.get("bav", 0)), "wcc": str(d.get("wcc", "")),
		"bcc": str(d.get("bcc", "")), "wph": str(d.get("wph", "")).left(24000), "bph": str(d.get("bph", "")).left(24000)}
	names = [_clean_name(str(d.get("white", "")), "?"), _clean_name(str(d.get("black", "")), "?")]
	_start_game("spectate", W, int(d.get("base", 0)), int(d.get("inc", 0)))
	for u in d.get("moves", []):
		var m := board.move_from_uci(str(u))
		if m >= 0:
			_apply_move(m, true)
	clock = [float(d.get("wms", 0)), float(d.get("bms", 0))]
	_update_clocks()


func _host_start(guest_name: String, host_color: int) -> void:
	_guest_name = guest_name
	var base: int = host_params["base"]
	var inc: int = host_params["inc"]
	Net.send({"t": "start", "host_color": host_color, "base": base, "inc": inc,
			"name": player_name, "guest": guest_name, "av": avatar_id, "cc": country, "ph": photo_b64})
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
	pc.add_theme_stylebox_override("panel", _card_style(false))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	pc.add_child(h)
	var av := PanelContainer.new()
	av.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 12, 9, 9))
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var avi := UI.icon_rect("person", 26, UI.MUTED)
	av.add_child(avi)
	h.add_child(av)
	var nbox := VBoxContainer.new()
	nbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nbox.alignment = BoxContainer.ALIGNMENT_CENTER
	nbox.add_theme_constant_override("separation", -2)
	h.add_child(nbox)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 8)
	nbox.add_child(nrow)
	var nm := UI.label("", 19, UI.TEXT, 800)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nrow.add_child(nm)
	var rt := UI.label("", 15, UI.MUTED)
	nrow.add_child(rt)
	var flag := TextureRect.new()
	flag.custom_minimum_size = Vector2(24, 16)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.visible = false
	nrow.add_child(flag)
	var capbox := HBoxContainer.new()
	capbox.add_theme_constant_override("separation", -6)
	capbox.custom_minimum_size = Vector2(0, 20)
	capbox.layout_direction = Control.LAYOUT_DIRECTION_LTR
	nbox.add_child(capbox)
	var capn := UI.label("", 14, UI.MUTED)
	capn.layout_direction = Control.LAYOUT_DIRECTION_LTR
	capbox.add_child(capn)
	var cp := PanelContainer.new()
	cp.custom_minimum_size = Vector2(122, 0)
	cp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cp)
	var ck := UI.label("", 26, UI.TEXT, 800)
	ck.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cp.add_child(ck)
	return {"panel": pc, "name": nm, "clock": ck, "clock_panel": cp, "cap": capbox, "capn": capn, "avatar": avi, "rating": rt, "flag": flag, "avpanel": av}


func _card_style(active: bool) -> StyleBoxFlat:
	var st := UI.panel(Color("#202a43") if active else UI.SURFACE, 16, 10, 5, Color(UI.GOLD, 0.55) if active else UI.LINE, 0)
	return st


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
	move_strip = RichTextLabel.new()
	move_strip.bbcode_enabled = true
	move_strip.scroll_active = false
	move_strip.autowrap_mode = TextServer.AUTOWRAP_OFF
	move_strip.clip_contents = true
	move_strip.custom_minimum_size = Vector2(0, 40)
	move_strip.layout_direction = Control.LAYOUT_DIRECTION_LTR
	move_strip.text_direction = Control.TEXT_DIRECTION_LTR
	move_strip.add_theme_font_size_override("normal_font_size", 18)
	move_strip.add_theme_stylebox_override("normal", UI.box(Color(0, 0, 0, 0.22), 12, 12, 4))
	move_strip.meta_underlined = false
	move_strip.meta_clicked.connect(func(meta): _goto(int(str(meta))))
	board_col.add_child(move_strip)
	board_col.add_child(cards[0]["panel"])
	board_area = HBoxContainer.new()
	board_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.add_theme_constant_override("separation", 8)
	board_col.add_child(board_area)
	eval_bar = EvalBar.new()
	eval_bar.size_flags_vertical = Control.SIZE_FILL
	eval_bar.visible = false
	board_area.add_child(eval_bar)
	var ar := AspectRatioContainer.new()
	ar.ratio = 1.0
	ar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.add_child(ar)
	board_view = BoardView.new()
	board_view.set_theme_name(board_theme)
	board_view.piece_set = piece_set
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_view.can_pick = _can_pick
	board_view.legal_from = _legal_from
	board_view.move_requested.connect(_on_move_requested)
	board_view.premove_cleared.connect(_clear_premove)
	ar.add_child(board_view)
	board_col.add_child(cards[1]["panel"])

	side_wrap = MarginContainer.new()
	side = VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_wrap.add_child(side)
	game_box.add_child(side_wrap)
	move_list = RichTextLabel.new()
	move_list.bbcode_enabled = true
	move_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	move_list.custom_minimum_size = Vector2(0, 100)
	move_list.meta_underlined = false
	move_list.add_theme_stylebox_override("normal", UI.box(UI.SURFACE, 14, 16, 14))
	move_list.meta_clicked.connect(func(meta): _goto(int(str(meta))))
	move_list.layout_direction = Control.LAYOUT_DIRECTION_LTR
	move_list.text_direction = Control.TEXT_DIRECTION_LTR
	move_list.add_theme_font_size_override("normal_font_size", 22)
	move_list.add_theme_font_size_override("bold_font_size", 22)
	side.add_child(move_list)
	side_spacer = Control.new()
	side_spacer.size_flags_vertical = Control.SIZE_FILL
	side.add_child(side_spacer)
	review_scroll = ScrollContainer.new()
	review_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	review_scroll.custom_minimum_size = Vector2(0, 100)
	side.add_child(review_scroll)
	var rv_box := VBoxContainer.new()
	rv_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv_box.add_theme_constant_override("separation", 12)
	review_scroll.add_child(rv_box)
	eval_graph = EvalGraph.new()
	eval_graph.visible = false
	eval_graph.picked.connect(func(p: int): _goto(p))
	rv_box.add_child(eval_graph)
	review_label = RichTextLabel.new()
	review_label.bbcode_enabled = true
	review_label.fit_content = true
	review_label.scroll_active = false
	review_label.visible = false
	review_label.add_theme_stylebox_override("normal", UI.box(UI.SURFACE, 14, 16, 14))
	review_label.add_theme_font_size_override("normal_font_size", 20)
	review_label.add_theme_font_size_override("bold_font_size", 20)
	rv_box.add_child(review_label)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.scroll_active = false
	info_label.custom_minimum_size = Vector2(0, 84)
	info_label.add_theme_font_size_override("normal_font_size", 24)
	info_label.add_theme_font_size_override("bold_font_size", 24)
	info_label.add_theme_stylebox_override("normal", UI.box(UI.SURFACE, 14, 16, 14))
	rv_box.add_child(info_label)

	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", UI.panel(Color("#141a2b"), 20, 6, 2, UI.LINE, 10))
	side.add_child(dock)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 2)
	dock.add_child(bar)
	var specs := [
		["menu", "Menu", _on_options_pressed],
		["flip", "Flip", func(): board_view.flipped = not board_view.flipped; _refresh_all(false)],
		["left", "", func(): _goto(view_ply - 1)],
		["right", "", func(): _goto(view_ply + 1)],
		["half", "Draw", _on_draw_pressed],
		["bolt", "Hint", _on_hint_pressed],
		["refresh", "Undo", _on_takeback_pressed],
		["flag", "Resign", _on_resign_pressed],
	]
	var labels := ["Options", "Flip", "Back", "Forward", "Draw", "Hint", "Undo", "Resign"]
	var li := 0
	for spec in specs:
		var b := Button.new()
		b.theme_type_variation = "Bar"
		b.icon = UI.icon(spec[0])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.text = tr(labels[li])
		b.clip_text = true
		li += 1
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = spec[1]
		b.pressed.connect(spec[2])
		bar.add_child(b)
		match spec[1]:
			"Draw": draw_btn = b
			"Hint": hint_btn = b
			"Undo": undo_btn = b
			"Resign": resign_btn = b

	# result overlay
	var rm := UI.modal(350)
	result_panel = rm[0]
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rm[1].add_child(rv)
	result_emblem = PanelContainer.new()
	result_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result_icon = UI.icon_rect("trophy", 56, UI.GOLD)
	result_emblem.add_child(result_icon)
	rv.add_child(result_emblem)
	result_title = UI.label("", 32, UI.TEXT, 900)
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(result_title)
	result_label = UI.label("", 18, UI.MUTED, 600)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.custom_minimum_size = Vector2(300, 0)
	rv.add_child(result_label)
	rematch_btn = _btn("Rematch", _on_rematch_pressed, true)
	rv.add_child(rematch_btn)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 10)
	for it in [["Review game", func(): result_panel.hide()], ["Copy PGN", func(): DisplayServer.clipboard_set(_pgn()); _toast(tr("PGN copied"))]]:
		var rb := _btn(it[0], it[1])
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rrow.add_child(rb)
	rv.add_child(rrow)
	rv.add_child(_btn("Menu", _on_menu_pressed))
	add_child(result_panel)

	toast_label = Label.new()
	toast_label.add_theme_stylebox_override("normal", UI.panel(Color("#232c44"), 14, 18, 10, Color(UI.GOLD, 0.5), 10))
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_label.offset_top = -120
	toast_label.visible = false
	add_child(toast_label)
	_build_options_panel()
	board_view.auto_queen = auto_queen
	board_view.show_dots = show_dots
	_build_profile_panel()
	for ci2 in 2:
		var pnl: PanelContainer = cards[ci2]["panel"]
		pnl.mouse_filter = Control.MOUSE_FILTER_STOP
		pnl.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT \
					and Rect2(Vector2.ZERO, pnl.size).has_point(ev.position):
				_show_profile(ci2))
	game_root.visible = false


func _build_options_panel() -> void:
	var m := UI.modal(340)
	opts_panel = m[0]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m[1].add_child(v)
	var t := UI.label(tr("Options"), 24, UI.TEXT, 800)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_add_toggles(v, true)
	v.add_child(_btn(tr("Leave game"), func(): opts_panel.hide(); _on_menu_pressed()))
	v.add_child(_btn(tr("Close"), func(): opts_panel.hide(), true))
	add_child(opts_panel)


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
	var sc := clampf(minf(px.x, px.y) / (480.0 if mobile else 700.0), 0.5 if mobile else 1.0, 4.0)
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
	var portrait := lsz.y > lsz.x * 1.05
	var m := 0.0 if portrait else 14.0
	_set_margins(game_root, m, top, m, bottom)
	for r in screen_roots:
		var has_nav: bool = r == menu_root or r == games_root or r == settings_root
		_set_margins(r, 16.0, top + 8.0, 16.0, bottom + (88.0 if has_nav else 8.0))
	if nav_bar:
		nav_bar.offset_bottom = -bottom
	_set_margins(side_wrap, 12.0 if portrait else 0.0, 0.0, 12.0 if portrait else 0.0, 0.0)
	var want_compact := portrait or lsz.y < 820.0
	if want_compact != compact:
		compact = want_compact
		if not classes.is_empty():
			_refresh_review()
	game_box.vertical = portrait
	move_strip.visible = portrait
	portrait_ui = portrait
	board_area.size_flags_vertical = Control.SIZE_FILL
	_layout_side(_review_shown, false)
	if portrait:
		# keep the board small enough that the clocks and the button dock stay on screen
		var reserved := 325.0 + (150.0 if _review_shown else 0.0)
		var avail := clampf(lsz.y - top - bottom - reserved, 240.0, lsz.x)
		board_area.custom_minimum_size = Vector2(0, avail)
		board_col.custom_minimum_size = Vector2.ZERO
		board_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		side_wrap.custom_minimum_size = Vector2.ZERO
		side_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		var bs := maxf(lsz.y - top - bottom - 2.0 * 76.0 - 20.0, 200.0)
		board_area.custom_minimum_size = Vector2(bs, bs)
		board_col.custom_minimum_size = Vector2(bs, 0)
		board_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		board_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side_wrap.custom_minimum_size = Vector2(360, 0)
		side_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL


## In portrait the move strip replaces the move list, and the review panel takes
## whatever height is left so that the button dock is never pushed off screen.
func _layout_side(review: bool, resize := true) -> void:
	var changed := review != _review_shown
	_review_shown = review
	if portrait_ui:
		move_list.visible = false
		side_spacer.visible = false
		review_scroll.custom_minimum_size = Vector2.ZERO
		review_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		move_list.visible = not (compact and review)
		side_spacer.visible = true
		review_scroll.custom_minimum_size = Vector2(0, 100)
		review_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL if review else Control.SIZE_FILL
	# on a phone the explanation of the current move comes first, the graph after it
	var box := info_label.get_parent()
	var order: Array = [info_label, eval_graph, review_label] if portrait_ui else [eval_graph, review_label, info_label]
	for i in order.size():
		box.move_child(order[i], i)
	if changed and resize:
		_relayout.call_deferred()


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
	var comp: String = BOTS[cpu_level][0]
	names = [player_name, comp] if color == W else [comp, player_name]
	var tc := _selected_time()
	cur_cat = time_category(tc[1], tc[2])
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
	_clear_premove()
	if new_mode == "net":
		var opk := "w" if -color == W else "b"
		opp_prof = {opk + "av": int(net_opp.get("av", 0)), opk + "cc": str(net_opp.get("cc", "")), opk + "ph": str(net_opp.get("ph", ""))}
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
	low_warned = [false, false]
	draw_btn.visible = mode != "cpu" and mode != "spectate"
	use_sf = false
	hint_btn.visible = mode == "cpu"
	undo_btn.visible = mode == "cpu"
	resign_btn.visible = mode != "spectate"
	rematch_btn.visible = mode != "spectate"
	_show("game")
	_relayout()
	_refresh_all(false)
	_sfx("notify")
	_maybe_cpu_move()


func _premove_allowed() -> bool:
	return premove_on and game_active and mode in ["cpu", "net", "online"] \
		and view_ply == sans.size() and board.turn != my_color


func _can_pick(s: int) -> bool:
	if not game_active or view_ply != sans.size() or mode == "spectate":
		return false
	var pm := _premove_allowed()
	if mode != "local" and board.turn != my_color and not pm:
		return false
	var p := board.sq[s]
	if pm:
		return p != 0 and (p > 0) == (my_color > 0)
	return p != 0 and (p > 0) == (board.turn > 0)


func _legal_from(s: int) -> PackedInt32Array:
	var res := PackedInt32Array()
	var b := board
	if _premove_allowed():
		b = board.clone()
		b.turn = my_color
		b.ep = -1
	for m in b.legal_moves():
		if (m & 63) == s:
			res.append(m)
	return res


func _clear_premove() -> void:
	pm_from = -1
	pm_to = -1
	pm_promo = 0
	board_view.premove_from = -1
	board_view.premove_to = -1
	board_view.queue_redraw()


func _run_premove() -> void:
	if pm_from < 0:
		return
	var m := ChessBoard.make_move_int(pm_from, pm_to, pm_promo)
	_clear_premove()
	if not game_active or board.turn != my_color:
		return
	for lm in board.legal_moves():
		if lm == m:
			_apply_move(m, false)
			return


func _on_options_pressed() -> void:
	opts_panel.show()


func _on_move_requested(from: int, to: int, promo: int) -> void:
	if not game_active:
		return
	var m := ChessBoard.make_move_int(from, to, promo)
	if _premove_allowed():
		pm_from = from
		pm_to = to
		pm_promo = promo
		board_view.premove_from = from
		board_view.premove_to = to
		board_view.queue_redraw()
		return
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
	if mode == "net" and Net.is_host and not Net.spec_peers.is_empty():
		Net.send_spec({"t": "spec_move", "uci": info["uci"], "wms": clock[0], "bms": clock[1]})
	view_ply = sans.size()
	_enqueue_job(fen_before, info["uci"], sans.size())
	var reason := board.result_reason()
	if reason == "":
		_sfx("check" if info["check"] else ("capture" if info["capture"] else ("castle" if info["castle"] else "move")))
	_refresh_all(true)
	if reason != "" and mode != "online":
		_end_by_rules(reason)
	elif reason == "":
		if pm_from >= 0 and board.turn == my_color:
			_run_premove.call_deferred()
		else:
			_maybe_cpu_move()


func _on_hint_pressed() -> void:
	if mode != "cpu" or not game_active or board.turn != my_color or view_ply != sans.size():
		return
	var fen := board.to_fen()
	var gid := game_id
	var ply := sans.size()
	_toast(tr("Thinking..."))
	WorkerThreadPool.add_task(func():
		var a := Analyzer.new()
		var m := a.pick_move(fen, 2)
		_on_hint_done.call_deferred(gid, ply, m))


func _on_hint_done(gid: int, ply: int, m: int) -> void:
	if gid != game_id or sans.size() != ply or m < 0:
		return
	board_view.set_hint(ChessBoard.m_from(m), ChessBoard.m_to(m))


func _on_takeback_pressed() -> void:
	if mode != "cpu" or not game_active or board.turn != my_color:
		return
	var keep := sans.size() - 2
	if keep < (0 if my_color == W else 1):
		_toast(tr("Nothing to undo"))
		return
	for arr in [sans, ucis, move_lr, checks, classes]:
		arr.resize(keep)
	for arr in [snaps, fens, evals]:
		arr.resize(keep + 1)
	board.load_fen(fens[keep])
	game_id += 1
	jobs.clear()
	_clear_premove()
	view_ply = keep
	board_view.clear_hint()
	_sfx("move")
	_refresh_all(false)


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
	_clear_premove()
	result_code = code
	result_panel.show()
	if mode == "net" and Net.is_host and not Net.spec_peers.is_empty():
		Net.send_spec({"t": "spec_end", "code": code, "headline": headline})
	rematch_btn.visible = mode != "spectate"
	rematch_btn.disabled = mode == "net" and Net.mode == Net.Mode.NONE
	rematch_btn.text = tr("New game") if mode == "online" else tr("Rematch")
	board_view.clear_selection()
	board_view.interactive = false
	var won := (code == "1-0" and my_color == W) or (code == "0-1" and my_color == B)
	var lost := (code == "1-0" and my_color == B) or (code == "0-1" and my_color == W)
	if mode == "local" or mode == "net":
		won = code != "1/2-1/2"
		lost = false
	_sfx("win" if won else ("lose" if lost else "draw"))
	rating_note = ""
	_update_local_rating(code)
	_record_game(code)
	_show_result(code, headline, won, lost)
	_refresh_all(false)


func _show_result(code: String, headline: String, won: bool, lost: bool) -> void:
	var title := "Game over"
	var icon := "flag"
	var col := UI.MUTED
	if code == "1/2-1/2":
		title = "Draw"
		icon = "half"
		col = UI.BLUE
	elif mode in ["local", "net", "spectate"] and code != "*":
		title = "White wins" if code == "1-0" else "Black wins"
		icon = "trophy"
		col = UI.GOLD
	elif won:
		title = "Victory!"
		icon = "trophy"
		col = UI.GOLD
	elif lost:
		title = "Defeat"
		col = UI.RED
	result_title.text = tr(title)
	result_title.add_theme_color_override("font_color", col if code != "*" else UI.TEXT)
	result_icon.texture = UI.icon(icon)
	result_icon.modulate = col
	result_emblem.add_theme_stylebox_override("panel", UI.box(Color(col, 0.15), 40, 16, 16))
	result_label.text = headline if rating_note == "" else "%s\n%s" % [headline, rating_note]


static func time_category(base: int, inc: int) -> String:
	if base <= 0:
		return "rapid"
	var est := base + 40 * inc
	if est < 180:
		return "bullet"
	if est < 600:
		return "blitz"
	return "rapid"


## Elo K-factor: new players move faster, strong players more slowly.
static func k_factor(games: int, rating: int) -> float:
	if games < 10:
		return 40.0
	if rating >= 2000:
		return 12.0
	if rating >= 1500:
		return 18.0
	return 24.0


## Rating change for a score (1 win, 0.5 draw, 0 loss) against an opponent.
static func elo_delta(rating: int, opp: int, score: float, games: int) -> int:
	var exp := 1.0 / (1.0 + pow(10.0, float(opp - rating) / 400.0))
	return int(round(k_factor(games, rating) * (score - exp)))


func _update_local_rating(code: String) -> void:
	if mode != "cpu" or sans.size() < 2:
		return
	var score := 0.5
	if code == "1-0":
		score = 1.0 if my_color == W else 0.0
	elif code == "0-1":
		score = 1.0 if my_color == B else 0.0
	elif code != "1/2-1/2":
		return
	var cat := cur_cat
	var opp: int = CPU_RATING[cpu_level]
	var delta := elo_delta(local_ratings[cat], opp, score, local_games[cat])
	var before_r: int = local_ratings[cat]
	local_ratings[cat] = maxi(100, local_ratings[cat] + delta)
	local_games[cat] += 1
	_save_settings()
	result_label.text += "\n%s %s: %d (%s%d)" % [tr(cat.capitalize()), tr("rating"), local_ratings[cat], "+" if delta >= 0 else "", delta]
	rating_note = "%s: %d (%+d)" % [tr(cat.capitalize()), local_ratings[cat], local_ratings[cat] - before_r]


func _refresh_setup_preview() -> void:
	if setup_preview == null:
		return
	setup_preview.visible = setup_mode == "cpu"
	if setup_mode != "cpu":
		return
	var tc := _selected_time()
	var cat := time_category(tc[1], tc[2])
	var my: int = local_ratings[cat]
	var opp: int = CPU_RATING[level_opt.selected]
	var g: int = local_games[cat]
	var w := elo_delta(my, opp, 1.0, g)
	var d := elo_delta(my, opp, 0.5, g)
	var l := elo_delta(my, opp, 0.0, g)
	setup_preview.text = "%s %s: %d\n%s %+d    %s %+d    %s %+d" % [tr(cat.capitalize()), tr("rating"), my, tr("Win"), w, tr("Draw"), d, tr("Loss"), l]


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
	if game_active and mode != "spectate":
		_confirm(tr("Leave the game? It counts as a loss in online games."), _leave)
	else:
		_leave()


func _leave() -> void:
	if mode == "spectate" and spectate_src == "online" and online.is_open():
		online.send({"t": "unwatch"})
		game_active = false
		game_id += 1
		jobs.clear()
		result_panel.hide()
		_show("online")
		return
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

const ONLINE_CATS := [
	["bullet", "Bullet", [[60, 0, "1 + 0"], [60, 1, "1 + 1"], [120, 1, "2 + 1"]]],
	["blitz", "Blitz", [[180, 0, "3 + 0"], [180, 2, "3 + 2"], [300, 0, "5 + 0"]]],
	["rapid", "Rapid", [[600, 0, "10 + 0"], [900, 10, "15 + 10"], [1800, 0, "30 + 0"]]],
]
var online_cat_lbls := {}


func _build_online() -> void:
	var sh := _screen_shell("Play online", func():
		online.close_connection()
		online_searching = false
		_show("menu"))
	online_root = sh["root"]
	var v: VBoxContainer = sh["col"]
	online_status = Label.new()
	online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	online_status.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(online_status)
	online_rating_lbl = Label.new()  # kept for compatibility, not shown
	online_tc_box = VBoxContainer.new()
	online_tc_box.add_theme_constant_override("separation", 10)
	for cat in ONLINE_CATS:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		var ic := TextureRect.new()
		ic.texture = UI.icon(cat[0])
		ic.custom_minimum_size = Vector2(30, 30)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(ic)
		var hn := Label.new()
		hn.text = cat[1]
		hn.add_theme_font_size_override("font_size", 22)
		hn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(hn)
		var hr := Label.new()
		hr.add_theme_font_size_override("font_size", 20)
		hr.add_theme_color_override("font_color", UI.GREEN)
		hr.layout_direction = Control.LAYOUT_DIRECTION_LTR
		head.add_child(hr)
		online_cat_lbls[cat[0]] = hr
		var cbox := _group(online_tc_box, "")
		cbox.add_child(head)
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 10)
		for tc in cat[2]:
			var b := _btn(tc[2], func(): _online_queue(tc[0], tc[1]))
			b.text_direction = Control.TEXT_DIRECTION_LTR
			b.custom_minimum_size = Vector2(0, 64)
			b.add_theme_font_size_override("font_size", 22)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(b)
		cbox.add_child(g)
	v.add_child(online_tc_box)
	online_cancel = _btn("Cancel search", func():
		online.send({"t": "cancel"}))
	online_cancel.visible = false
	v.add_child(online_cancel)
	v.add_child(_section(tr("Leaderboard")))
	var lbrow := HBoxContainer.new()
	lbrow.add_theme_constant_override("separation", 8)
	for cat in ONLINE_CATS:
		var lb := _btn(cat[1], func(): _lb_cat = cat[0]; online.send({"t": "leaderboard", "cat": cat[0]}))
		lb.icon = UI.icon(cat[0])
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbrow.add_child(lb)
	v.add_child(lbrow)
	v.add_child(_section(tr("Watch")))
	v.add_child(_btn(tr("Live games"), func(): online.send({"t": "live"})))
	live_list = ItemList.new()
	live_list.custom_minimum_size = Vector2(0, 220)
	live_list.add_theme_stylebox_override("panel", UI.box(UI.SURFACE, 14, 12, 12))
	live_list.add_theme_font_size_override("font_size", 18)
	live_list.item_activated.connect(func(i: int): online.send({"t": "watch", "id": str(live_list.get_item_metadata(i))}))
	live_list.visible = false
	v.add_child(live_list)
	online_lb = RichTextLabel.new()
	online_lb.bbcode_enabled = true
	online_lb.fit_content = true
	online_lb.scroll_active = false
	online_lb.visible = false
	online_lb.add_theme_stylebox_override("normal", UI.box(UI.SURFACE, 14, 16, 14))
	v.add_child(online_lb)


var _lb_cat := "blitz"


func _online_set_url(t: String) -> void:
	t = t.strip_edges()
	if t == "" or t == online.url:
		return
	online.url = t
	_save_settings()
	online.close_connection()
	_online_connect()


func _open_online() -> void:
	online_lb.visible = false
	_show("online")
	_online_connect()
	_relayout()


func _online_connect() -> void:
	online.wanted_name = player_name
	online.wanted_avatar = avatar_id
	online.wanted_country = country
	online.wanted_photo = photo_b64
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
	for cat in ["bullet", "blitz", "rapid"]:
		var lbl: Label = online_cat_lbls.get(cat)
		if lbl == null:
			continue
		if online_ratings.has(cat):
			var r: Dictionary = online_ratings[cat]
			lbl.text = "%d%s" % [int(r["r"]), "?" if r.get("prov", false) else ""]
		else:
			lbl.text = ""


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
	var color: int = int(d["color"])
	var smode := "spectate" if color == 0 else "online"
	var cur := (online_game_id == str(d["id"]) and mode == smode and game_active)
	if not cur:
		online_game_id = str(d["id"])
		spectate_src = "online"
		opp_prof = {"wav": int(d.get("wav", 0)), "bav": int(d.get("bav", 0)), "wcc": str(d.get("wcc", "")), "bcc": str(d.get("bcc", "")), "wph": str(d.get("wph", "")), "bph": str(d.get("bph", ""))}
		names = [_online_name(d["white"], int(d["wr"]), d["wprov"]), _online_name(d["black"], int(d["br"]), d["bprov"])]
		_start_game(smode, W if color >= 0 else B, int(d["base"]), int(d["inc"]))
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
		"live":
			live_list.clear()
			for g in d.get("games", []):
				live_list.add_item("%s (%d)  vs  %s (%d)   %s  -  %d" % [g["white"], int(g["wr"]), g["black"], int(g["br"]), String(g["cat"]).capitalize(), int(g["n"])])
				live_list.set_item_metadata(live_list.item_count - 1, str(g["id"]))
			if live_list.item_count == 0:
				live_list.add_item(tr("No live games right now."))
				live_list.set_item_disabled(0, true)
			live_list.visible = true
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
			if (mode == "online" or mode == "spectate") and game_active:
				if int(d["ply"]) > sans.size():
					_online_play_uci(str(d["uci"]))
				clock = [float(d["wms"]), float(d["bms"])]
				_update_clocks()
		"end":
			if (mode != "online" and mode != "spectate") or not game_active:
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
			var t := "[center][b]%s[/b][/center]\n" % tr(String(_lb_cat).capitalize())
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
	if d.has("wdelta") and mode != "spectate":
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
	board_view.interactive = game_active and mode != "spectate" and view_ply == sans.size() and (mode == "local" or board.turn == my_color or _premove_allowed())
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
		eval_graph.visible = false
		_layout_side(false)
		return
	review_label.visible = true
	eval_graph.visible = true
	_layout_side(true)
	eval_graph.set_data(evals, view_ply)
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


## Profile data (avatar id, photo, country) to show for the player of `color`.
func _profile_for(color: int) -> Dictionary:
	var mine: bool = mode != "local" and mode != "review" and mode != "spectate" and color == my_color
	if mine:
		return {"human": true, "av": avatar_id, "ph": photo_b64, "cc": country}
	if mode in ["online", "net", "spectate"]:
		var pk := "w" if color == W else "b"
		var av := int(opp_prof.get(pk + "av", 0))
		var ph := str(opp_prof.get(pk + "ph", ""))
		if av >= 1 or ph != "":
			return {"human": true, "av": clampi(av, 1, 12), "ph": ph, "cc": str(opp_prof.get(pk + "cc", ""))}
	return {"human": false, "av": 0, "ph": "", "cc": ""}


func _show_profile(i: int) -> void:
	var color: int = cards[i].get("color", 0)
	if color == 0 or mode == "local" or mode == "review":
		return
	var idx := ChessBoard.ci(color)
	var pr := _profile_for(color)
	if mode == "cpu" and color != my_color:
		prof_av.texture = load("res://assets/avatars/a%d.png" % BOTS[cpu_level][2])
	else:
		var t := _tex_from_b64(str(pr["ph"]))
		prof_av.texture = t if t else load("res://assets/avatars/a%d.png" % maxi(int(pr["av"]), 1))
	prof_name.text = str(names[idx])
	var cc: String = str(pr["cc"])
	var lines: Array = []
	if cc != "" and COUNTRY_NAMES.has(cc):
		lines.append(tr("Country") + ": " + tr(COUNTRY_NAMES[cc]))
	var rt: Label = cards[i]["rating"]
	if rt.text != "":
		lines.append(tr("Rating") + ": " + rt.text)
	lines.append(tr("Plays White") if color == W else tr("Plays Black"))
	prof_info.text = "\n".join(lines)
	prof_panel.show()


func _build_profile_panel() -> void:
	var m := UI.modal(320)
	prof_panel = m[0]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m[1].add_child(v)
	prof_av = TextureRect.new()
	prof_av.custom_minimum_size = Vector2(120, 120)
	prof_av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prof_av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prof_av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(prof_av)
	prof_name = Label.new()
	prof_name.add_theme_font_size_override("font_size", 24)
	prof_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(prof_name)
	prof_info = Label.new()
	prof_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prof_info.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(prof_info)
	v.add_child(_btn(tr("Close"), func(): prof_panel.hide(), true))
	add_child(prof_panel)


func _refresh_cards() -> void:
	var bottom_color := B if board_view.flipped else W
	for i in 2:
		var color := -bottom_color if i == 0 else bottom_color
		var idx := ChessBoard.ci(color)
		cards[i]["name"].text = str(names[idx])
		var is_cpu: bool = mode == "cpu" and color != my_color
		var mine: bool = mode != "local" and mode != "review" and color == my_color
		var avt: TextureRect = cards[i]["avatar"]
		var avp: PanelContainer = cards[i]["avpanel"]
		var pr := _profile_for(color)
		var human: bool = pr["human"]
		if human:
			var ptex := _tex_from_b64(str(pr["ph"]))
			avt.texture = ptex if ptex else load("res://assets/avatars/a%d.png" % int(pr["av"]))
			avt.modulate = Color.WHITE
			avt.custom_minimum_size = Vector2(44, 44)
			avt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			avt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			avp.add_theme_stylebox_override("panel", UI.box(Color.TRANSPARENT, 12, 0, 0))
			avp.clip_contents = true
		else:
			avt.texture = UI.icon("computer" if is_cpu else "person")
			avt.modulate = UI.MUTED
			avt.custom_minimum_size = Vector2(26, 26)
			avp.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 12, 9, 9))
		if is_cpu:
			avt.texture = load("res://assets/avatars/a%d.png" % BOTS[cpu_level][2])
			avt.modulate = Color.WHITE
			avt.custom_minimum_size = Vector2(44, 44)
			avp.add_theme_stylebox_override("panel", UI.box(Color.TRANSPARENT, 12, 0, 0))
		var cc: String = str(pr["cc"])
		var fl: TextureRect = cards[i]["flag"]
		fl.visible = cc != "" and ResourceLoader.exists("res://assets/flags/%s.png" % cc)
		if fl.visible:
			fl.texture = load("res://assets/flags/%s.png" % cc)
		var rl: Label = cards[i]["rating"]
		rl.text = ""
		if mode == "cpu":
			rl.text = "(%d)" % (local_ratings[cur_cat] if mine else CPU_RATING[cpu_level])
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
		var turn: bool = game_active and board.turn == color
		var running: bool = turn and sans.size() >= 2 and base_s > 0
		card["clock"].text = _fmt_clock(clock[ChessBoard.ci(color)])
		var low: bool = running and clock[ChessBoard.ci(color)] < 20000.0
		var cp: PanelContainer = card["clock_panel"]
		cp.visible = base_s > 0
		cp.add_theme_stylebox_override("panel", UI.box((UI.RED if low else UI.GOLD) if running else Color("#0f1424"), 12, 10, 2))
		card["clock"].add_theme_color_override("font_color", UI.INK if running else Color("#aab4cc"))
		if card.get("turn") != turn:
			card["turn"] = turn
			card["panel"].add_theme_stylebox_override("panel", _card_style(turn))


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
			var path := BoardView.piece_path(piece_set, prefix + pc)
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
	var st := ""
	var start := maxi(0, (view_ply - 8) / 2 * 2)
	for i in range(start, sans.size()):
		if i % 2 == 0:
			st += "[color=#8b8987]%d.[/color]" % (i / 2 + 1)
		var lab: String = str(sans[i])
		if i + 1 == view_ply:
			st += "[bgcolor=#4b4845][url=%d] %s [/url][/bgcolor] " % [i + 1, lab]
		else:
			st += "[url=%d]%s[/url] " % [i + 1, lab]
	move_strip.text = st
	move_list.scroll_to_line.call_deferred(maxi(move_list.get_line_count() - 1, 0))


func _refresh_info() -> void:
	var t := ""
	if view_ply == 0 and mode == "review":
		t = tr("Use the arrows to step through the game.")
	elif view_ply == 0:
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
	# Real recorded effects (lichess "sfx" set, AGPLv3+, see assets/sounds/CREDITS.md);
	# the old synthesized beeps remain as a fallback if a file is missing.
	var files := {"move": "Move", "castle": "Move", "capture": "Capture", "check": "Check",
		"win": "Victory", "lose": "Defeat", "draw": "Draw", "notify": "GenericNotify", "lowtime": "LowTime"}
	sounds = {}
	for k in files:
		var path := "res://assets/sounds/%s.ogg" % files[k]
		if ResourceLoader.exists(path):
			sounds[k] = load(path)
	var fallback := {
		"move": _synth(170.0, 0.09, 0.45, 42.0),
		"capture": _synth(120.0, 0.16, 0.65, 26.0, 1.0),
		"castle": _synth(150.0, 0.14, 0.5, 30.0),
		"check": _synth(640.0, 0.28, 0.1, 10.0, 0.6),
		"win": _synth(330.0, 0.6, 0.0, 4.0, 0.6),
		"lose": _synth(330.0, 0.6, 0.0, 4.0, 0.6),
		"draw": _synth(330.0, 0.6, 0.0, 4.0, 0.6),
		"notify": _synth(880.0, 0.12, 0.0, 22.0, 0.4),
		"lowtime": _synth(880.0, 0.12, 0.0, 22.0, 0.4),
	}
	for k in fallback:
		if not sounds.has(k):
			sounds[k] = fallback[k]
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func _sfx(sfx_name: String) -> void:
	if haptics_on and OS.has_feature("mobile") and sfx_name != "":
		Input.vibrate_handheld(14 if sfx_name == "move" else 30)
	if not sound_on or not sounds.has(sfx_name):
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[sfx_name]
			p.play()
			return
