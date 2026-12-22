class_name EvalGraph
extends Control
## Game-review evaluation graph (white advantage fills from the bottom).

signal picked(ply: int)

var evals: Array = []
var cur := 0


func _init() -> void:
	custom_minimum_size = Vector2(0, 90)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_data(e: Array, current: int) -> void:
	evals = e
	cur = current
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and evals.size() > 1:
		picked.emit(clampi(int(round(ev.position.x / size.x * (evals.size() - 1))), 0, evals.size() - 1))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#403d39"))
	if evals.size() < 2:
		return
	var n := evals.size() - 1
	var pts := PackedVector2Array([Vector2(0, size.y)])
	for i in evals.size():
		pts.append(Vector2(size.x * i / n, size.y * (1.0 - Analyzer.win_prob(int(evals[i])))))
	pts.append(Vector2(size.x, size.y))
	draw_colored_polygon(pts, Color("#f0f0f0"))
	draw_line(Vector2(0, size.y / 2), Vector2(size.x, size.y / 2), Color(0.5, 0.5, 0.5, 0.6), 1.0)
	var x := size.x * cur / n
	draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#81b64c"), 2.0)
