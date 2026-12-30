class_name Widgets
extends RefCounted
## Small custom-drawn controls used by the home and games screens.


## Rounded card with a diagonal gradient and a large faded piece on one side.
class Hero:
	extends Control
	var colors := [Color("#f4c95d"), Color("#d99a2b"), Color("#b97a1c")]
	var art: Texture2D
	var mirrored := false
	var radius := 22.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _draw() -> void:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var w := size.x
		var h := size.y
		var corners := [Vector2(w - radius, radius), Vector2(w - radius, h - radius), Vector2(radius, h - radius), Vector2(radius, radius)]
		for c in 4:
			for i in 9:
				var a := -PI / 2.0 + c * PI / 2.0 + i * PI / 16.0
				var p: Vector2 = corners[c] + Vector2(cos(a), sin(a)) * radius
				pts.append(p)
				var t := clampf((p.x / w + p.y / h) * 0.5, 0.0, 1.0)
				cols.append(colors[0].lerp(colors[1], t * 2.0) if t < 0.5 else colors[1].lerp(colors[2], t * 2.0 - 1.0))
		draw_polygon(pts, cols)
		draw_circle(Vector2(w * (0.16 if mirrored else 0.84), h * 0.2), h * 0.75, Color(1, 1, 1, 0.08))
		if art:
			var s := h * 1.18
			var x := -s * 0.1 if mirrored else w - s * 0.92
			draw_texture_rect(art, Rect2(x, h * 0.02, s, s), false, Color(1, 1, 1, 0.92))


## Win / draw / loss proportion bar.
class RecordBar:
	extends Control
	var win := 0
	var draw_n := 0
	var loss := 0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 12)

	func _draw() -> void:
		var total := win + draw_n + loss
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.08)
		bg.set_corner_radius_all(6)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		if total == 0:
			return
		var x := 0.0
		for part in [[win, UI.GREEN], [draw_n, UI.MUTED], [loss, UI.RED]]:
			var w: float = size.x * float(part[0]) / total
			if w > 0.0:
				var s := StyleBoxFlat.new()
				s.bg_color = part[1]
				s.set_corner_radius_all(6)
				draw_style_box(s, Rect2(x, 0, maxf(w - 2.0, 4.0), size.y))
				x += w


## Rating over the last games.
class RatingChart:
	extends Control
	var values: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0, 110)

	func _draw() -> void:
		if values.size() < 2:
			return
		var lo: float = values.min() - 10.0
		var hi: float = values.max() + 10.0
		var line := PackedVector2Array()
		for i in values.size():
			line.append(Vector2(size.x * i / (values.size() - 1.0), size.y - 6.0 - (size.y - 12.0) * (float(values[i]) - lo) / (hi - lo)))
		for i in line.size() - 1:
			draw_polygon(PackedVector2Array([line[i], line[i + 1], Vector2(line[i + 1].x, size.y), Vector2(line[i].x, size.y)]),
				PackedColorArray([Color(UI.GOLD, 0.28), Color(UI.GOLD, 0.28), Color(UI.GOLD, 0.0), Color(UI.GOLD, 0.0)]))
		draw_polyline(line, UI.GOLD, 3.0, true)
		draw_circle(line[line.size() - 1], 5.0, UI.GOLD)
