class_name UI
extends RefCounted
## Shared look: colours, icons and one Theme so every screen is consistent
## (chess.com-like dark UI, green primary button, flat cards, 3D-ish bottom edge).

const BG := Color("#302e2b")
const SURFACE := Color("#262522")
const RAISED := Color("#3c3a37")
const RAISED_EDGE := Color("#2b2926")
const GREEN := Color("#81b64c")
const GREEN_EDGE := Color("#5d8a36")
const TEXT := Color("#f0efed")
const MUTED := Color("#a7a6a2")

static var _icons := {}


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var p := "res://assets/icons/%s.png" % name
		_icons[name] = load(p) if ResourceLoader.exists(p) else null
	return _icons[name]


static func box(color: Color, radius := 12, pad_h := 16, pad_v := 12, edge := 0, edge_color := Color.TRANSPARENT) -> StyleBoxFlat:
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


static func _button_styles(t: Theme, type: String, col: Color, edge_col: Color, radius := 12, pad_h := 16, pad_v := 12, selected_col := Color.TRANSPARENT, selected_edge := Color.TRANSPARENT) -> void:
	t.set_stylebox("normal", type, box(col, radius, pad_h, pad_v, 4, edge_col))
	t.set_stylebox("hover", type, box(col.lightened(0.08), radius, pad_h, pad_v, 4, edge_col))
	t.set_stylebox("pressed", type, box(selected_col if selected_col.a > 0 else col.darkened(0.12), radius, pad_h, pad_v + 2, 2, selected_edge if selected_edge.a > 0 else edge_col))
	t.set_stylebox("hover_pressed", type, box(selected_col if selected_col.a > 0 else col.darkened(0.12), radius, pad_h, pad_v + 2, 2, selected_edge if selected_edge.a > 0 else edge_col))
	t.set_stylebox("disabled", type, box(Color("#2b2926"), radius, pad_h, pad_v, 4, Color("#242321")))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, TEXT)
	t.set_color("font_hover_color", type, Color.WHITE)
	t.set_color("font_pressed_color", type, Color.WHITE)
	t.set_color("font_hover_pressed_color", type, Color.WHITE)
	t.set_color("font_disabled_color", type, Color("#6d6b69"))
	t.set_color("icon_normal_color", type, TEXT)
	t.set_color("icon_hover_color", type, Color.WHITE)
	t.set_color("icon_pressed_color", type, Color.WHITE)
	t.set_color("icon_hover_pressed_color", type, Color.WHITE)
	t.set_color("icon_disabled_color", type, Color("#6d6b69"))
	t.set_constant("h_separation", type, 12)
	t.set_constant("icon_max_width", type, 28)


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)
	for type in ["Button", "OptionButton", "MenuButton"]:
		_button_styles(t, type, RAISED, RAISED_EDGE)
	t.set_font_size("font_size", "Button", 20)
	# primary (green)
	t.add_type("Primary")
	t.set_type_variation("Primary", "Button")
	_button_styles(t, "Primary", GREEN, GREEN_EDGE, 14, 20, 16)
	t.set_font_size("font_size", "Primary", 24)
	# selectable chip
	t.add_type("Chip")
	t.set_type_variation("Chip", "Button")
	_button_styles(t, "Chip", RAISED, RAISED_EDGE, 12, 10, 12, GREEN, GREEN_EDGE)
	# tile (mode card)
	t.add_type("Tile")
	t.set_type_variation("Tile", "Button")
	_button_styles(t, "Tile", SURFACE, Color("#1f1e1b"), 16, 12, 16)
	t.set_constant("h_separation", "Tile", 8)
	t.set_constant("icon_max_width", "Tile", 44)
	# flat, transparent (header icons)
	t.add_type("Ghost")
	t.set_type_variation("Ghost", "Button")
	for st in ["normal", "disabled", "focus"]:
		t.set_stylebox(st, "Ghost", StyleBoxEmpty.new())
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, 0.06), 12, 8, 8))
	t.set_stylebox("pressed", "Ghost", box(Color(1, 1, 1, 0.12), 12, 8, 8))
	t.set_stylebox("hover_pressed", "Ghost", box(Color(1, 1, 1, 0.12), 12, 8, 8))
	t.set_color("font_color", "Ghost", TEXT)
	t.set_color("icon_normal_color", "Ghost", TEXT)
	t.set_constant("icon_max_width", "Ghost", 30)
	# bar button (icon-only action bar)
	t.add_type("Bar")
	t.set_type_variation("Bar", "Button")
	_button_styles(t, "Bar", RAISED, RAISED_EDGE, 12, 8, 14)
	t.set_constant("icon_max_width", "Bar", 30)
	t.set_color("icon_normal_color", "Bar", Color("#d7d6d3"))

	# text input
	var le := box(SURFACE, 12, 16, 14)
	t.set_stylebox("normal", "LineEdit", le)
	var lf := box(SURFACE, 12, 16, 14)
	lf.set_border_width_all(2)
	lf.border_color = GREEN
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_stylebox("read_only", "LineEdit", le)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color("#7d7b78"))
	t.set_color("caret_color", "LineEdit", GREEN)
	t.set_color("selection_color", "LineEdit", Color(0.51, 0.71, 0.3, 0.45))

	# popups (OptionButton lists)
	t.set_stylebox("panel", "PopupMenu", box(SURFACE, 12, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(RAISED, 8, 10, 8))
	t.set_stylebox("separator", "PopupMenu", StyleBoxEmpty.new())
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)

	# dialogs
	t.set_stylebox("embedded_border", "Window", box(SURFACE, 16, 20, 20))
	t.set_stylebox("panel", "AcceptDialog", box(SURFACE, 16, 20, 20))
	t.set_color("title_color", "Window", TEXT)
	t.set_constant("title_height", "Window", 0)

	t.set_stylebox("panel", "PanelContainer", box(SURFACE, 14, 16, 14))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("default_color", "RichTextLabel", TEXT)
	return t


## A rounded card container with the standard surface look.
static func card(color := SURFACE, pad_h := 16, pad_v := 14, radius := 14) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", box(color, radius, pad_h, pad_v))
	return pc


static func icon_rect(name: String, px: int, tint := TEXT) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(name)
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
