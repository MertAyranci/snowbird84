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
var _rank := UiKit.label("", 14, UiKit.CYAN, UiKit.font_b)
var _hit_l := UiKit.label("", 26, UiKit.LEMON, UiKit.head)
var _combo_l := UiKit.label("", 64, UiKit.PINK, UiKit.neon)
var _combo_s := UiKit.label("", 22, UiKit.CREAM, UiKit.head)
var _combo_t := 0.0
var _score := 0
var _prompt := UiKit.label("", 17, UiKit.CREAM, UiKit.font_b)
var _dead := ColorRect.new()
var _dead_l := UiKit.label("", 78, Color("ff3f5f"), UiKit.neon)
var _call := PanelContainer.new()
var _call_l := UiKit.label("", 17, UiKit.TEXT, null, true)
var _call_n := UiKit.label("", 18, UiKit.PINK, UiKit.head)
var _call_a := Avatar.new()
var _call_t := 0.0
var _story := -1
var _run: RunView
var _road := RunView.new()
var _goal := UiKit.label("", 14, UiKit.TEXT, null, true)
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
	var dark := UiKit.box(Color(0.075, 0.035, 0.14, 0.78), 8, 0, UiKit.INK, 10)
	# place and clock
	var pb := PanelContainer.new()
	pb.add_theme_stylebox_override("panel", dark)
	pb.position = Vector2(14, 14)
	pb.add_child(UiKit.col([_place, _time, _rank], 0))
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pb)
	_goal_box.position = Vector2(14, 112)
	_goal_box.custom_minimum_size = Vector2(300, 0)
	_goal_box.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.04, 0.2, 0.85), 6, 0, UiKit.PINK, 9))
	(_goal_box.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left = 4
	_goal_box.add_child(_goal)
	_goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_goal_box)
	# money and menu
	var mb := PanelContainer.new()
	mb.add_theme_stylebox_override("panel", dark)
	for l: Label in [_cash, _dirty]: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mb.add_child(UiKit.col([_cash, _dirty], 0))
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
	for d: Array in [["hp", "Health", Color("ff3f5f")], ["heat", "Heat", Color("4f8fff")]]:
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
	_widgets()
	panels.hud = self
	root.add_child(panels)
	root.add_child(_toasts)
	if DisplayServer.is_touchscreen_available(): _touch_ui(cb)
	_cover.color = Color("12063a")
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_road.auto = true
	_road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(_road)
	_cover_l.add_theme_constant_override("outline_size", 14)
	_cover_l.add_theme_color_override("font_outline_color", UiKit.INK)
	_cover_l.offset_bottom = -200
	_cover.add_child(_cover_l)
	root.add_child(_cover)
	travelling("Miami")

func _widgets() -> void:
	for l: Label in [_hit_l, _combo_l, _combo_s, _prompt]:
		l.add_theme_constant_override("outline_size", 9)
		l.add_theme_color_override("font_outline_color", UiKit.INK)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		root.add_child(l)
	_hit_l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hit_l.offset_top = 12
	for l: Label in [_combo_l, _combo_s]:
		l.anchor_left = 1; l.anchor_right = 1; l.anchor_top = 0.3; l.anchor_bottom = 0.3
		l.offset_left = -330; l.offset_right = -20
	_combo_s.offset_top = 82
	_combo_l.pivot_offset = Vector2(155, 40)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -132; _prompt.offset_bottom = -104
	_dead.color = Color(0.35, 0, 0.06, 0.6)
	_dead.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dead_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dead_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dead_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dead_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead.add_child(_dead_l)
	_dead.visible = false
	root.add_child(_dead)
	# a phone call from somebody in the story
	_call.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 8, 2, UiKit.PINK, 12))
	var face := Control.new()
	face.custom_minimum_size = Vector2(74, 84)
	face.clip_contents = true
	_call_a.position = Vector2(36, 92)
	_call_a.scale = Vector2(2.4, 2.4)
	face.add_child(_call_a)
	_call_l.custom_minimum_size = Vector2(400, 0)
	_call.add_child(UiKit.row([face, UiKit.col([_call_n, _call_l], 4)], 14))
	_call.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_call.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_call.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_call.offset_bottom = -140; _call.offset_top = -140
	_call.visible = false
	_call.gui_input.connect(func(e: InputEvent) -> void: if e is InputEventMouseButton and e.pressed: _call.visible = false)
	root.add_child(_call)

const FACES := {"Tía Rosa": {"look": {"g": 1, "hair": 0, "skin": 2}, "wear": {"top": 220, "neck": 250}}, "Mick Dunn": {"look": {"g": 0, "hair": 3, "skin": 0}, "wear": {"top": 222, "face": 240}},
	"Julian Vane": {"look": {"g": 0, "hair": 0, "skin": 1}, "wear": {"top": 221, "face": 240}}, "Sgt. Calloway": {"look": {"g": 0, "hair": 1, "skin": 3}, "wear": {"top": "cop", "hat": "cop"}}}
func ring(who: String, year: String, t: String) -> void:
	_call_n.text = "%s, %s" % [who, year]
	_call_l.text = t
	_call_l.visible_characters = 0
	_call_a.set_public(FACES.get(who, FACES["Tía Rosa"]))
	_call_t = 7.0 + t.length() * 0.05
	_call.visible = true
	_call.reset_size()
	Sfx.play("ui", 0.8)

func first_call() -> void:
	var g: Dictionary = Db.eco.story[int(game.self_.tut)] if int(game.self_.tut) < Db.eco.story.size() else {}
	if not g.is_empty(): _story = int(game.self_.tut); ring(g.who, g.year, g.text)

func prompt(t: String) -> void:
	_prompt.text = "" if t == "" else ("F   " if not DisplayServer.is_touchscreen_available() else "Tap   ") + t
	_prompt.visible = not _call.visible

func combo(c: int, n: int, how: String) -> void:
	_score = n if c <= 1 else _score + n
	_combo_l.text = "%dx" % c if c > 1 else ""
	_combo_s.text = "%s  %s" % [{"execute": "Execution", "throw": "Direct hit", "car": "Road rage", "melee": "Close up", "gun": "Shot", "fist": "Bare hands"}.get(how, ""), _score]
	_combo_t = 5.0
	_combo_l.scale = Vector2(1.7, 1.7)
	_combo_l.rotation = randf_range(-0.16, 0.16)
	create_tween().tween_property(_combo_l, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func dead(by: String) -> void:
	_dead_l.text = "YOU ARE DEAD" if by == "" else "KILLED BY " + by.to_upper()
	_dead.visible = true
	_dead.modulate.a = 1
	_combo_t = 0
	Sfx.play("dead")
	create_tween().tween_property(_dead, "modulate:a", 0.0, 0.5).set_delay(1.1).finished.connect(func() -> void: _dead.visible = false)

func banner(a: String, b: String) -> void:
	_combo_l.text = ""
	toast(b, false)
	var l := UiKit.label(a, 60, UiKit.CYAN, UiKit.neon)
	l.add_theme_constant_override("outline_size", 14)
	l.add_theme_color_override("font_outline_color", UiKit.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = 130
	Sfx.play("rank")
	create_tween().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(3.0).finished.connect(l.queue_free)

func update_hit() -> void:
	var h := game.hit
	_hit_l.visible = not h.is_empty()
	if h.is_empty(): return
	var t := maxf(0, ((h.done if h.done else Net.now()) - h.start) / 1000.0)
	_hit_l.text = "%d left     %d:%02d" % [int(h.left), int(t) / 60, int(t) % 60] if not h.done else "Clear in %d:%02d. Leave by the entrance or wait." % [int(t) / 60, int(t) % 60]

func running() -> bool:
	return _run != null

func start_run(d: Dictionary) -> void:
	panels.close()
	_run = RunView.new()
	root.add_child(_run)
	_run.begin(d)
	_run.closed.connect(func() -> void:
		_run.queue_free()
		_run = null
		Sfx.music("music_drive"))

func crew_chat(who: String, t: String) -> void:
	_log.push_color(UiKit.PINK)
	_log.add_text("[Crew] " + (who + ": " if who != "" else "") + t)
	_log.pop()
	_log.newline()

func _touch_ui(chat_box: Control) -> void:
	chat_box.offset_bottom = -170
	chat_box.offset_top = -170
	for d: Array in [["l", "<", 0.0, 24], ["r", ">", 0.0, 124], ["j", "Jump", 1.0, -110], ["p", "Hit", 1.0, -210], ["q", "Throw", 1.0, -310]]:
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
	if _call.visible:
		_call_l.visible_characters += maxi(1, int(dt * 60))
		_call_t -= dt
		if _call_t <= 0 or panels.visible: _call.visible = false
	_combo_t -= dt
	_combo_l.modulate.a = clampf(_combo_t, 0, 1)
	_combo_s.modulate.a = _combo_l.modulate.a
	_tick -= dt
	if _tick > 0 or not game.ready_: return
	_tick = 0.5
	var e: Dictionary = game.back.env
	_time.text = "%s   %s   %d°C%s" % [Db.date_of(int(Net.now() / float(Db.eco.dayMs))), Db.clock(), int(e.get("temp", 27)), "  rain" if float(e.get("rain", 0)) > 0 else ""]
	update_hit()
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
	var ranks: Array = Db.eco.ranks
	var r := 0
	while r < ranks.size() - 1 and d.respect >= ranks[r + 1][0]: r += 1
	_rank.text = "%s   %d%s respect%s" % [ranks[r][1], int(d.respect), "" if r == ranks.size() - 1 else " / %d" % int(ranks[r + 1][0]), "   " + d.crew.name if d.crew is Dictionary else ""]
	for k: String in _bars:
		_bars[k].v = d[k]
		_bars[k].t = "%s %d%s" % [_bars[k].get_meta("n"), int(d[k]), "  (paid off)" if k == "heat" and d.payroll > Net.now() else ("  WANTED" if k == "heat" and d.heat >= 25 else "")]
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
	var tale: Array = Db.eco.story
	_goal_box.visible = d.tut < tale.size()
	if _goal_box.visible:
		var g: Dictionary = tale[d.tut]
		_goal.text = "%s: %s%s" % [g.who, g.text, "  (%d/%d)" % [int(d.tutN), int(g.goal[1])] if int(g.goal[1]) > 1 else ""]
		_goal_box.reset_size()
		if _story != int(d.tut) and d.get("look") != null: _story = int(d.tut); ring(g.who, g.year, g.text)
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
	if _run: _run.queue_free(); _run = null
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
	p.add_theme_stylebox_override("panel", UiKit.box(Color("3a0a22") if bad else UiKit.PANEL, 6, 2, Color("ff4a5f") if bad else UiKit.CYAN, 9))
	p.add_child(UiKit.label(t, 16, UiKit.TEXT, UiKit.font_b))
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
	match d.kind:
		"run": start_run(d)
		"run_state": if _run: _run.state(d)
		"run_end": if _run: _run.finish(d)
		"rankup": banner(d.rank.to_upper(), "Respect. They call you %s now." % d.rank)
		_: panels.server_ui(d)

func open_map() -> void:
	panels.map()

func player_menu(id: String, n: String) -> void:
	panels.player(id, n)

func key(e: InputEventKey) -> void:
	if e.keycode == KEY_ESCAPE:
		if blocking(): panels.close()
		else: panels.menu()
		return
	if typing() or running(): return
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER: if not blocking(): open_chat()
		KEY_E, KEY_I: panels.toggle("bag")
		KEY_Y: panels.toggle("craft")
		KEY_N, KEY_M: panels.toggle("map")
		KEY_H: panels.toggle("help")
		KEY_J: Net.act("news", {"any": true})
		KEY_B: Net.act("ride")
		KEY_G: Net.act("emote", {"e": "wave"})
		KEY_F: if not blocking(): game.use_near()
		KEY_Q: if not blocking(): game.throw_held()
		KEY_C: Net.act("crew")
		KEY_T: Net.act("emote", {"e": "dance"})
		KEY_EQUAL, KEY_KP_ADD: game.set_zoom(1.12)
		KEY_MINUS, KEY_KP_SUBTRACT: game.set_zoom(1 / 1.12)
		_: if e.keycode >= KEY_0 and e.keycode <= KEY_9: pick(posmod(e.keycode - KEY_1, 10) if e.keycode != KEY_0 else 9)
