class_name BoardView
extends Control
## Draws the chessboard (chess.com green theme), pieces, highlights, legal-move
## dots, coordinates, move-classification badges, and handles click / drag input.
##
## Pieces: if res://assets/pieces/<w|b><p|n|b|r|q|k>.svg (or .png) exist they are used,
## otherwise Unicode chess glyphs from a system font are drawn.

signal move_requested(from_sq: int, to_sq: int, promo: int)
signal premove_cleared

const GLYPH := {
	1: "♟︎", 2: "♞", 3: "♝", 4: "♜", 5: "♛", 6: "♚",
}
## classification -> [symbol, colour]
const CLS_STYLE := {
	"brilliant": ["!!", "#26c2a3"],
	"great": ["!", "#749bbf"],
	"best": ["★", "#81b64c"],
	"excellent": ["✓", "#81b64c"],
	"good": ["✓", "#95b776"],
	"book": ["≡", "#a88865"],
	"inaccuracy": ["?!", "#f7c631"],
	"mistake": ["?", "#ffa459"],
	"miss": ["✕", "#ff7769"],
	"blunder": ["??", "#fa412d"],
}
const PROMO_ORDER := [5, 2, 4, 3]

const THEMES := {
	"royal": ["#e4e8f3", "#6d7fae"],
	"emerald": ["#eceed4", "#4c8a68"],
	"walnut": ["#e9d1a6", "#8a5a38"],
	"graphite": ["#d5dae3", "#616b80"],
	"rose": ["#f3e1dc", "#b5737a"],
	"wood": ["#ecd7b2", "#a97c50"],
	"green": ["#ebecd0", "#739552"],
	"brown": ["#f0d9b5", "#b58863"],
	"blue": ["#dee3e6", "#8ca2ad"],
	"purple": ["#efefef", "#8877b7"],
}

var light_color := Color("#e4e8f3")
var dark_color := Color("#6d7fae")
var last_move_color := Color(1.0, 1.0, 0.2, 0.5)

var flipped := false
var interactive := false
var premove_from := -1
var show_dots := true
var auto_queen := false
var premove_to := -1
var legal_from: Callable   # (from_sq: int) -> PackedInt32Array of legal moves
var can_pick: Callable     # (sq: int) -> bool

var snap := PackedInt32Array()
var last_from := -1


func set_theme_name(n: String) -> void:
	if THEMES.has(n):
		light_color = Color(THEMES[n][0])
		dark_color = Color(THEMES[n][1])
		queue_redraw()

var last_to := -1
var check_sq := -1
var selected := -1
var targets := {}
var dragging := false
var drag_pos := Vector2.ZERO
var badge_cls := ""
var badge_sq := -1

var promo_active := false
var promo_from := -1
var promo_to := -1
var promo_color := 1

var anim_from := -1
var anim_t := 1.0

var cell := 64.0
var origin := Vector2.ZERO
var _textures := {}
var _badge_tex := {}
var _font: Font


func _init() -> void:
	snap.resize(64)
	custom_minimum_size = Vector2(240, 240)
	mouse_filter = Control.MOUSE_FILTER_STOP


var piece_set := ""


## "" = default (cburnett); otherwise a folder under res://assets/pieces/
static func piece_path(set_name: String, key: String) -> String:
	var base := "res://assets/pieces/" + (set_name + "/" if set_name != "" else "")
	return base + key + ".png"


func set_piece_set(n: String) -> void:
	piece_set = n
	for c in ["w", "b"]:
		for t in ["p", "n", "b", "r", "q", "k"]:
			var path := piece_path(n, c + t)
			if ResourceLoader.exists(path):
				_textures[c + t] = load(path)
	queue_redraw()


func _ready() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"Segoe UI Symbol", "Apple Symbols", "Noto Sans Symbols 2", "Noto Sans Symbols",
		"DejaVu Sans", "FreeSerif", "Arial Unicode MS"])
	sf.allow_system_fallback = true
	_font = sf
	set_piece_set(piece_set)
	for k in CLS_STYLE:
		var bp := "res://assets/badges/%s.png" % k
		if ResourceLoader.exists(bp):
			_badge_tex[k] = load(bp)
	resized.connect(queue_redraw)
	set_process(false)


func _process(delta: float) -> void:
	anim_t += delta / 0.12
	if anim_t >= 1.0:
		anim_t = 1.0
		set_process(false)
	queue_redraw()


# ---------------------------------------------------------------- public API

var hint_from := -1
var hint_to := -1


func set_hint(f: int, t: int) -> void:
	hint_from = f
	hint_to = t
	queue_redraw()


func clear_hint() -> void:
	hint_from = -1
	hint_to = -1
	queue_redraw()


func set_state(new_snap: PackedInt32Array, from: int, to: int, check: int, animate: bool = false) -> void:
	snap = new_snap
	hint_from = -1
	hint_to = -1
	last_from = from
	last_to = to
	check_sq = check
	selected = -1
	targets.clear()
	dragging = false
	promo_active = false
	if animate and from >= 0:
		anim_from = from
		anim_t = 0.0
		set_process(true)
	else:
		anim_t = 1.0
	queue_redraw()


func set_badge(cls: String, sq: int) -> void:
	badge_cls = cls
	badge_sq = sq
	queue_redraw()


func clear_badge() -> void:
	badge_cls = ""
	badge_sq = -1
	queue_redraw()


func clear_selection() -> void:
	selected = -1
	targets.clear()
	dragging = false
	promo_active = false
	queue_redraw()


# ---------------------------------------------------------------- geometry

func _layout() -> void:
	cell = minf(size.x, size.y) / 8.0
	origin = (size - Vector2(cell * 8.0, cell * 8.0)) / 2.0


func _sq_pos(s: int) -> Vector2:
	var f := s & 7
	var r := s >> 3
	if flipped:
		return Vector2((7 - f) * cell, r * cell)
	return Vector2(f * cell, (7 - r) * cell)


func _sq_rect(s: int) -> Rect2:
	return Rect2(origin + _sq_pos(s), Vector2(cell, cell))


func _pos_to_sq(p: Vector2) -> int:
	var local := p - origin
	if local.x < 0 or local.y < 0 or local.x >= cell * 8.0 or local.y >= cell * 8.0:
		return -1
	var col := int(local.x / cell)
	var row := int(local.y / cell)
	var f := (7 - col) if flipped else col
	var r := row if flipped else (7 - row)
	return r * 8 + f


# ---------------------------------------------------------------- drawing

func _draw_piece(p: int, rect: Rect2) -> void:
	var pt := absi(p)
	var key := ("w" if p > 0 else "b") + "pnbrqk"[pt - 1]
	if _textures.has(key):
		draw_texture_rect(_textures[key], rect, false)
		return
	var fs := int(rect.size.y * 0.86)
	var asc := _font.get_ascent(fs)
	var desc := _font.get_descent(fs)
	var pos := Vector2(rect.position.x, rect.position.y + (rect.size.y + asc - desc) * 0.5)
	var txt: String = GLYPH[pt]
	if p > 0:
		draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, int(maxf(3.0, rect.size.y * 0.07)), Color(0.08, 0.08, 0.08))
		draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, Color(1, 1, 1))
	else:
		draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, int(maxf(2.0, rect.size.y * 0.035)), Color(0.85, 0.85, 0.85, 0.9))
		draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, Color(0.1, 0.1, 0.1))


func _draw() -> void:
	_layout()
	for s in 64:
		var light := (((s >> 3) + (s & 7)) & 1) == 1
		draw_rect(_sq_rect(s), light_color if light else dark_color)
	if last_from >= 0:
		draw_rect(_sq_rect(last_from), last_move_color)
		draw_rect(_sq_rect(last_to), last_move_color)
	if selected >= 0:
		draw_rect(_sq_rect(selected), last_move_color)
	if premove_from >= 0:
		draw_rect(_sq_rect(premove_from), Color(0.85, 0.15, 0.15, 0.55))
		draw_rect(_sq_rect(premove_to), Color(0.85, 0.15, 0.15, 0.55))
	if check_sq >= 0:
		var c := _sq_rect(check_sq).get_center()
		for i in 6:
			draw_circle(c, cell * 0.52 * (1.0 - i / 6.0), Color(0.9, 0.1, 0.1, 0.22))

	# coordinates
	var cfs := int(cell * 0.19)
	for s in 64:
		var pos := _sq_pos(s)
		var light := (((s >> 3) + (s & 7)) & 1) == 1
		var col := dark_color if light else light_color
		if absf(pos.x) < 1.0:
			draw_string(_font, origin + pos + Vector2(cell * 0.05, cell * 0.2), str((s >> 3) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, col)
		if absf(pos.y - cell * 7.0) < 1.0:
			draw_string(_font, origin + pos + Vector2(cell * 0.78, cell * 0.95), String.chr(97 + (s & 7)), HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, col)

	# pieces
	for s in 64:
		var p := snap[s]
		if p == 0:
			continue
		if dragging and s == selected:
			continue
		var rect := _sq_rect(s)
		if anim_t < 1.0 and s == last_to and anim_from >= 0:
			var e := 1.0 - pow(1.0 - anim_t, 3.0)
			rect.position = _sq_rect(anim_from).position.lerp(rect.position, e)
		_draw_piece(p, rect)

	if hint_from >= 0:
		var a := _sq_rect(hint_from).get_center()
		var z := _sq_rect(hint_to).get_center()
		var dir := (z - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var col := Color(0.35, 0.65, 0.2, 0.85)
		var tip := z - dir * cell * 0.12
		var base := tip - dir * cell * 0.38
		draw_line(a + dir * cell * 0.2, base, col, cell * 0.16)
		draw_colored_polygon(PackedVector2Array([tip, base + side * cell * 0.22, base - side * cell * 0.22]), col)

	# legal-move hints
	for t in (targets if show_dots else {}):
		var c := _sq_rect(t).get_center()
		if snap[t] != 0:
			draw_arc(c, cell * 0.45, 0.0, TAU, 40, Color(0, 0, 0, 0.16), cell * 0.09, true)
		else:
			draw_circle(c, cell * 0.16, Color(0, 0, 0, 0.16))

	# classification badge on the last move's destination
	if badge_cls != "" and badge_sq >= 0 and CLS_STYLE.has(badge_cls):
		var st: Array = CLS_STYLE[badge_cls]
		var r := _sq_rect(badge_sq)
		var bd := cell * 0.34
		var bc := Vector2(r.end.x - bd * 0.16, r.position.y + bd * 0.16)
		bc.x = minf(bc.x, origin.x + cell * 8.0 - bd * 0.5)
		bc.y = maxf(bc.y, origin.y + bd * 0.5)
		if _badge_tex.has(badge_cls):
			draw_texture_rect(_badge_tex[badge_cls], Rect2(bc - Vector2(bd, bd) * 0.5, Vector2(bd, bd)), false)
		else:
			draw_circle(bc, cell * 0.2, Color(st[1]))
			var bfs := int(cell * 0.22)
			var tw := _font.get_string_size(st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, bfs)
			draw_string(_font, bc + Vector2(-tw.x * 0.5, bfs * 0.36), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, bfs, Color.WHITE)

	# dragged piece
	if dragging and selected >= 0 and snap[selected] != 0:
		var d := cell * 1.15
		_draw_piece(snap[selected], Rect2(drag_pos - Vector2(d, d) * 0.5, Vector2(d, d)))

	# promotion chooser
	if promo_active:
		draw_rect(Rect2(origin, Vector2(cell * 8.0, cell * 8.0)), Color(0, 0, 0, 0.45))
		for i in 4:
			var pr := _promo_rect(i)
			draw_rect(pr, Color(0.97, 0.97, 0.97))
			draw_rect(pr, Color(0, 0, 0, 0.25), false, 2.0)
			_draw_piece(PROMO_ORDER[i] * promo_color, pr)


func _promo_rect(i: int) -> Rect2:
	var base := _sq_pos(promo_to)
	var y := base.y + i * cell if base.y < cell * 0.5 else base.y - i * cell
	return Rect2(origin + Vector2(base.x, y), Vector2(cell, cell))


# ---------------------------------------------------------------- input

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_press(ev.position)
		else:
			_release(ev.position)
	elif ev is InputEventMouseMotion and dragging:
		drag_pos = ev.position
		queue_redraw()


func _press(pos: Vector2) -> void:
	if promo_active:
		for i in 4:
			if _promo_rect(i).has_point(pos):
				var f := promo_from
				var t := promo_to
				promo_active = false
				clear_selection()
				move_requested.emit(f, t, PROMO_ORDER[i])
				return
		promo_active = false
		clear_selection()
		return
	if not interactive:
		return
	var s := _pos_to_sq(pos)
	if premove_from >= 0 and not (can_pick.is_valid() and can_pick.call(s)) and not (selected >= 0 and targets.has(s)):
		premove_cleared.emit()
	if s < 0:
		clear_selection()
		return
	if selected >= 0 and targets.has(s):
		_attempt(selected, s)
		return
	if can_pick.is_valid() and can_pick.call(s):
		selected = s
		targets.clear()
		for m in legal_from.call(s):
			targets[(m >> 6) & 63] = true
		dragging = true
		drag_pos = pos
	else:
		clear_selection()
	queue_redraw()


func _release(pos: Vector2) -> void:
	if not dragging:
		return
	dragging = false
	var s := _pos_to_sq(pos)
	if s >= 0 and s != selected and targets.has(s):
		_attempt(selected, s)
	elif s != selected:
		clear_selection()
	queue_redraw()


func _attempt(from: int, to: int) -> void:
	var needs_promo := false
	for m in legal_from.call(from):
		if ((m >> 6) & 63) == to and ((m >> 12) & 7) != 0:
			needs_promo = true
			break
	if needs_promo and auto_queen:
		clear_selection()
		move_requested.emit(from, to, 5)
		return
	if needs_promo:
		promo_active = true
		promo_from = from
		promo_to = to
		promo_color = 1 if snap[from] > 0 else -1
		dragging = false
		queue_redraw()
		return
	clear_selection()
	move_requested.emit(from, to, 0)
