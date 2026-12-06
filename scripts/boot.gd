extends Control
## First scene. Applies a downloaded update, checks GitHub for a newer one, downloads it
## with a progress bar, then starts the game. Not part of update packs (see appinfo.gd).

const MAIN_SCENE := "res://scenes/main.tscn"
const TXT := {
	"checking": ["Checking for updates...", "جارٍ التحقق من التحديثات..."],
	"downloading": ["Downloading update...", "جارٍ تنزيل التحديث..."],
	"installing": ["Installing update...", "جارٍ تثبيت التحديث..."],
	"uptodate": ["You are up to date", "لديك أحدث نسخة"],
	"offline": ["Could not check for updates", "تعذر التحقق من التحديثات"],
	"failed": ["Update failed. Starting the current version...", "فشل التحديث. سيتم تشغيل النسخة الحالية..."],
	"restart": ["Update installed. Please restart the game.", "تم تثبيت التحديث. أعد تشغيل اللعبة."],
	"newapp": ["A new app version is required. Please download it.", "يلزم تنزيل نسخة جديدة من التطبيق."],
	"quit": ["Close the game", "إغلاق اللعبة"],
	"back": ["Continue", "متابعة"],
	"open": ["Open download page", "فتح صفحة التنزيل"],
	"build": ["Build", "الإصدار"],
}

var ar := false
var manual := false
var current := 0
var remote_build := 0
var expected_sha := ""
var expected_size := 0
var http: HTTPRequest
var dl: HTTPRequest
var downloading := false
var status: Label
var detail: Label
var bar: ProgressBar
var buttons: HBoxContainer


func _t(key: String) -> String:
	return TXT[key][1 if ar else 0]


func _ready() -> void:
	var cfg := ConfigFile.new()
	var lang := OS.get_locale_language()
	if cfg.load("user://settings.cfg") == OK:
		lang = str(cfg.get_value("main", "lang", lang))
	ar = lang == "ar"
	manual = bool(Engine.get_meta("manual_update", false))
	Engine.remove_meta("manual_update")
	var mobile := OS.has_feature("mobile") or OS.get_environment("FORCE_MOBILE") != ""
	var short := float(minf(get_window().size.x, get_window().size.y))
	get_window().content_scale_factor = clampf(short / (480.0 if mobile else 700.0), 1.0, 4.0)
	_build_ui()
	current = AppInfo.apply_installed()
	detail.text = "%s %d" % [_t("build"), current]
	set_process(false)
	if bool(Engine.get_meta("boot_demo", false)):
		status.text = _t("downloading")
		bar.visible = true
		bar.value = 42
		detail.text = "4.2 / 10.0 MB"
		return
	_check()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#302e2b")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var title := Label.new()
	title.text = "♞  Chess"
	title.add_theme_font_size_override("font_size", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 20)
	v.add_child(status)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 26)
	bar.max_value = 100
	bar.show_percentage = true
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#81b64c")
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#1f1e1b")
	back.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	bar.visible = false
	v.add_child(bar)
	detail = Label.new()
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.modulate = Color(1, 1, 1, 0.6)
	v.add_child(detail)
	buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.visible = false
	v.add_child(buttons)


func _add_button(text: String, cb: Callable, primary: bool = false) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#81b64c") if primary else Color("#3c3a37")
	s.set_corner_radius_all(6)
	s.set_content_margin_all(10)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	b.pressed.connect(cb)
	buttons.add_child(b)
	buttons.visible = true


# ------------------------------------------------------------------ flow

func _check() -> void:
	status.text = _t("checking")
	http = HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_version)
	var url := "%s?t=%d" % [AppInfo.VERSION_URL, int(Time.get_unix_time_from_system())]
	if http.request(url) != OK:
		_no_update(false)


func _no_update(reached_server: bool) -> void:
	if manual:
		status.text = _t("uptodate") if reached_server else _t("offline")
		_add_button(_t("back"), _start_game, true)
	else:
		_start_game()


func _on_version(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_no_update(false)
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary:
		_no_update(false)
		return
	remote_build = int(d.get("build", 0))
	if remote_build <= current:
		_no_update(true)
		return
	if int(d.get("min_app_build", 0)) > AppInfo.APP_BUILD:
		status.text = _t("newapp")
		_add_button(_t("open"), func(): OS.shell_open(AppInfo.RELEASES_PAGE), true)
		_add_button(_t("back"), _start_game)
		return
	var key := "mobile" if (OS.get_name() == "Android" or OS.get_name() == "iOS") else "windows"
	var entry = d.get(key, null)
	if not entry is Dictionary:
		_no_update(true)
		return
	expected_sha = str(entry.get("sha256", ""))
	expected_size = int(entry.get("size", 0))
	_download(str(entry.get("url", "")))


func _download(url: String) -> void:
	DirAccess.make_dir_recursive_absolute(AppInfo.DIR)
	status.text = _t("downloading")
	bar.visible = true
	bar.value = 0
	dl = HTTPRequest.new()
	dl.download_file = AppInfo.TMP_PATH
	dl.timeout = 0.0
	add_child(dl)
	dl.request_completed.connect(_on_downloaded)
	if dl.request(url) != OK:
		_fail()
		return
	downloading = true
	set_process(true)


func _process(_delta: float) -> void:
	if not downloading:
		return
	var got := dl.get_downloaded_bytes()
	var total := dl.get_body_size()
	if total <= 0:
		total = expected_size
	if total > 0:
		bar.value = clampf(got * 100.0 / total, 0.0, 100.0)
		detail.text = "%.1f / %.1f MB" % [got / 1048576.0, total / 1048576.0]
	else:
		detail.text = "%.1f MB" % (got / 1048576.0)


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	downloading = false
	set_process(false)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	status.text = _t("installing")
	bar.value = 100
	var sha := FileAccess.get_sha256(AppInfo.TMP_PATH)
	if expected_sha == "" or sha != expected_sha:
		_fail()
		return
	if not AppInfo.install_downloaded(remote_build, sha):
		_fail()
		return
	if manual:
		status.text = _t("restart")
		bar.visible = false
		detail.text = "%s %d" % [_t("build"), remote_build]
		_add_button(_t("quit"), _quit_game, true)
	else:
		Engine.remove_meta("content_build")
		AppInfo.apply_installed()
		_start_game()


func _fail() -> void:
	downloading = false
	set_process(false)
	DirAccess.remove_absolute(AppInfo.TMP_PATH) if FileAccess.file_exists(AppInfo.TMP_PATH) else null
	status.text = _t("failed")
	bar.visible = false
	if manual:
		_add_button(_t("back"), _start_game, true)
	else:
		await get_tree().create_timer(1.5).timeout
		_start_game()


func _quit_game() -> void:
	if OS.get_name() == "Windows":
		OS.create_process(OS.get_executable_path(), [])
	get_tree().quit()


func _start_game() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
