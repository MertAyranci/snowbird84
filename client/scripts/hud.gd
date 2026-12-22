class_name Hud
extends CanvasLayer
## Heads-up display: status, hotbar, chat, messages. Windows live in panels.gd.

var game: Game
var root := Control.new()
var panels := Panels.new()
var hot: Array[int] = []
var hot_i := 0
var break_mode := false
var _slots: Array[Slot] = []
var _place := UiKit.label("", 21, UiKit.CREAM, UiKit.head)
var _time := UiKit.label("", 14, Color("cfe9ef"))
var _cash := UiKit.label("", 24, Color("a9ffb8"), UiKit.head)
var _dirty := UiKit.label("", 15, Color("ffb3c4"), UiKit.font_b)
var _heat := UiKit.label("", 15, Color("8fc4ff"), UiKit.font_b)
var _goal := UiKit.label("", 15, UiKit.INK, null, true)
var _goal_box := PanelContainer.new()
var _bars := {}
var _log := RichTextLabel.new()
var _chat := UiKit.edit("Say something, then press Enter", 330, 140)
var _toasts := VBoxContainer.new()
var _hotbar := HBoxContainer.new()
var _cover := ColorRect.new()
var _cover_l := UiKit.label("", 40, UiKit.CREAM, UiKit.script_font)
var _tick := 0.0
var _touch_rects: Array[Rect2] = []

class Bar extends Control:
	var v := 100.0
	var c := Color.WHITE
	var t := ""
	func _draw() -> void:
		draw_style_box(UiKit.box(Color(0.12, 0.07, 0.2, 0.8), 6), Rect2(Vector2.ZERO, size))
		var w := (size.x - 4) * clampf(v / 100.0, 0, 1)
		if w > 6: draw_style_box(UiKit.box(c, 5), Rect2(2, 2, w, size.y - 4))
		draw_string_outline(UiKit.font_b, Vector2(0, 14), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, 4, UiKit.INK)
		draw_string(UiKit.font_b, Vector2(0, 14), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, UiKit.CREAM)

func _ready() -> void:
	layer = 10
	root.theme = UiKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var dark := UiKit.box(Color(0.12, 0.07, 0.2, 0.72), 10, 0, UiKit.INK, 10)
	# place and clock
	var pb := PanelContainer.new()
	pb.add_theme_stylebox_override("panel", dark)
	pb.position = Vector2(14, 14)
	pb.add_child(UiKit.col([_place, _time], 0))
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pb)
	_goal_box.position = Vector2(14, 92)
	_goal_box.custom_minimum_size = Vector2(300, 0)
	_goal_box.add_theme_stylebox_override("panel", UiKit.box(UiKit.LEMON, 8, 0, UiKit.INK, 10))
	_goal_box.add_child(_goal)
	_goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_goal_box)
	# money and menu
	var mb := PanelContainer.new()
	mb.add_theme_stylebox_override("panel", dark)
	for l: Label in [_cash, _dirty, _heat]: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mb.add_child(UiKit.col([_cash, _dirty, _heat], 0))
	mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mb.custom_minimum_size = Vector2(170, 0)
	var btns := UiKit.row([UiKit.button("Bag", func() -> void: panels.bag(), true), UiKit.button("Make", func() -> void: panels.craft(), true), UiKit.button("Map", open_map, true), UiKit.button("Menu", func() -> void: panels.menu(), true)], 6)
	mb.size_flags_horizontal = Control.SIZE_SHRINK_END
	btns.alignment = BoxContainer.ALIGNMENT_END
	var tr := UiKit.col([mb, btns], 8)
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -300
	tr.offset_right = -14
	tr.offset_top = 14
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)
	# hotbar
	for k in 10:
		var s := Slot.make(0, 0, "", 54)
		s.dark = true
		s.key = str((k + 1) % 10)
		s.picked.connect(func(_i: int) -> void: pick(k))
		_slots.append(s)
		_hotbar.add_child(s)
	_hotbar.add_theme_constant_override("separation", 5)
	var br := UiKit.row([], 6)
	for d: Array in [["hp", "Health", Color("ff5a6f")], ["energy", "Energy", Color("ffb63d")], ["cool", "Cool", Color("32c6d6")]]:
		var b := Bar.new()
		b.c = d[2]
		b.custom_minimum_size = Vector2(0, 19)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("n", d[1])
		_bars[d[0]] = b
		br.add_child(b)
	var bc := UiKit.col([br, _hotbar], 6)
	bc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bc.offset_bottom = -12
	bc.offset_top = -12
	bc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bc)
	# chat
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.custom_minimum_size = Vector2(330, 128)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_constant_override("outline_size", 5)
	_log.add_theme_color_override("font_outline_color", UiKit.INK)
	_log.add_theme_font_size_override("normal_font_size", 15)
	_chat.visible = false
	_chat.text_submitted.connect(_say)
	var cb := UiKit.col([_log, _chat], 6)
	cb.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	cb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cb.offset_left = 14
	cb.offset_bottom = -16
	cb.offset_top = -16
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cb)
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.offset_top = 16
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 6)
	panels.hud = self
	root.add_child(panels)
	root.add_child(_toasts)
	if DisplayServer.is_touchscreen_available(): _touch_ui(cb)
	_cover.color = Color("20113c")
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover.add_child(_cover_l)
	root.add_child(_cover)
	travelling("Miami")

func _touch_ui(chat_box: Control) -> void:
	chat_box.offset_bottom = -170
	chat_box.offset_top = -170
	for d: Array in [["l", "<", 0.0, 24], ["r", ">", 0.0, 124], ["j", "Jump", 1.0, -110], ["p", "Punch", 1.0, -210]]:
		var p := Panel.new()
		p.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.07, 0.2, 0.55), 44, 2, Color(1, 1, 1, 0.4)))
		p.anchor_left = d[2]; p.anchor_right = d[2]; p.anchor_top = 1; p.anchor_bottom = 1
		p.offset_left = d[3]; p.offset_right = d[3] + 88; p.offset_top = -170; p.offset_bottom = -82
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		var l := UiKit.label(d[1], 20, UiKit.CREAM, UiKit.font_b)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
		p.set_meta("k", d[0])
		p.add_to_group("pads")
		root.add_child(p)
	var bm := UiKit.button("Break: off", func() -> void: pass, true)
	bm.pressed.connect(func() -> void: break_mode = not break_mode; bm.text = "Break: on" if break_mode else "Break: off")
	bm.anchor_left = 1; bm.anchor_right = 1; bm.anchor_top = 1; bm.anchor_bottom = 1
	bm.offset_left = -210; bm.offset_right = -24; bm.offset_top = -222; bm.offset_bottom = -182
	root.add_child(bm)
	var cbn := UiKit.button("Chat", func() -> void: open_chat(), true)
	cbn.anchor_top = 1; cbn.anchor_bottom = 1
	cbn.offset_left = 24; cbn.offset_right = 104; cbn.offset_top = -222; cbn.offset_bottom = -182
	root.add_child(cbn)

var _fingers := {}
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if e is InputEventScreenTouch and not e.pressed: _fingers.erase(e.index)
		else: _fingers[e.index] = e.position
		for p: Control in get_tree().get_nodes_in_group("pads"):
			var on := false
			for f: Vector2 in _fingers.values(): on = on or p.get_global_rect().grow(8).has_point(f)
			game.touch[p.get_meta("k")] = on

func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0 or not game.ready_: return
	_tick = 0.5
	var e: Dictionary = game.back.env
	_time.text = "%s   %s   %d°C%s" % [Db.date_of(int(Net.now() / float(Db.eco.dayMs))), Db.clock(), int(e.get("temp", 27)), "  rain" if float(e.get("rain", 0)) > 0 else ""]
	panels.refresh_waits()

# --- state from the server -----------------------------------------------------------------
func count(id: int) -> int:
	var n := 0
	for s: Dictionary in game.self_.get("inv", []): if int(s.i) == id: n += int(s.n)
	return n

func update_self(first: bool) -> void:
	var d := game.self_
	_cash.text = Db.money(d.cash)
	_dirty.text = Db.money(d.dirty) + " dirty"
	_dirty.visible = d.dirty > 0
	_heat.text = "Heat %d%%" % int(d.heat)
	_heat.visible = d.heat >= 1
	_heat.add_theme_color_override("font_color", Color("8fc4ff") if d.heat < 25 else Color("ff8f8f"))
	for k: String in _bars:
		_bars[k].v = d[k]
		_bars[k].t = "%s %d" % [_bars[k].get_meta("n"), int(d[k])]
		_bars[k].queue_redraw()
	if first:
		hot.assign([-1])
		for s: String in str(Net.recall("hot_" + Net.me, "")).split(",", false): if int(s) > 0: hot.append(int(s))
	for k in range(hot.size() - 1, 0, -1): if count(hot[k]) == 0: hot[k] = 0
	for s: Dictionary in d.inv:
		var id := int(s.i)
		if hot.has(id) or not (Db.kind(id) in ["tool", "gun", "cropseed", "block", "bg", "deco", "platform", "door", "seed", "food"]): continue
		var at := hot.find(0, 1)
		if at > 0: hot[at] = id
		elif hot.size() < 10: hot.append(id)
	_draw_hot()
	var tuts: Array = Db.eco.tutorial
	_goal_box.visible = d.tut < tuts.size()
	if _goal_box.visible:
		var g: Dictionary = tuts[d.tut]
		_goal.text = "%s  (%d/%d)" % [g.text, int(d.tutN), int(g.goal[1])]
		_goal_box.reset_size()
	if d.look == null or not d.has("look"): panels.creator()
	panels.on_self()

func _draw_hot() -> void:
	for k in 10:
		var id := hot[k] if k < hot.size() else 0
		_slots[k].id = id
		_slots[k].n = count(id) if id > 0 else 0
		_slots[k].tooltip_text = Db.nm(id) if id > 0 else ""
		_slots[k].selected = k == hot_i
		_slots[k].queue_redraw()
	var want := hot[hot_i] if hot_i < hot.size() else 0
	if maxi(want, 0) != game.sel: game.select(want)

func pick(k: int) -> void:
	hot_i = k
	_draw_hot()
	if k < hot.size() and hot[k] > 0: Sfx.play("ui", 0.3)

func cycle(d: int) -> void:
	pick(posmod(hot_i + d, 10))

func hold(id: int) -> void:
	while hot.size() < 10: hot.append(0)
	var at := hot.find(id)
	if at < 0:
		at = hot_i if hot_i > 0 else 1
		hot[at] = id
	pick(at)
	Net.remember("hot_" + Net.me, ",".join(hot.map(func(x: int) -> String: return str(x))))

func item_action(id: int) -> void:
	match Db.kind(id):
		"food": Net.act("eat", {"i": id})
		"wear": Net.act("wear", {"i": id})
		"vehicle": Net.act("ride")
		_: panels.bag()

func update_place() -> void:
	var i := game.world.info
	_place.text = i.title + ("" if i.zone else ("  (%s)" % (i.owner if i.owner != "" else "no owner")))

func travelling(to: String) -> void:
	panels.close()
	var z: Dictionary = Db.eco.zones.get(to, {})
	_cover_l.text = "Next stop: %s" % z.get("name", to) if to != "Miami" else "Welcome to Miami"
	_cover.visible = true
	_cover.modulate.a = 1
	if to != "Miami":
		game.ready_ = false
		if not await Net.enter_world(): Net.lost.emit()

func arrived() -> void:
	update_place()
	create_tween().tween_property(_cover, "modulate:a", 0.0, 0.5).finished.connect(func() -> void: _cover.visible = false)

# --- chat and messages ---------------------------------------------------------------------
func chat(who: String, t: String) -> void:
	if who != "":
		_log.push_color(Color("ffd76e") if who != Net.uname else Color("9be8df"))
		_log.add_text(who + ": ")
		_log.pop()
		_log.push_color(UiKit.CREAM)
	else: _log.push_color(Color("ffb3c4"))
	_log.add_text(t)
	_log.pop()
	_log.newline()
	if _log.get_paragraph_count() > 60: _log.remove_paragraph(0)

func open_chat() -> void:
	_chat.visible = true
	_chat.grab_focus()

func _say(t: String) -> void:
	_chat.clear()
	_chat.visible = false
	_chat.release_focus()
	if t.strip_edges() != "": Net.send(Net.CHAT, {"t": t})

func toast(t: String, bad: bool) -> void:
	for c: Control in _toasts.get_children(): if c.get_meta("t") == t: c.queue_free()
	var p := PanelContainer.new()
	p.set_meta("t", t)
	p.add_theme_stylebox_override("panel", UiKit.box(Color("ffd9dd") if bad else UiKit.CREAM, 8, 2, UiKit.CORAL if bad else UiKit.TEAL, 9))
	p.add_child(UiKit.label(t, 16, UiKit.INK, UiKit.font_b))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(p)
	if _toasts.get_child_count() > 4: _toasts.get_child(0).queue_free()
	if bad: Sfx.play("bad", 0.5)
	elif t.begins_with("Done!"): Sfx.play("done", 0.7)
	get_tree().create_timer(2.5 + t.length() * 0.045).timeout.connect(func() -> void: if is_instance_valid(p): p.queue_free())

# --- windows -------------------------------------------------------------------------------
func typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func blocking() -> bool:
	return panels.visible

func close() -> void:
	panels.close()

func open_ui(d: Dictionary) -> void:
	panels.server_ui(d)

func open_map() -> void:
	panels.map()

func player_menu(id: String, n: String) -> void:
	panels.player(id, n)

func key(e: InputEventKey) -> void:
	if e.keycode == KEY_ESCAPE:
		if blocking(): panels.close()
		else: panels.menu()
		return
	if typing(): return
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER: if not blocking(): open_chat()
		KEY_E, KEY_I: panels.toggle("bag")
		KEY_Y: panels.toggle("craft")
		KEY_N, KEY_M: panels.toggle("map")
		KEY_H: panels.toggle("help")
		KEY_J: Net.act("news", {"any": true})
		KEY_B: Net.act("ride")
		KEY_G: Net.act("emote", {"e": "wave"})
		KEY_T: Net.act("emote", {"e": "dance"})
		KEY_EQUAL, KEY_KP_ADD: game.set_zoom(1.12)
		KEY_MINUS, KEY_KP_SUBTRACT: game.set_zoom(1 / 1.12)
		_: if e.keycode >= KEY_0 and e.keycode <= KEY_9: pick(posmod(e.keycode - KEY_1, 10) if e.keycode != KEY_0 else 9)
