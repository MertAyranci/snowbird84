class_name Panels
extends Control
## Every window in the game. Each one only shows state and sends requests; the server decides.

var hud: Hud
var kind := ""
var data := {}
var _box := PanelContainer.new()
var _title := UiKit.label("", 26, UiKit.CREAM, UiKit.head)
var _body := VBoxContainer.new()
var _head := PanelContainer.new()
var _x: Button
var _redraw := Callable()
var _craft_until := 0
var _sel := 0
var _qty := 1
var _issue := 0

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.05, 0.2, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e: InputEvent) -> void: if e is InputEventMouseButton and e.pressed and kind != "creator" and kind != "trade": close())
	add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	var st := UiKit.box(UiKit.CREAM, 12, 3, UiKit.TEAL, 0)
	st.shadow_color = Color(0.1, 0.05, 0.2, 0.5)
	st.shadow_size = 14
	_box.add_theme_stylebox_override("panel", st)
	cc.add_child(_box)
	var hs := UiKit.box(UiKit.TEAL, 0, 0, UiKit.INK, 10)
	hs.corner_radius_top_left = 8
	hs.corner_radius_top_right = 8
	hs.border_width_bottom = 4
	hs.border_color = UiKit.CORAL
	hs.content_margin_left = 18
	_head.add_theme_stylebox_override("panel", hs)
	_x = UiKit.button("Close", close)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(UiKit.row([_title, _x]))
	var m := MarginContainer.new()
	for s: String in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + s, 18)
	_body.add_theme_constant_override("separation", 12)
	m.add_child(_body)
	_box.add_child(UiKit.col([_head, m], 0))

func show_panel(k: String, title: String, w: float, build: Callable) -> void:
	kind = k
	_title.text = title
	_x.visible = k != "creator"
	_redraw = build
	_box.custom_minimum_size.x = minf(w, get_viewport_rect().size.x - 20)
	redraw()
	visible = true

func redraw() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_redraw.call()
	_box.reset_size()

func close() -> void:
	if not visible: return
	if kind == "trade": Net.act("trade", {"op": "cancel"})
	if kind == "ask" and data.has("from"): Net.act("answer", {"what": data.what, "yes": false})
	visible = false
	kind = ""
	var f := get_viewport().gui_get_focus_owner()
	if f: f.release_focus()

func toggle(k: String) -> void:
	if visible and kind == k: close()
	elif not visible or kind in ["bag", "craft", "map", "help", "menu"]: call(k)

func on_self() -> void:
	if visible and kind in ["bag", "craft", "shop", "smuggle", "bank", "launder", "safe", "menu"]:
		var f := get_viewport().gui_get_focus_owner()
		if f is LineEdit and _box.is_ancestor_of(f): return
		redraw()

func me() -> Dictionary:
	return hud.game.self_

func add(c: Control) -> Control:
	_body.add_child(c)
	return c

func say(t: String, size := 16, c := UiKit.INK) -> Label:
	return add(UiKit.label(t, size, c, null, true))

func qty(mx: int, f: Callable) -> HBoxContainer:
	_qty = clampi(_qty, 1, maxi(1, mx))
	var l := UiKit.label(str(_qty), 22, UiKit.INK, UiKit.font_b)
	l.custom_minimum_size.x = 56
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var r := UiKit.row([])
	for d: Array in [["-10", -10], ["-1", -1], ["", 0], ["+1", 1], ["+10", 10], ["All", 99999]]:
		if d[1] == 0: r.add_child(l); continue
		r.add_child(UiKit.button(d[0], func() -> void:
			_qty = clampi(_qty + d[1], 1, maxi(1, mx))
			l.text = str(_qty)
			f.call(), true))
	return r

func grid(list: Array, pick_: Callable, chosen := 0, h := 0.0) -> void:
	var g := UiKit.flow()
	for s: Array in list:
		var v := Slot.make(int(s[0]), int(s[1]), s[2] if s.size() > 2 else "")
		v.selected = int(s[0]) == chosen
		v.picked.connect(func(i: int) -> void: Sfx.play("ui", 0.4); pick_.call(i))
		g.add_child(v)
	if list.is_empty(): g.add_child(UiKit.label("Nothing here yet.", 16, Color("7d6c6a")))
	if h > 0: add(UiKit.scroll(g, h))
	else: add(g)

func merged(inv: Array) -> Array:
	var by := {}
	for s: Dictionary in inv: by[int(s.i)] = by.get(int(s.i), 0) + int(s.n)
	var o: Array = []
	for k: int in by: o.append([k, by[k]])
	return o

# --- bag, crafting, help -------------------------------------------------------------------
func bag() -> void:
	show_panel("bag", "Your bag", 660, func() -> void:
		var d := me()
		grid(merged(d.inv), func(i: int) -> void: _sel = i; _qty = 1; redraw(), _sel, 210)
		if _sel and hud.count(_sel):
			var it := Db.item(_sel)
			var k: String = it.kind
			var n := hud.count(_sel)
			var t := "%s  x%d" % [it.name, n]
			if it.has("food"): t += "   restores %d energy" % int(it.food)
			if it.get("spoil", false): t += ", spoils after three days"
			if k == "contraband": t += "   sell it at the port"
			if k == "seed": t += "   plant on solid ground, or on a sapling to splice"
			if k == "vehicle": t += "   ride with B, trunk of %d" % int(it.trunk)
			add(UiKit.label(t, 17, UiKit.TEAL, UiKit.font_b, true))
			var r := UiKit.flow(8)
			if k in ["tool", "gun", "block", "bg", "deco", "platform", "door", "seed", "cropseed", "food"]: r.add_child(UiKit.button("Hold", func() -> void: hud.hold(_sel); close()))
			if k == "food": r.add_child(UiKit.button("Eat", func() -> void: Net.act("eat", {"i": _sel})))
			if it.has("food") and k != "food": r.add_child(UiKit.button("Eat one", func() -> void: Net.act("eat", {"i": _sel})))
			if k == "wear": r.add_child(UiKit.button("Wear", func() -> void: Net.act("wear", {"i": _sel})))
			if k == "vehicle" and not it.has("boat") and not it.has("plane"): r.add_child(UiKit.button("Ride", func() -> void: Net.act("ride"); close()))
			if _sel == 270: r.add_child(UiKit.button("Call", func() -> void: Net.act("phone")))
			r.add_child(UiKit.button("Drop", func() -> void: Net.act("drop", {"i": _sel, "n": _qty}), true))
			r.add_child(UiKit.button("Throw away", func() -> void: Net.act("trash", {"i": _sel, "n": _qty}), true))
			if _cap() and k != "vehicle": r.add_child(UiKit.button("To trunk", func() -> void: Net.act("trunk", {"i": _sel, "n": _qty}), true))
			r.add_child(UiKit.button("At risk: yes" if int(d.risk) == _sel else "At risk: no", func() -> void: Net.act("risk", {"i": 0 if int(d.risk) == _sel else _sel}), true))
			add(r)
			add(qty(n, func() -> void: pass))
		else: say("Pick an item to use it. If you are knocked out, you only drop one piece of the item you mark as at risk.", 15, Color("6b5a5e"))
		var w: Dictionary = d.wear
		if not w.is_empty():
			add(UiKit.label("Wearing (click to take off)", 15, UiKit.TEAL, UiKit.font_b))
			var g := UiKit.flow()
			for s: String in w:
				var v := Slot.make(int(w[s]), 1, "", 48)
				v.picked.connect(func(_i: int) -> void: Net.act("wear", {"slot": s}))
				g.add_child(v)
			add(g)
		if _cap():
			add(UiKit.label("Trunk, %d of %d spaces (click to take out)" % [(d.trunk as Array).size(), _cap()], 15, UiKit.TEAL, UiKit.font_b))
			grid(merged(d.trunk), func(i: int) -> void: Net.act("trunk", {"i": i, "n": _in(d.trunk, i), "out": true})))

func _in(a: Array, id: int) -> int:
	var n := 0
	for s: Dictionary in a: if int(s.i) == id: n += int(s.n)
	return n

func _cap() -> int:
	var c := 0
	for s: Dictionary in me().inv: c = maxi(c, int(Db.item(int(s.i)).get("trunk", 0)))
	return c

func craft() -> void:
	show_panel("craft", "Make something", 640, func() -> void:
		var v := UiKit.col([], 6)
		var rs: Array = Db.eco.recipes
		var order := range(rs.size())
		order.sort_custom(func(a: int, b: int) -> bool: return int(_can(rs[a])) > int(_can(rs[b])) if _can(rs[a]) != _can(rs[b]) else a < b)
		for k: int in order:
			var r: Dictionary = rs[k]
			var ok := _can(r)
			var parts: Array[String] = []
			for q: Array in r.in: parts.append("%d/%d %s" % [mini(hud.count(int(q[0])), int(q[1])), int(q[1]), Db.nm(int(q[0]))])
			var b := UiKit.button("Make", func() -> void: Net.act("craft", {"r": k}))
			b.disabled = not ok or Time.get_ticks_msec() < _craft_until
			var s := Slot.make(int(r.out[0]), int(r.out[1]), "", 46)
			v.add_child(UiKit.row([s, UiKit.col([UiKit.label(Db.nm(int(r.out[0])) + ("   (cafe kitchen, %d s)" % int(r.secs) if r.has("at") else ""), 16, UiKit.INK, UiKit.font_b), UiKit.label(", ".join(parts), 14, Color("5e4c56"), null, true)], 0), b], 12))
			v.get_child(-1).get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add(UiKit.scroll(v, 420)))

func _can(r: Dictionary) -> bool:
	for q: Array in r.in: if hud.count(int(q[0])) < int(q[1]): return false
	return true

func refresh_waits() -> void:
	if visible and kind == "craft" and _craft_until and Time.get_ticks_msec() > _craft_until: _craft_until = 0; redraw()

func help() -> void:
	show_panel("help", "How to get by", 700, func() -> void:
		var v := UiKit.col([], 9)
		for q: Array in [["Move", "A and D walk, W jumps, S drops through a platform."], ["Hands", "Left click uses what you hold. Hold right click, or Space, to punch, break and harvest."], ["Keys", "E bag, Y make, N map, J newspaper, B ride, G wave, T dance, Enter chat, + and - zoom, 1 to 0 choose an item."],
			["Farm", "Till farm dirt in Little Havana with the hoe, plant seeds, wait, harvest, sell at the Produce Market."], ["Eat", "Travel, digging and chopping cost energy. Food brings it back, at most two meals every ten minutes. It spoils on the third day."],
			["Cool", "Above 50 cool, shops pay you ten percent more. At zero you stop recovering energy. Relax in your own style: dance floor, beach lounger or domino table."],
			["Timber and hides", "Chop cypress in the Everglades and sell at the Boatyard. Gators, boars and hired guns carry a bounty, paid at the courthouse."], ["Treasure", "Dig under the Florida Keys with a pickaxe. Silver, doubloons, emeralds and the odd buried bale."],
			["The other business", "Buy from the Contact in the Keys, sell to the Man in the White Suit at the port. It pays dirty cash and raises your heat. Above 25 heat the police come looking. Get caught and you lose the goods and half the dirty cash."], ["Clean money", "Suds Coin Laundry takes a 35% cut. A Money Counter on your own lot takes 12%."],
			["Your own lot", "Open the map and type any name to go there. Place a Land Deed to own it. Type /access Name to let a friend build. The deed also handles handshake deals, where a friend works your land for a share."],
			["Seeds and splicing", "Blocks sometimes drop seeds. Plant one, then plant a different one on the same sapling to discover new blocks."], ["Friends", "Click a player to trade or duel."]]:
			var a := UiKit.label(q[0], 16, UiKit.TEAL, UiKit.font_b)
			a.custom_minimum_size.x = 150
			a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(UiKit.row([a, UiKit.label(q[1], 16, UiKit.INK, null, true)], 12))
		add(UiKit.scroll(v, 460)))

func menu() -> void:
	show_panel("menu", "Snowbird '84", 460, func() -> void:
		for q: Array in [["Music", true], ["Sounds", false]]:
			var s := HSlider.new()
			s.max_value = 1
			s.step = 0.05
			s.value = Sfx.music_vol if q[1] else Sfx.sound_vol
			s.custom_minimum_size = Vector2(230, 26)
			s.value_changed.connect(func(x: float) -> void: Sfx.set_volumes(x if q[1] else Sfx.music_vol, Sfx.sound_vol if q[1] else x))
			var l := UiKit.label(q[0], 17, UiKit.INK, UiKit.font_b)
			l.custom_minimum_size.x = 100
			add(UiKit.row([l, s]))
		var r := UiKit.flow(8)
		r.add_child(UiKit.button("Full screen", func() -> void:
			var f := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if f else DisplayServer.WINDOW_MODE_FULLSCREEN), true))
		r.add_child(UiKit.button("How to play", help, true))
		r.add_child(UiKit.button("Richest in town", rich, true))
		r.add_child(UiKit.button("Newspaper", func() -> void: Net.act("news", {"any": true}), true))
		r.add_child(UiKit.button("Sign out", func() -> void: Net.logout(); get_tree().reload_current_scene()))
		add(r)
		say("The game keeps running while this menu is open. Weather data by Open-Meteo.com (CC BY 4.0). Cash and dice are pretend; nothing here can be bought or cashed out.", 14, Color("5e4c56")))

func rich() -> void:
	var c := await Net.city()
	show_panel("rich", "Richest in town", 420, func() -> void:
		var k := 0
		for r: Dictionary in c.get("rich", []):
			k += 1
			var l := UiKit.label("%d.  %s" % [k, r.name], 18, UiKit.INK, UiKit.font_b)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			add(UiKit.row([l, UiKit.label(Db.money(r.v), 18, UiKit.TEAL, UiKit.font_b)]))
		if k == 0: say("Nobody has made their name yet."))

# --- first visit ---------------------------------------------------------------------------
var _c := {"g": 0, "hair": 1, "skin": 1, "style": "beach"}
func creator() -> void:
	if kind == "creator": return
	show_panel("creator", "Who just got off the bus?", 640, func() -> void:
		var pv := Control.new()
		pv.custom_minimum_size = Vector2(170, 230)
		var a := Avatar.new()
		a.position = Vector2(85, 150)
		a.scale = Vector2(3.2, 3.2)
		pv.add_child(a)
		a.set_public({"name": "", "look": _c, "wear": {"top": 222}})
		var v := UiKit.col([], 10)
		v.add_child(_pick("Look", ["Slick", "Big hair"], [0, 1], "g"))
		for q: Array in [["Hair", "hair", Db.HAIR], ["Skin", "skin", Db.SKIN]]:
			var r := UiKit.row([UiKit.label(q[0], 16, UiKit.INK, UiKit.font_b)], 6)
			r.get_child(0).custom_minimum_size.x = 60
			for k in (q[2] as Array).size():
				var b := Button.new()
				b.custom_minimum_size = Vector2(36, 36)
				for st: String in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UiKit.box(q[2][k], 18, 3, UiKit.CORAL if _c[q[1]] == k else Color("cdb79a")))
				b.pressed.connect(func() -> void: _c[q[1]] = k; redraw())
				r.add_child(b)
			v.add_child(r)
		v.add_child(UiKit.label("How do you keep your cool? This stays with you.", 16, UiKit.INK, UiKit.font_b, true))
		v.add_child(_pick("", ["Disco", "Beach", "Cafe"], ["disco", "beach", "cafe"], "style"))
		v.add_child(UiKit.label({"disco": "You unwind on a dance floor.", "beach": "You unwind on a beach lounger.", "cafe": "You unwind over dominoes."}[_c.style], 15, Color("5e4c56")))
		v.add_child(UiKit.button("Step into the sun", func() -> void: Net.act("look", _c.duplicate()); kind = ""; visible = false; Sfx.play("done")))
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add(UiKit.row([pv, v], 18)))

func _pick(t: String, names: Array, vals: Array, k: String) -> HBoxContainer:
	var r := UiKit.row([], 6)
	if t != "":
		var l := UiKit.label(t, 16, UiKit.INK, UiKit.font_b)
		l.custom_minimum_size.x = 60
		r.add_child(l)
	for i in names.size(): r.add_child(UiKit.button(names[i], func() -> void: _c[k] = vals[i]; redraw(), _c[k] != vals[i]))
	return r

# --- map -----------------------------------------------------------------------------------
class MapView extends Control:
	var here := ""
	var pop := {}
	signal go(z: String)
	var _hover := ""
	func _init() -> void: custom_minimum_size = Vector2(700, 400)
	func at(z: String) -> Vector2: return Vector2(float(Db.eco.zones[z].at[0]) / 100.0 * size.x, float(Db.eco.zones[z].at[1]) / 100.0 * size.y)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouse:
			_hover = ""
			for z: String in Db.eco.zones: if at(z).distance_to(e.position) < 30: _hover = z
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover != "" else Control.CURSOR_ARROW
			queue_redraw()
			if e is InputEventMouseButton and e.pressed and _hover != "": go.emit(_hover)
	func _pts(a: Array) -> PackedVector2Array:
		var o := PackedVector2Array()
		for k in range(0, a.size(), 2): o.append(Vector2(a[k] / 100.0 * size.x, a[k + 1] / 100.0 * size.y))
		return o
	func _draw() -> void:
		draw_style_box(UiKit.box(Color("7fd3d6"), 10), Rect2(Vector2.ZERO, size))
		for k in 9: draw_arc(Vector2(size.x * (0.93 - k % 3 * 0.03), size.y * (0.12 + k * 0.1)), 9, PI, TAU, 10, Color(1, 1, 1, 0.45), 2)
		var land := _pts([2, 0, 72, 0, 74, 18, 73, 34, 70, 50, 66, 62, 58, 72, 44, 74, 30, 70, 16, 74, 6, 66, 2, 48])
		draw_colored_polygon(land, Color("f6dfb0"))
		draw_colored_polygon(_pts([2, 20, 28, 22, 34, 44, 34, 68, 30, 70, 16, 74, 6, 66, 2, 48]), Color("a9cf8f"))
		draw_colored_polygon(_pts([77, 22, 88, 20, 87, 36, 82, 56, 77, 60, 75, 40]), Color("f6dfb0"))
		for k in 6: draw_circle(Vector2(size.x * (0.56 - k * 0.055), size.y * (0.82 + k * 0.022)), 13 - k, Color("f6dfb0"))
		for z: String in Db.eco.zones:
			for r: String in Db.eco.zones[z].roads: if z < r: draw_dashed_line(at(z), at(r), Color("a8654a"), 3, 8)
		for z: String in Db.eco.zones:
			var p := at(z)
			var on := z == here
			draw_circle(p, 17 if z == _hover else 14, UiKit.INK)
			draw_circle(p, 13 if z == _hover else 11, Color("52c46a") if on else UiKit.CORAL)
			var n := int(pop.get(z, 0))
			if n: draw_string(UiKit.font_b, p + Vector2(-20, 5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 40, 14, UiKit.INK)
			var t: String = Db.eco.zones[z].name
			draw_string_outline(UiKit.font_b, p + Vector2(-90, 32), t, HORIZONTAL_ALIGNMENT_CENTER, 180, 15, 6, UiKit.CREAM)
			draw_string(UiKit.font_b, p + Vector2(-90, 32), t, HORIZONTAL_ALIGNMENT_CENTER, 180, 15, UiKit.INK)
		draw_string(UiKit.script_font, Vector2(20, 44), "Greater Miami", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UiKit.TEAL)

func map() -> void:
	var mv := MapView.new()
	var w := hud.game.world.info
	mv.here = w.name if w.zone else ""
	mv.go.connect(func(z: String) -> void: Net.act("travel", {"to": z}))
	show_panel("map", "Where to?", 740, func() -> void:
		add(mv)
		say("Click a stop to travel. Dashed lines are roads, and each trip costs a little energy. Numbers show how many people are there.", 14, Color("5e4c56"))
		var e := UiKit.edit("Name of a lot, for example TIKIBAR", 300, 16)
		var go := func(_t := "") -> void: if e.text.strip_edges() != "": Net.act("travel", {"to": e.text})
		e.text_submitted.connect(go)
		add(UiKit.row([e, UiKit.button("Go to lot", go), UiKit.label("New names become empty land.", 14, Color("5e4c56"))]))
		if not (me().get("lots", []) as Array).is_empty():
			var f := UiKit.flow(6)
			f.add_child(UiKit.label("Your lots:", 16, UiKit.INK, UiKit.font_b))
			for l: String in me().lots: f.add_child(UiKit.button(l, func() -> void: Net.act("travel", {"to": l}), true))
			add(f))
	var c := await Net.city()
	if is_instance_valid(mv): mv.pop = c.get("pop", {}); mv.queue_redraw()

# --- other players -------------------------------------------------------------------------
func player(id: String, n: String) -> void:
	show_panel("player", n, 420, func() -> void:
		add(UiKit.button("Offer a trade", func() -> void: Net.act("ask", {"id": id, "what": "trade"}); close()))
		var e := UiKit.edit("Stake in dollars", 170, 6)
		add(UiKit.row([e, UiKit.button("Challenge to a duel", func() -> void: Net.act("ask", {"id": id, "what": "duel", "n": int(e.text)}); close(), true)]))
		say("The loser pays the stake. You can only be hurt by other players in a duel you accepted.", 14, Color("5e4c56")))

var _offer := {}
func trade() -> void:
	show_panel("trade", "Trade with " + data.with, 720, func() -> void:
		var L := UiKit.col([UiKit.label("You give" + ("  (ready)" if data.mine.ok else ""), 17, UiKit.TEAL, UiKit.font_b)], 6)
		var R := UiKit.col([UiKit.label("%s gives%s" % [data.with, "  (ready)" if data.theirs.ok else ""], 17, UiKit.TEAL, UiKit.font_b)], 6)
		for q: Array in [[L, data.mine], [R, data.theirs]]:
			var f := UiKit.flow()
			f.custom_minimum_size = Vector2(320, 120)
			for s: Dictionary in q[1].items:
				var v := Slot.make(int(s.i), int(s.n))
				if q[0] == L: v.picked.connect(func(i: int) -> void: _offer.erase(i); _send_offer(data.mine.cash))
				f.add_child(v)
			q[0].add_child(f)
			q[0].add_child(UiKit.label("and " + Db.money(q[1].cash), 18, UiKit.INK, UiKit.font_b))
			q[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add(UiKit.row([L, R], 20))
		add(UiKit.label("Click items to add them, ten at a time with Shift", 14, Color("5e4c56")))
		grid(merged(me().inv), func(i: int) -> void: _offer[i] = mini(hud.count(i), int(_offer.get(i, 0)) + (10 if Input.is_key_pressed(KEY_SHIFT) else 1)); _send_offer(data.mine.cash), 0, 130)
		var e := UiKit.edit("Dollars", 120, 9)
		var ok := UiKit.button("Accept", func() -> void: Net.act("trade", {"op": "ok", "saw": [data.theirs.items.map(func(s: Dictionary) -> Array: return [int(s.i), int(s.n)]), int(data.theirs.cash)]}))
		ok.disabled = data.mine.ok
		add(UiKit.row([e, UiKit.button("Set cash", func() -> void: _send_offer(int(e.text)), true), ok, UiKit.button("Cancel", close, true)])))

func _send_offer(cash: float) -> void:
	var a: Array = []
	for i: int in _offer: a.append({"i": i, "n": _offer[i]})
	Net.act("trade", {"op": "offer", "items": a, "cash": int(cash)})

# --- windows the server opens --------------------------------------------------------------
func server_ui(d: Dictionary) -> void:
	if kind == "creator": return
	if d.kind in ["shop", "smuggle"] and kind != d.kind: _sel = 0; _qty = 1
	if d.kind == "craft_wait": _craft_until = Time.get_ticks_msec() + int(d.secs * 1000); on_self(); return
	if d.kind == "trade" and kind != "trade": _offer = {}
	if d.kind == "trade_end":
		if kind == "trade": kind = ""; visible = false
		hud.toast(d.t, false)
		return
	data = d
	match d.kind:
		"close": close()
		"craft": craft()
		"trade": trade()
		"shop": shop()
		"smuggle": smuggle()
		"ask": show_panel("ask", "An offer", 460, func() -> void:
			say(d.t, 18)
			add(UiKit.row([UiKit.button("Accept", func() -> void: Net.act("answer", {"what": d.what, "yes": true}); kind = ""; visible = false), UiKit.button("No thanks", close, true)])))
		"bank": bank()
		"court": court()
		"news": _issue = 0; news()
		"dice": dice()
		"phone": show_panel("phone", "Payphone", 480, func() -> void:
			say("\"I need %d x %s. Bring them to any payphone and there is %s in it for you.\"" % [int(d.job.n), Db.nm(int(d.job.i)), Db.money(d.job.pay)], 18)
			var b := UiKit.button("Hand over the goods", func() -> void: Net.act("job"))
			b.disabled = hud.count(int(d.job.i)) < int(d.job.n)
			add(UiKit.row([b, UiKit.button("Hang up on this job", func() -> void: Net.act("job", {"op": "drop"}), true)])))
		"launder": show_panel("launder", "Suds Coin Laundry", 480, func() -> void:
			say("\"We do not ask, you do not tell. Thirty-five percent.\"", 18)
			_amount(int(me().dirty), "Launder", func(n: int) -> void: Net.act("launder", {"n": n}))
			say("You have %s in dirty cash." % Db.money(me().dirty), 15))
		"counter": show_panel("counter", "Money Counter", 480, func() -> void:
			if d.amt > 0:
				say("Counting %s. %s" % [Db.money(d.amt), "Ready to collect." if d.left <= 0 else "%d seconds left." % int(d.left)], 18)
				add(UiKit.button("Collect", func() -> void: Net.act("counter", {"x": d.x, "y": d.y})))
			else:
				say("Feed it up to $5,000 of dirty cash. It takes five minutes and keeps 12%.", 16)
				_amount(mini(5000, int(me().dirty)), "Start", func(n: int) -> void: Net.act("counter", {"x": d.x, "y": d.y, "n": n})))
		"safe": show_panel("safe", "Wall safe", 640, func() -> void:
			add(UiKit.label("In the safe (click to take)", 16, UiKit.TEAL, UiKit.font_b))
			grid(merged(data.items), func(i: int) -> void: Net.act("safe", {"x": data.x, "y": data.y, "i": i, "n": _in(data.items, i), "out": true}), 0, 130)
			add(UiKit.label("In your bag (click to store)", 16, UiKit.TEAL, UiKit.font_b))
			grid(merged(me().inv), func(i: int) -> void: Net.act("safe", {"x": data.x, "y": data.y, "i": i, "n": hud.count(i)}), 0, 180))
		"sign": show_panel("sign", "Sign", 480, func() -> void:
			if not d.edit: say(d.t if d.t != "" else "The sign is blank.", 18); return
			var e := UiKit.edit("Write something", 420, 120)
			e.text = d.t
			add(e)
			add(UiKit.button("Save", func() -> void: Net.act("sign", {"x": d.x, "y": d.y, "t": e.text}); close())))
		"door": show_panel("door", "Door", 480, func() -> void:
			var c := CheckBox.new()
			c.text = "Anyone may enter"
			c.button_pressed = d.pub
			add(c)
			var e := UiKit.edit("Names allowed in, separated by commas", 420, 300)
			e.text = ", ".join(d.names)
			add(e)
			add(UiKit.button("Save", func() -> void: Net.act("door", {"x": d.x, "y": d.y, "pub": c.button_pressed, "names": e.text.split(",", false)}); close())))
		"deed": deed()
		"arcade": var a := Arcade.new(); show_panel("arcade", "Gator Alley", 420, func() -> void: add(a); say("Steer the airboat with A and D.", 15))

func _amount(mx: int, t: String, f: Callable) -> void:
	var e := UiKit.edit("Dollars", 140, 9)
	e.text_submitted.connect(func(s: String) -> void: f.call(int(s)))
	add(UiKit.row([e, UiKit.button(t, func() -> void: f.call(int(e.text))), UiKit.button("All", func() -> void: f.call(mx), true)]))

func shop() -> void:
	show_panel("shop", data.title, 680, func() -> void:
		if not (data.sell as Array).is_empty():
			add(UiKit.label("For sale", 17, UiKit.TEAL, UiKit.font_b))
			grid((data.sell as Array).map(func(r: Array) -> Array: return [r[0], 1, Db.money(r[1])]), func(i: int) -> void: _sel = i; _qty = 1; redraw(), _sel, 176 if data.sell.size() > 9 else 84)
			for r: Array in data.sell:
				if int(r[0]) != _sel: continue
				var b := UiKit.button("", func() -> void: Net.act("buy", {"shop": data.shop, "i": _sel, "n": _qty}))
				var f := func() -> void: b.text = "Buy for " + Db.money(r[1] * _qty)
				add(UiKit.row([UiKit.label(Db.nm(_sel), 17, UiKit.INK, UiKit.font_b, true), qty(200, f)]))
				f.call()
				add(b)
		if not (data.buy as Array).is_empty():
			add(UiKit.label("They are buying (click to sell all)", 17, UiKit.TEAL, UiKit.font_b))
			grid((data.buy as Array).map(func(r: Array) -> Array: return [r[0], hud.count(int(r[0])), Db.money(r[1])]), _sell_all)
		add(UiKit.label("You have " + Db.money(me().cash), 15, Color("5e4c56"))))

func _sell_all(i: int) -> void:
	if hud.count(i): Net.act("sell", {"shop": data.shop, "i": i, "n": hud.count(i)})
	else: hud.toast("You have no %s to sell." % Db.nm(i), false)

func smuggle() -> void:
	var buy: bool = data.side == "buy"
	show_panel("smuggle", "The Contact" if buy else "Man in the White Suit", 560, func() -> void:
		say("\"Fresh off the boat. You were never here.\"" if buy else "\"Lovely evening. I believe you have something for me.\"", 18)
		for r: Array in data.rows:
			var i := int(r[0])
			var s := Slot.make(i, hud.count(i), "", 50)
			var l := UiKit.label("%s\n%s each, heat %d" % [Db.nm(i), Db.money(r[1]), int(Db.item(i).heat)], 16, UiKit.INK, UiKit.font_b, true)
			var row := UiKit.row([s, l], 12)
			for n: int in ([1, 5] if buy else [1, 999]):
				var b := UiKit.button(("Buy %d" % n) if buy else ("Sell 1" if n == 1 else "Sell all"), func() -> void: Net.act("smuggle", {"side": data.side, "i": i, "n": mini(n, hud.count(i)) if not buy else n}), n != 1)
				b.disabled = not buy and hud.count(i) == 0
				row.add_child(b)
			add(row)
		say("Prices move every ten minutes. You have %s clean and %s dirty." % [Db.money(me().cash), Db.money(me().dirty)], 15, Color("5e4c56")))

func bank() -> void:
	show_panel("bank", "Biscayne Savings & Loan", 560, func() -> void:
		var d := me()
		say("On hand %s.  Savings %s, earning 1%% every game day." % [Db.money(d.cash), Db.money(d.savings)], 17)
		var e := UiKit.edit("Dollars", 140, 9)
		add(UiKit.row([e, UiKit.button("Deposit", func() -> void: Net.act("bank", {"op": "in", "n": int(e.text)})), UiKit.button("Withdraw", func() -> void: Net.act("bank", {"op": "out", "n": int(e.text)}), true), UiKit.button("Lock for 3 days at 8%", func() -> void: Net.act("bank", {"op": "term", "n": int(e.text)}), true)]))
		for t: Dictionary in d.term: say("Certificate of %s, matures %s" % [Db.money(t.amt), Db.date_of(int(t.due))], 15)
		if not (d.term as Array).is_empty(): add(UiKit.button("Collect matured certificates", func() -> void: Net.act("bank", {"op": "claim"})))
		say("A game day lasts 48 minutes.", 14, Color("5e4c56")))

func court() -> void:
	show_panel("court", "Dade County Courthouse", 560, func() -> void:
		say("Bounties on file for you: " + Db.money(data.bounty), 18)
		var b := UiKit.button("Collect bounties", func() -> void: Net.act("court", {"op": "bounty"}))
		b.disabled = data.bounty <= 0
		add(b)
		add(UiKit.label("File a petition", 17, UiKit.TEAL, UiKit.font_b))
		var n := UiKit.edit("Who is it about?", 200, 20)
		var t := UiKit.edit("What happened?", 480, 300)
		add(n)
		add(t)
		add(UiKit.button("File it", func() -> void: Net.act("court", {"op": "report", "name": n.text, "t": t.text}); close(), true))
		say("Handshake deals are made at the Land Deed on your own lot.", 14, Color("5e4c56")))

func deed() -> void:
	show_panel("deed", "Land Deed", 640, func() -> void:
		say("This lot belongs to %s." % data.owner, 18)
		if not data.mine: return
		var e := UiKit.edit("Friend's name", 180, 20)
		add(UiKit.row([e, UiKit.button("May build", func() -> void: Net.act("access", {"name": e.text, "on": true}); close()), UiKit.button("Remove", func() -> void: Net.act("access", {"name": e.text, "on": false}); close(), true)]))
		say("Builders: " + (", ".join(data.access) if not (data.access as Array).is_empty() else "only you"), 15)
		add(UiKit.label("Handshake deal: they farm and dig here, you split it", 16, UiKit.TEAL, UiKit.font_b))
		var n := UiKit.edit("Worker's name", 150, 20)
		var s := UiKit.edit("Their %", 80, 2)
		var d := UiKit.edit("Days", 70, 2)
		add(UiKit.row([n, s, d, UiKit.button("Offer", func() -> void: Net.act("deal", {"name": n.text, "share": int(s.text), "days": int(d.text)}); close())]))
		for q: Array in data.deals: add(UiKit.row([UiKit.label("%s keeps %d%% for %d more days" % [q[1], int(q[2]), ceili((q[3] - Net.now()) / float(Db.eco.dayMs))], 15, UiKit.INK, null, true), UiKit.button("End", func() -> void: Net.act("deal", {"op": "end", "id": q[0]}); close(), true)]))
		if not (data.vault as Array).is_empty():
			add(UiKit.label("Your share so far", 16, UiKit.TEAL, UiKit.font_b))
			grid(merged(data.vault), func(_i: int) -> void: Net.act("vault"))
			add(UiKit.button("Collect everything", func() -> void: Net.act("vault"))))

func news() -> void:
	var q: Array = data.issues[_issue]
	show_panel("news", "Newsstand", 640, func() -> void:
		var t := UiKit.label("The Biscayne Ledger", 46, UiKit.INK, UiKit.script_font)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add(t)
		var s := UiKit.label("%s     Late edition     25 cents, free for you" % Db.date_of(int(q[0])), 14, UiKit.TEAL, UiKit.font_b)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add(s)
		var v := UiKit.col([], 8)
		if (q[1] as Array).is_empty(): v.add_child(UiKit.label("A slow news day. The beach was full and nobody saw anything.", 18, UiKit.INK, UiKit.font_b, true))
		var k := 0
		for l: String in q[1]: v.add_child(UiKit.label(l, 20 if k == 0 else 16, UiKit.INK, UiKit.font_b if k == 0 else null, true)); k += 1
		var m: Array[String] = []
		for r: Array in q[2]: m.append("%s %s" % [Db.nm(int(r[0])), Db.money(r[1])])
		v.add_child(UiKit.label("Market prices: " + ", ".join(m), 15, UiKit.TEAL, null, true))
		add(UiKit.scroll(v, 250))
		var a := UiKit.button("Older", func() -> void: _issue += 1; news(), true)
		a.disabled = _issue >= data.issues.size() - 1
		var b := UiKit.button("Newer", func() -> void: _issue -= 1; news(), true)
		b.disabled = _issue == 0
		add(UiKit.row([a, b])))

class Dice extends Control:
	var v: Array = [1, 1]
	func _draw() -> void:
		for k in 2:
			var r := Rect2(k * 74, 0, 64, 64)
			draw_style_box(UiKit.box(Color.WHITE, 10, 3, UiKit.INK), r)
			for p: Vector2 in {1: [Vector2(1, 1)], 2: [Vector2(0, 0), Vector2(2, 2)], 3: [Vector2(0, 0), Vector2(1, 1), Vector2(2, 2)], 4: [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)], 5: [Vector2(0, 0), Vector2(2, 0), Vector2(1, 1), Vector2(0, 2), Vector2(2, 2)], 6: [Vector2(0, 0), Vector2(2, 0), Vector2(0, 1), Vector2(2, 1), Vector2(0, 2), Vector2(2, 2)]}[int(v[k])]: draw_circle(r.position + Vector2(16, 16) + p * 16, 5.5, UiKit.CORAL)

func dice() -> void:
	show_panel("dice", "Dice Table", 520, func() -> void:
		say("Roll higher than the house to double your bet. Ties go to the house.", 16)
		var a := Dice.new()
		var b := Dice.new()
		for x: Dice in [a, b]: x.custom_minimum_size = Vector2(140, 66)
		if data.has("me"): a.v = data.me; b.v = data.house
		add(UiKit.row([UiKit.col([UiKit.label("You", 15, UiKit.TEAL, UiKit.font_b), a]), UiKit.col([UiKit.label("House", 15, UiKit.TEAL, UiKit.font_b), b])], 60))
		if data.has("win"): say(("You win %s." if data.win else "The house takes %s.") % Db.money(data.n), 20, UiKit.TEAL if data.win else Color("b83a52"))
		var r := UiKit.row([])
		for n: int in [10, 50, 100, 500]: r.add_child(UiKit.button("Bet $%d" % n, func() -> void: Net.act("dice", {"n": n}), n != 10))
		add(r)
		say("Pretend money only.", 14, Color("5e4c56")))

## A tiny cabinet game: dodge the gators.
class Arcade extends Control:
	var x := 180.0
	var foes: Array[Vector2] = []
	var t := 0.0
	var best := 0
	var over := false
	func _init() -> void: custom_minimum_size = Vector2(380, 300)
	func _process(dt: float) -> void:
		if over:
			if Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): over = false; t = 0; foes.clear()
			return
		t += dt
		var d := int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): d = signi(int(get_local_mouse_position().x - x))
		x = clampf(x + d * 260 * dt, 20, 360)
		if randf() < dt * (1.6 + t * 0.09): foes.append(Vector2(randf_range(20, 360), -20))
		for k in range(foes.size() - 1, -1, -1):
			foes[k].y += (130 + t * 7) * dt
			if foes[k].distance_to(Vector2(x, 262)) < 26: over = true; best = maxi(best, int(t)); Sfx.play("hurt")
			if foes[k].y > 320: foes.remove_at(k)
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 380, 300), Color("0d2a2e"))
		for k in 7: draw_line(Vector2(20 + k * 56, 0), Vector2(20 + k * 56, 300), Color("164a48"), 2)
		for f in foes: draw_texture_rect(Db.part("gator"), Rect2(f.x - 26, f.y - 11, 52, 22), false)
		draw_texture_rect(Db.icon(282), Rect2(x - 20, 240, 40, 40), false)
		draw_string(UiKit.font_b, Vector2(10, 22), "%d   best %d" % [int(t), best], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("7ff4c4"))
		if over: draw_string(UiKit.head, Vector2(0, 150), "Chomp! Space to retry", HORIZONTAL_ALIGNMENT_CENTER, 380, 24, UiKit.LEMON)
