class_name UI
extends RefCounted
## Shared look: colours, fonts, icons and one Theme so every screen is consistent
## ("night club" style: deep navy, gold accent, soft shadows, rounded cards).

const BG := Color("#0d111c")
const BG_TOP := Color("#18203a")
const SURFACE := Color("#171e30")
const RAISED := Color("#232c44")
const RAISED_EDGE := Color("#161c2d")
const LINE := Color(1, 1, 1, 0.08)
const GOLD := Color("#e8b54a")
const GOLD_EDGE := Color("#a97b22")
const INK := Color("#1b1405")       # text on gold
const GREEN := Color("#3ccf8e")
const RED := Color("#ff6b6b")
const BLUE := Color("#5aa8ff")
const PURPLE := Color("#a78bfa")
const ORANGE := Color("#ff9f5a")
const TEAL := Color("#38d0d0")
const TEXT := Color("#eef1f8")
const MUTED := Color("#8e99b3")
const FONT_PATH := "res://assets/fonts/Cairo.ttf"

static var _icons := {}
static var _fonts := {}


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var p := "res://assets/icons/%s.png" % name
		_icons[name] = load(p) if ResourceLoader.exists(p) else null
	return _icons[name]


## Cairo (Latin + Arabic) at a given weight.
static func font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		if ResourceLoader.exists(FONT_PATH):
			f.base_font = load(FONT_PATH)
			f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


static func box(color: Color, radius := 14, pad_h := 16, pad_v := 12, edge := 0, edge_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v + edge
	if edge > 0:
		s.border_width_bottom = edge
		s.border_color = edge_color
	return s


## Surface card: hairline border and a soft drop shadow.
static func panel(color := SURFACE, radius := 18, pad_h := 16, pad_v := 14, border := LINE, shadow := 8) -> StyleBoxFlat:
	var s := box(color, radius, pad_h, pad_v)
	if border.a > 0:
		s.set_border_width_all(1)
		s.border_color = border
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.28)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, 3)
	return s


static func _button_styles(t: Theme, type: String, col: Color, border: Color, radius := 14, pad_h := 16, pad_v := 10, selected_col := Color.TRANSPARENT, selected_border := Color.TRANSPARENT) -> void:
	var normal := panel(col, radius, pad_h, pad_v, border, 4)
	var hover := panel(col.lightened(0.07), radius, pad_h, pad_v, border, 4)
	var down := panel(selected_col if selected_col.a > 0 else col.darkened(0.15), radius, pad_h, pad_v,
		selected_border if selected_border.a > 0 else border, 0)
	if selected_border.a > 0:
		down.set_border_width_all(2)
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, down)
	t.set_stylebox("hover_pressed", type, down)
	t.set_stylebox("disabled", type, box(Color(col, 0.35), radius, pad_h, pad_v))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	for n in ["font_color", "icon_normal_color"]:
		t.set_color(n, type, TEXT)
	for n in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(n, type, Color.WHITE)
	t.set_color("font_disabled_color", type, Color(TEXT, 0.35))
	t.set_color("icon_disabled_color", type, Color(TEXT, 0.35))
	t.set_constant("h_separation", type, 12)
	t.set_constant("icon_max_width", type, 28)


static func _switch_icon(on: bool, mirrored := false) -> Texture2D:
	var w := 52
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := GOLD if on else Color("#39425c")
	var knob := Vector2(w - h / 2.0 if on != mirrored else h / 2.0, h / 2.0)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var cx := clampf(p.x, h / 2.0, w - h / 2.0)
			var a := clampf(h / 2.0 - p.distance_to(Vector2(cx, h / 2.0)) + 0.5, 0.0, 1.0)
			var col := Color(track, a)
			var k := clampf(h / 2.0 - 4.0 - p.distance_to(knob) + 0.5, 0.0, 1.0)
			if k > 0.0:
				col = col.lerp(Color(1, 1, 1, 1), k)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(600)
	t.default_font_size = 19
	t.set_color("font_color", "Label", TEXT)
	for type in ["Button", "OptionButton", "MenuButton"]:
		_button_styles(t, type, RAISED, LINE)
	t.set_font_size("font_size", "Button", 19)
	# primary (gold)
	t.add_type("Primary")
	t.set_type_variation("Primary", "Button")
	for st in [["normal", GOLD, 5], ["hover", GOLD.lightened(0.1), 5], ["pressed", GOLD.darkened(0.12), 2], ["hover_pressed", GOLD.darkened(0.12), 2]]:
		var s := box(st[1], 16, 20, 12, st[2], GOLD_EDGE)
		s.shadow_color = Color(GOLD, 0.22)
		s.shadow_size = 10
		s.shadow_offset = Vector2(0, 3)
		t.set_stylebox(st[0], "Primary", s)
	t.set_stylebox("disabled", "Primary", box(Color(GOLD, 0.3), 16, 20, 12))
	for n in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		t.set_color(n, "Primary", INK)
	t.set_font("font", "Primary", font(800))
	t.set_font_size("font_size", "Primary", 22)
	# selectable chip
	t.add_type("Chip")
	t.set_type_variation("Chip", "Button")
	_button_styles(t, "Chip", RAISED, LINE, 14, 10, 8, Color("#3a3326"), GOLD)
	# tile (selectable big card)
	t.add_type("Tile")
	t.set_type_variation("Tile", "Button")
	_button_styles(t, "Tile", SURFACE, LINE, 18, 14, 14, Color("#2d2a26"), GOLD)
	t.set_constant("h_separation", "Tile", 8)
	t.set_constant("icon_max_width", "Tile", 44)
	# flat, transparent (header icons, nav)
	t.add_type("Ghost")
	t.set_type_variation("Ghost", "Button")
	for st in ["normal", "disabled", "focus"]:
		t.set_stylebox(st, "Ghost", StyleBoxEmpty.new())
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, 0.05), 14, 8, 6))
	t.set_stylebox("pressed", "Ghost", box(Color(1, 1, 1, 0.1), 14, 8, 6))
	t.set_stylebox("hover_pressed", "Ghost", box(Color(1, 1, 1, 0.1), 14, 8, 6))
	t.set_color("font_color", "Ghost", TEXT)
	t.set_color("icon_normal_color", "Ghost", TEXT)
	t.set_constant("icon_max_width", "Ghost", 30)
	# game action bar button
	t.add_type("Bar")
	t.set_type_variation("Bar", "Ghost")
	for st in ["normal", "focus"]:
		t.set_stylebox(st, "Bar", box(Color.TRANSPARENT, 14, 4, 8))
	t.set_stylebox("hover", "Bar", box(Color(1, 1, 1, 0.05), 14, 4, 8))
	t.set_stylebox("pressed", "Bar", box(Color(GOLD, 0.18), 14, 4, 8))
	t.set_stylebox("hover_pressed", "Bar", box(Color(GOLD, 0.18), 14, 4, 8))
	t.set_stylebox("disabled", "Bar", box(Color.TRANSPARENT, 14, 4, 8))
	t.set_constant("icon_max_width", "Bar", 28)
	t.set_constant("h_separation", "Bar", 2)
	t.set_color("icon_normal_color", "Bar", Color("#c3cbe0"))
	t.set_color("font_color", "Bar", MUTED)
	t.set_font_size("font_size", "Bar", 13)

	# switches
	t.set_icon("checked", "CheckButton", _switch_icon(true))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false))
	t.set_icon("checked_mirrored", "CheckButton", _switch_icon(true, true))
	t.set_icon("unchecked_mirrored", "CheckButton", _switch_icon(false, true))
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(st, "CheckButton", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_color("font_hover_pressed_color", "CheckButton", Color.WHITE)

	# text input
	var le := panel(Color("#111728"), 14, 16, 10, LINE, 0)
	var lf := panel(Color("#111728"), 14, 16, 10, GOLD, 0)
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, le)
		t.set_stylebox("focus", type, lf)
		t.set_stylebox("read_only", type, le)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_placeholder_color", type, Color("#5f6a85"))
		t.set_color("caret_color", type, GOLD)
		t.set_color("selection_color", type, Color(GOLD, 0.35))

	# lists
	t.set_stylebox("panel", "ItemList", panel(SURFACE, 16, 10, 10))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	for st in ["selected", "selected_focus", "hovered"]:
		t.set_stylebox(st, "ItemList", box(RAISED, 10, 8, 6))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_constant("v_separation", "ItemList", 10)

	# popups (OptionButton lists)
	t.set_stylebox("panel", "PopupMenu", panel(SURFACE, 14, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(RAISED, 8, 10, 8))
	t.set_stylebox("separator", "PopupMenu", StyleBoxEmpty.new())
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)

	# dialogs
	t.set_stylebox("embedded_border", "Window", panel(SURFACE, 18, 20, 20))
	t.set_stylebox("panel", "AcceptDialog", box(SURFACE, 16, 20, 20))
	t.set_color("title_color", "Window", TEXT)
	t.set_constant("title_height", "Window", 0)

	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font(600))
	t.set_font("bold_font", "RichTextLabel", font(800))

	var grab := box(Color(1, 1, 1, 0.14), 4, 2, 2)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(st, "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return t


## A rounded card container with the standard surface look.
static func card(color := SURFACE, pad_h := 16, pad_v := 14, radius := 18) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", panel(color, radius, pad_h, pad_v))
	return pc


static func label(text: String, size := 19, color := TEXT, weight := 600) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font(weight))
	return l


static func icon_rect(name: String, px: int, tint := TEXT) -> TextureRect:
	var r := texture_rect(icon(name), px)
	r.modulate = tint
	return r


static func texture_rect(tex: Texture2D, px: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Icon on a tinted rounded square.
static func icon_badge(name: String, color: Color, px := 52) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", box(Color(color, 0.16), 16, 12, 12))
	var ic := icon_rect(name, px - 24, color)
	pc.add_child(ic)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


## Makes a whole card tappable: an invisible Button stacked over its content.
static func tappable(content: PanelContainer, on_tap: Callable) -> PanelContainer:
	var b := Button.new()
	for st in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.03), 18, 0, 0))
	b.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, 0.09), 18, 0, 0))
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # lets the scroll view drag
	b.pressed.connect(on_tap)
	content.add_child(b)
	return content


## Full-screen dimmed overlay with a centred card. Returns [overlay, card].
static func modal(width := 340) -> Array:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", panel(Color("#1a2236"), 26, 24, 22, Color(1, 1, 1, 0.12), 24))
	pc.custom_minimum_size = Vector2(width, 0)
	center.add_child(pc)
	overlay.hide()
	return [overlay, pc]
