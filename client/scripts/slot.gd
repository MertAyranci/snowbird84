class_name Slot
extends Control
## One inventory square: icon, count, optional price, selection.

signal picked(id: int)
var id := 0
var n := 0
var selected := false
var note := ""
var key := ""
var dark := false

static func make(i: int, count := 0, note_ := "", sz := 56) -> Slot:
	var s := Slot.new()
	s.id = i
	s.n = count
	s.note = note_
	s.custom_minimum_size = Vector2(sz, sz + (16 if note_ != "" else 0))
	if i: s.tooltip_text = Db.nm(i)
	return s

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		picked.emit(id)

func _draw() -> void:
	var s := size.x
	var r := Rect2(0, 0, s, s)
	draw_style_box(UiKit.box(Color(0.12, 0.07, 0.2, 0.78) if dark else Color("231340"), 7, 3 if selected else 2, UiKit.LEMON if selected and dark else (UiKit.CORAL if selected else (Color(1, 1, 1, 0.16) if dark else Color("4a3370")))), r)
	if key != "": draw_string(UiKit.font_b, Vector2(6, 15), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.55))
	if id == -1:
		draw_string(UiKit.font_b, Vector2(0, s * 0.62), "Fists", HORIZONTAL_ALIGNMENT_CENTER, s, 15, UiKit.CREAM)
		return
	if id == 0: return
	var p := s * 0.14
	if id > Db.SEED:
		draw_style_box(UiKit.box(Color("f6e6c2"), 4, 2, Color("a8854a")), Rect2(s * 0.2, s * 0.12, s * 0.6, s * 0.74))
		draw_texture_rect(Db.icon(id), Rect2(s * 0.3, s * 0.28, s * 0.4, s * 0.4), false)
	else: draw_texture_rect(Db.icon(id), Rect2(p, p * 0.8, s - p * 2, s - p * 2), false)
	if n > 1:
		var t := str(n)
		draw_string_outline(UiKit.font_b, Vector2(0, s - 5), t, HORIZONTAL_ALIGNMENT_RIGHT, s - 5, 14, 5, UiKit.INK)
		draw_string(UiKit.font_b, Vector2(0, s - 5), t, HORIZONTAL_ALIGNMENT_RIGHT, s - 5, 14, UiKit.CREAM)
	if note != "": draw_string(UiKit.font_b, Vector2(0, s + 14), note, HORIZONTAL_ALIGNMENT_CENTER, s, 13, UiKit.CYAN)
