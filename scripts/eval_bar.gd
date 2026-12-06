class_name EvalBar
extends Control
## Vertical evaluation bar like chess.com: white share at the bottom
## (flipped when the board is flipped), with the numeric evaluation.

var cp_white := 0
var flipped := false
var text := "0.0"


func _init() -> void:
	custom_minimum_size = Vector2(12, 100)


func set_eval(cp: int, label: String, is_flipped: bool) -> void:
	cp_white = cp
	text = label
	flipped = is_flipped
	queue_redraw()


func _draw() -> void:
	var wp := Analyzer.win_prob(cp_white)
	var h := size.y
	var white_h := h * wp
	var dark := Color("#403d39")
	var light := Color("#f0f0f0")
	if flipped:
		draw_rect(Rect2(0, 0, size.x, white_h), light)
		draw_rect(Rect2(0, white_h, size.x, h - white_h), dark)
	else:
		draw_rect(Rect2(0, 0, size.x, h - white_h), dark)
		draw_rect(Rect2(0, h - white_h, size.x, white_h), light)
	if size.x < 20.0:
		return
	var font := ThemeDB.fallback_font
	var fs := 12
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var white_leads := cp_white >= 0
	var at_bottom := white_leads != flipped
	var y := h - 6.0 if at_bottom else tw.y + 2.0
	var col := dark if white_leads else light
	draw_string(font, Vector2(maxf((size.x - tw.x) * 0.5, 0.0), y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
