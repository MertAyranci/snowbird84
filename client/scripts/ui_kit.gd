class_name UiKit
## Shared look of the interface: midnight glass, hot pink and cyan neon.

const INK := Color("12081f")
const TEXT := Color("f7ecff")
const SOFT := Color("b7a3d0")
const CYAN := Color("4ff0ff")
const PINK := Color("ff3f93")
const PANEL := Color(0.075, 0.035, 0.14, 0.96)
const CREAM := Color("fff4e3")
const TEAL := Color("14757c")
const CORAL := Color("ff3f93")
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
	t.set_color("font_color", "Label", TEXT)
	for st: Array in [["normal", CORAL], ["hover", Color("ff6fb0")], ["pressed", Color("d02a72")], ["disabled", Color("3a2a52")]]:
		var s := box(st[1], 6, 0, INK, 8)
		s.content_margin_left = 14
		s.content_margin_right = 14
		if st[0] != "pressed" and st[0] != "disabled": s.border_width_bottom = 3; s.border_color = Color("8f1450")
		t.set_stylebox(st[0], "Button", s)
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 6, 2, CYAN))
	t.set_font("font", "Button", font_b)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: t.set_color(k, "Button", Color("22021a"))
	t.set_color("font_disabled_color", "Button", Color("8d7aa8"))
	for c: String in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", c, box(Color("1e1036"), 5, 2, Color("5a3f86"), 8))
		t.set_stylebox("focus", c, box(Color(0, 0, 0, 0), 5, 2, CYAN, 8))
		t.set_color("font_color", c, TEXT)
		t.set_color("caret_color", c, CYAN)
		t.set_color("font_placeholder_color", c, SOFT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 10, 2, PINK, 14))
	t.set_stylebox("scroll", "VScrollBar", box(Color("2a1848"), 4, 0, INK, 3))
	t.set_stylebox("grabber", "VScrollBar", box(CYAN.darkened(0.25), 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(CYAN, 4))
	t.set_stylebox("slider", "HSlider", box(Color("2a1848"), 4, 0, INK, 3))
	t.set_stylebox("grabber_area", "HSlider", box(CORAL, 4, 0, INK, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(CORAL, 4, 0, INK, 3))
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: t.set_stylebox(st, "CheckBox", box(Color(0, 0, 0, 0), 4, 0, INK, 4))
	t.set_color("font_hover_pressed_color", "CheckBox", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", TEXT)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	return t

static func label(s: String, size := 16, c := TEXT, f: Font = null, wrap := false) -> Label:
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
		for st: Array in [["normal", Color("1f1138")], ["hover", Color("33205a")], ["pressed", Color("160a2a")]]:
			var x := box(st[1], 6, 2, CYAN.darkened(0.2), 7)
			x.content_margin_left = 12
			x.content_margin_right = 12
			b.add_theme_stylebox_override(st[0], x)
		for k: String in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(k, CYAN)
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
