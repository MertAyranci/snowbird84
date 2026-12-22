class_name UiKit
## Shared look of the interface: cream hotel stationery, teal ink, coral buttons.

const INK := Color("2b1a3f")
const CREAM := Color("fff4e3")
const TEAL := Color("14757c")
const CORAL := Color("ff6377")
const AQUA := Color("9be8df")
const LEMON := Color("ffd76e")
const SAND := Color("f1dcc0")
static var font: Font = _font("rubik", "500")
static var font_b: Font = _font("rubik", "700")
static var head: Font = _head()
static var script_font: Font = load("res://assets/fonts/yellowtail-latin-400-normal.woff2")
static var neon: Font = load("res://assets/fonts/monoton-latin-400-normal.woff2")
static var bubble := box(CREAM, 7, 1, INK)

static func _font(n: String, w: String) -> Font:
	var f: FontFile = load("res://assets/fonts/%s-latin-%s-normal.woff2" % [n, w])
	f.fallbacks = [load("res://assets/fonts/%s-latin-ext-%s-normal.woff2" % [n, w]), load("res://assets/fonts/%s-cyrillic-%s-normal.woff2" % [n, w])]
	return f

static func _head() -> Font:
	var f: FontFile = load("res://assets/fonts/righteous-latin-400-normal.woff2")
	f.fallbacks = [load("res://assets/fonts/righteous-latin-ext-400-normal.woff2")]
	return f

static func box(c: Color, r := 6, b := 0, bc := INK, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_border_width_all(b)
	s.border_color = bc
	s.set_content_margin_all(pad)
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 16
	t.set_color("font_color", "Label", INK)
	for st: Array in [["normal", CORAL], ["hover", Color("ff7f8f")], ["pressed", Color("d94a60")], ["disabled", Color("d9c8b8")]]:
		var s := box(st[1], 6, 0, INK, 8)
		s.content_margin_left = 14
		s.content_margin_right = 14
		if st[0] != "pressed" and st[0] != "disabled": s.border_width_bottom = 3; s.border_color = Color("b83a52")
		t.set_stylebox(st[0], "Button", s)
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 6, 2, TEAL))
	t.set_font("font", "Button", font_b)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: t.set_color(k, "Button", Color("3a0f22"))
	t.set_color("font_disabled_color", "Button", Color("8a7a70"))
	for c: String in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", c, box(Color.WHITE, 5, 2, Color("cdb79a"), 8))
		t.set_stylebox("focus", c, box(Color(0, 0, 0, 0), 5, 2, TEAL, 8))
		t.set_color("font_color", c, INK)
		t.set_color("caret_color", c, INK)
		t.set_color("font_placeholder_color", c, Color("7d6c6a"))
	t.set_stylebox("panel", "PanelContainer", box(CREAM, 10, 3, TEAL, 14))
	t.set_stylebox("scroll", "VScrollBar", box(SAND, 4, 0, INK, 3))
	t.set_stylebox("grabber", "VScrollBar", box(TEAL, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(TEAL.lightened(0.2), 4))
	t.set_stylebox("slider", "HSlider", box(SAND, 4, 0, INK, 3))
	t.set_stylebox("grabber_area", "HSlider", box(CORAL, 4, 0, INK, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(CORAL, 4, 0, INK, 3))
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_hover_color", "CheckBox", INK)
	t.set_color("font_pressed_color", "CheckBox", INK)
	return t

static func label(s: String, size := 16, c := INK, f: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if f: l.add_theme_font_override("font", f)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func button(s: String, f: Callable, quiet := false) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: Sfx.play("ui", 0.6); f.call())
	if quiet:
		for st: Array in [["normal", AQUA], ["hover", AQUA.lightened(0.3)], ["pressed", AQUA.darkened(0.15)]]:
			var x := box(st[1], 6, 0, INK, 8)
			x.content_margin_left = 12
			x.content_margin_right = 12
			b.add_theme_stylebox_override(st[0], x)
		b.add_theme_color_override("font_color", Color("0c3f44"))
		b.add_theme_color_override("font_hover_color", Color("0c3f44"))
	return b

static func edit(ph: String, w := 180, mx := 120) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = ph
	e.custom_minimum_size = Vector2(w, 40)
	e.max_length = mx
	return e

static func row(kids: Array, gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	for k: Control in kids: h.add_child(k)
	return h

static func col(kids: Array, gap := 8) -> VBoxContainer:
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	for k: Control in kids: h.add_child(k)
	return h

static func flow(gap := 6) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", gap)
	h.add_theme_constant_override("v_separation", gap)
	return h

static func scroll(c: Control, hgt: float) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size = Vector2(0, hgt)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(c)
	return s
