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
	var st := UiKit.box(UiKit.PANEL, 10, 2, UiKit.PINK, 0)
	st.shadow_color = Color(0.1, 0.05, 0.2, 0.5)
	st.shadow_size = 14
	_box.add_theme_stylebox_override("panel", st)
	cc.add_child(_box)
	var hs := UiKit.box(Color("2a0f4a"), 0, 0, UiKit.INK, 10)
	hs.corner_radius_top_left = 8
	hs.corner_radius_top_right = 8
	hs.border_width_bottom = 2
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
	if visible and kind in ["bag", "craft", "shop", "smuggle", "bank", "launder", "safe", "menu", "front"]:
		var f := get_viewport().gui_get_focus_owner()
		if f is LineEdit and _box.is_ancestor_of(f): return
		redraw()

func me() -> Dictionary:
	return hud.game.self_

func add(c: Control) -> Control:
	_body.add_child(c)
	return c

func say(t: String, size := 16, c := UiKit.TEXT) -> Label:
	return add(UiKit.label(t, size, c, null, true))

func qty(mx: int, f: Callable) -> HBoxContainer:
	_qty = clampi(_qty, 1, maxi(1, mx))
	var l := UiKit.label(str(_qty), 22, UiKit.TEXT, UiKit.font_b)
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
	if list.is_empty(): g.add_child(UiKit.label("Nothing here yet.", 16, UiKit.SOFT))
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
			if it.has("food"): t += "   heals %d health" % int(it.food)
			if it.has("dmg"): t += "   damage %d%s" % [int(it.dmg), " x%d" % int(it.pellets) if it.has("pellets") else ""]
			if it.has("perk"): t += "   " + it.perk
			if k == "contraband": t += "   sell it at the port, or stock it in a front you own"
			if k == "seed": t += "   plant on solid ground, or on a sapling to splice"
			if k == "vehicle": t += "   drive with B, run people over, trunk of %d" % int(it.trunk)
			add(UiKit.label(t, 17, UiKit.CYAN, UiKit.font_b, true))
			var r := UiKit.flow(8)
			if k in ["tool", "gun", "block", "bg", "deco", "platform", "door", "seed", "cropseed", "food"]: r.add_child(UiKit.button("Hold", func() -> void: hud.hold(_sel); close()))
			if k == "food": r.add_child(UiKit.button("Eat", func() -> void: Net.act("eat", {"i": _sel})))
			if k == "wear": r.add_child(UiKit.button("Wear", func() -> void: Net.act("wear", {"i": _sel})))
			if k == "vehicle" and not it.has("boat") and not it.has("plane"): r.add_child(UiKit.button("Ride", func() -> void: Net.act("ride"); close()))
			if _sel == 270: r.add_child(UiKit.button("Call", func() -> void: Net.act("phone")))
			r.add_child(UiKit.button("Drop", func() -> void: Net.act("drop", {"i": _sel, "n": _qty}), true))
			r.add_child(UiKit.button("Throw away", func() -> void: Net.act("trash", {"i": _sel, "n": _qty}), true))
			if _cap() and k != "vehicle": r.add_child(UiKit.button("To trunk", func() -> void: Net.act("trunk", {"i": _sel, "n": _qty}), true))
			add(r)
			add(qty(n, func() -> void: pass))
		else: say("Pick an item to use it. If you die on the street you lose a quarter of your dirty cash and half of whatever contraband you carry. Everything else stays yours.", 15, UiKit.SOFT)
		var w: Dictionary = d.wear
		if not w.is_empty():
			add(UiKit.label("Wearing (click to take off)", 15, UiKit.CYAN, UiKit.font_b))
			var g := UiKit.flow()
			for s: String in w:
				var v := Slot.make(int(w[s]), 1, "", 48)
				v.picked.connect(func(_i: int) -> void: Net.act("wear", {"slot": s}))
				g.add_child(v)
			add(g)
		if _cap():
			add(UiKit.label("Trunk, %d of %d spaces (click to take out)" % [(d.trunk as Array).size(), _cap()], 15, UiKit.CYAN, UiKit.font_b))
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
			v.add_child(UiKit.row([s, UiKit.col([UiKit.label(Db.nm(int(r.out[0])) + ("   (%s, %d s)" % ["cutting table" if r.at == "cut" else "rum still", int(r.secs)] if r.has("at") else ("   (%d s)" % int(r.secs) if r.has("secs") else "")), 16, UiKit.TEXT, UiKit.font_b), UiKit.label(", ".join(parts), 14, UiKit.SOFT, null, true)], 0), b], 12))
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
		for q: Array in [["Move", "A and D walk, W jumps, S drops through a platform. F uses whatever is next to you, or click it."], ["Fight", "Left click swings or shoots toward the mouse. Bare fists knock people down; hit them again on the floor to finish them. Q throws what you hold. Kills within five seconds build a combo."],
			["Keys", "E bag, Y make, N map, C crew, J newspaper, B drive, G wave, T dance, Enter chat, + and - zoom, 1 to 0 choose an item. Type /c to talk to your crew only."], ["Hits", "Pick up a payphone. Clear a hideout for dirty cash; speed, combos and staying alive raise your grade and your pay. Bring friends, everyone who kills gets paid."],
			["Masks", "The Mask Man in Club Babylon sells animal masks. Each one changes how you fight. Better ones need a name on the street."], ["Fronts", "Every shop can be yours. Open it, press Talk business, and put down the guards. Come back to collect, stock product in the back room, and pay guards to keep rivals out."],
			["Product", "Buy from the Contact in the Keys, sell to the Man in the White Suit at the port. On your own lot, a cutting table turns one kilo into fourteen bags and a still turns cane into rum. Watch the Everglades and the Keys for planes dropping bales."],
			["Heat", "Selling, shooting and killing bring heat. Above 25 an officer comes to take your goods. Above 60 the Vice Squad shoots. Lie low on a lounger or a dance floor, or pay the captain downtown."], ["Night Run", "The Night Garage downtown pays for a fast car and steady hands."],
			["Clean money", "Shops take clean cash, arms and masks take dirty. Suds Coin Laundry keeps 35%, or 20% if you own it. A Money Counter on your lot keeps 12%."], ["Dying", "Other players can shoot you at the port, in the Keys and in the Everglades. Anywhere else, only guards and police can. You wake up in seconds."],
			["Crew", "Start one or join one from the menu. Crews share a safe, a colour, a private chat and every front they take, and members cannot hurt each other."], ["Your own lot", "Open the map and type any name to go there. Place a Land Deed to own it, type /access Name to let a friend build. Till dirt with a hoe to grow cane, tobacco and grass."],
			["Seeds and splicing", "Blocks sometimes drop seeds. Plant one, then plant a different one on the same sapling to discover new blocks."], ["Friends", "Click a player to trade, duel or bring them into your crew."]]:
			var a := UiKit.label(q[0], 16, UiKit.CYAN, UiKit.font_b)
			a.custom_minimum_size.x = 150
			a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(UiKit.row([a, UiKit.label(q[1], 16, UiKit.TEXT, null, true)], 12))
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
			var l := UiKit.label(q[0], 17, UiKit.TEXT, UiKit.font_b)
			l.custom_minimum_size.x = 100
			add(UiKit.row([l, s]))
		for q: Array in [["Blood and bodies", "gore", Gore.on], ["Worn tape effect", "vhs", Vhs.on]]:
			var c := CheckBox.new()
			c.text = q[0]
			c.button_pressed = q[2]
			c.focus_mode = Control.FOCUS_NONE
			c.toggled.connect(func(x: bool) -> void:
				Net.remember(q[1], x)
				if q[1] == "gore": Gore.on = x; hud.game.gore.clear()
				else: Vhs.on = x)
			add(c)
		var r := UiKit.flow(8)
		r.add_child(UiKit.button("Your crew", func() -> void: Net.act("crew")))
		r.add_child(UiKit.button("Full screen", func() -> void:
			var f := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if f else DisplayServer.WINDOW_MODE_FULLSCREEN), true))
		r.add_child(UiKit.button("How to play", help, true))
		r.add_child(UiKit.button("Most wanted", rich, true))
		r.add_child(UiKit.button("Newspaper", func() -> void: Net.act("news", {"any": true}), true))
		r.add_child(UiKit.button("Sign out", func() -> void: Net.logout(); get_tree().reload_current_scene()))
		add(r)
		say("The game keeps running while this menu is open. Everyone and everything here is invented. Weather data by Open-Meteo.com (CC BY 4.0). Cash and dice are pretend; nothing here can be bought or cashed out.", 14, UiKit.SOFT))

func rich() -> void:
	var c := await Net.city()
	show_panel("rich", "Most wanted", 700, func() -> void:
		var cols := UiKit.row([], 26)
		for q: Array in [["Respect", c.get("wanted", []), false], ["Money", c.get("rich", []), true]]:
			var v := UiKit.col([UiKit.label(q[0], 17, UiKit.CYAN, UiKit.font_b)], 5)
			var k := 0
			for r: Dictionary in q[1]:
				k += 1
				var l := UiKit.label("%d.  %s" % [k, r.name], 16, UiKit.TEXT, UiKit.font_b)
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				v.add_child(UiKit.row([l, UiKit.label(Db.money(r.v) if q[2] else str(int(r.v)), 16, UiKit.LEMON, UiKit.font_b)]))
			if k == 0: v.add_child(UiKit.label("Nobody yet.", 15, UiKit.SOFT))
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cols.add_child(v)
		add(cols)
		add(UiKit.label("Best work", 17, UiKit.CYAN, UiKit.font_b))
		for z: String in Db.eco.hits:
			var t: Array = (c.get("hits", {}) as Dictionary).get(z, [])
			say("%s:  %s" % [Db.eco.hits[z].name, "   ".join(t.map(func(r: Dictionary) -> String: return "%s %d" % [r.name, int(r.v)])) if not t.is_empty() else "open"], 15)
		var n: Array = c.get("run", [])
		say("Night Run:  " + ("   ".join(n.map(func(r: Dictionary) -> String: return "%s %d" % [r.name, int(r.v)])) if not n.is_empty() else "open"), 15))

# --- first visit ---------------------------------------------------------------------------
var _c := {"g": 0, "hair": 1, "skin": 1}
func creator() -> void:
	if kind == "creator": return
	show_panel("creator", "Who just got off the boat?", 640, func() -> void:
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
			var r := UiKit.row([UiKit.label(q[0], 16, UiKit.TEXT, UiKit.font_b)], 6)
			r.get_child(0).custom_minimum_size.x = 60
			for k in (q[2] as Array).size():
				var b := Button.new()
				b.custom_minimum_size = Vector2(36, 36)
				for st: String in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UiKit.box(q[2][k], 18, 3, UiKit.CORAL if _c[q[1]] == k else Color("5a3f86")))
				b.pressed.connect(func() -> void: _c[q[1]] = k; redraw())
				r.add_child(b)
			v.add_child(r)
		v.add_child(UiKit.label("Miami, 1979. The refrigerators cost more than the houses. You have a crowbar and three coffees.", 15, UiKit.SOFT, null, true))
		v.add_child(UiKit.button("Step into the sun", func() -> void: Net.act("look", _c.duplicate()); hud.first_call(); kind = ""; visible = false; Sfx.play("done")))
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add(UiKit.row([pv, v], 18)))

func _pick(t: String, names: Array, vals: Array, k: String) -> HBoxContainer:
	var r := UiKit.row([], 6)
	if t != "":
		var l := UiKit.label(t, 16, UiKit.TEXT, UiKit.font_b)
		l.custom_minimum_size.x = 60
		r.add_child(l)
	for i in names.size(): r.add_child(UiKit.button(names[i], func() -> void: _c[k] = vals[i]; redraw(), _c[k] != vals[i]))
	return r

# --- map -----------------------------------------------------------------------------------
class MapView extends Control:
	var here := ""
	var pop := {}
	var turf := {}
	var respect := 0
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
		draw_style_box(UiKit.box(Color("0c1238"), 10, 2, UiKit.CYAN), Rect2(Vector2.ZERO, size))
		for k in 9: draw_arc(Vector2(size.x * (0.93 - k % 3 * 0.03), size.y * (0.12 + k * 0.1)), 9, PI, TAU, 10, Color(0.3, 0.95, 1, 0.25), 2)
		var land := _pts([2, 0, 72, 0, 74, 18, 73, 34, 70, 50, 66, 62, 58, 72, 44, 74, 30, 70, 16, 74, 6, 66, 2, 48])
		var gl := _pts([2, 20, 28, 22, 34, 44, 34, 68, 30, 70, 16, 74, 6, 66, 2, 48])
		var bch := _pts([77, 22, 88, 20, 87, 36, 82, 56, 77, 60, 75, 40])
		draw_colored_polygon(land, Color("24104a"))
		draw_colored_polygon(gl, Color("0f3a3a"))
		draw_colored_polygon(bch, Color("3a1250"))
		for a: PackedVector2Array in [land, bch]:
			a.append(a[0])
			draw_polyline(a, Color(1, 0.25, 0.58, 0.3), 7)
			draw_polyline(a, UiKit.PINK, 2)
		for k in 6: draw_arc(Vector2(size.x * (0.56 - k * 0.055), size.y * (0.82 + k * 0.022)), 13 - k, 0, TAU, 14, UiKit.PINK, 2)
		for k in 5: draw_line(Vector2(size.x * (0.4 + k * 0.07), 4), Vector2(size.x * (0.38 + k * 0.066), size.y * 0.66), Color(0.6, 0.4, 1, 0.18), 1)
		for z: String in Db.eco.zones:
			var p := at(z)
			var on := z == here
			var hit: bool = Db.eco.zones[z].get("hit", false)
			var c := Color("7dff8a") if on else (Color("ff4a5f") if hit else UiKit.CYAN)
			var shut: bool = hit and respect < int(Db.eco.ranks[int(Db.eco.hits[z].rank)][0])
			if shut: c = Color("6a5a80")
			var r := 15 if z == _hover else 12
			draw_circle(p, r + 5, Color(c, 0.2))
			draw_circle(p, r, UiKit.INK)
			draw_arc(p, r, 0, TAU, 24, c, 3)
			var n := int(pop.get(z, 0))
			if hit and not n: draw_line(p - Vector2(5, 5), p + Vector2(5, 5), c, 3); draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), c, 3)
			elif n: draw_string(UiKit.font_b, p + Vector2(-20, 5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 40, 14, UiKit.CREAM)
			var t: String = Db.eco.zones[z].name
			draw_string_outline(UiKit.font_b, p + Vector2(-90, 32), t, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, 6, UiKit.INK)
			draw_string(UiKit.font_b, p + Vector2(-90, 32), t, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, UiKit.CREAM if not shut else UiKit.SOFT)
			var top := ""
			var best := 0
			var by: Dictionary = turf.get(z, {})
			for o: String in by: if int(by[o][0]) > best: best = int(by[o][0]); top = o
			if top != "":
				draw_string_outline(UiKit.font_b, p + Vector2(-90, 47), top, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, 5, UiKit.INK)
				draw_string(UiKit.font_b, p + Vector2(-90, 47), top, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(by[top][1]))
		draw_string(UiKit.neon, Vector2(18, 46), "MIAMI", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UiKit.PINK)

func map() -> void:
	var mv := MapView.new()
	var w := hud.game.world.info
	mv.here = w.name if w.zone else ""
	mv.respect = int(me().respect)
	mv.go.connect(func(z: String) -> void: Net.act("travel", {"to": z}))
	show_panel("map", "Where to?", 740, func() -> void:
		add(mv)
		say("Click a place to go there. Red crosses are hits, and the better ones open as your name grows. Names under a place show who runs most of it. Other players can shoot you at the port, in the Keys and in the Everglades.", 14, UiKit.SOFT)
		var e := UiKit.edit("Name of a lot, for example TIKIBAR", 300, 16)
		var go := func(_t := "") -> void: if e.text.strip_edges() != "": Net.act("travel", {"to": e.text})
		e.text_submitted.connect(go)
		add(UiKit.row([e, UiKit.button("Go to lot", go), UiKit.label("New names become empty land.", 14, UiKit.SOFT)]))
		if not (me().get("lots", []) as Array).is_empty():
			var f := UiKit.flow(6)
			f.add_child(UiKit.label("Your lots:", 16, UiKit.TEXT, UiKit.font_b))
			for l: String in me().lots: f.add_child(UiKit.button(l, func() -> void: Net.act("travel", {"to": l}), true))
			add(f))
	var c := await Net.city()
	if is_instance_valid(mv): mv.pop = c.get("pop", {}); mv.turf = c.get("turf", {}); mv.queue_redraw()

# --- other players -------------------------------------------------------------------------
func player(id: String, n: String) -> void:
	show_panel("player", n, 420, func() -> void:
		add(UiKit.button("Offer a trade", func() -> void: Net.act("ask", {"id": id, "what": "trade"}); close()))
		var e := UiKit.edit("Stake in dollars", 170, 6)
		add(UiKit.row([e, UiKit.button("Challenge to a duel", func() -> void: Net.act("ask", {"id": id, "what": "duel", "n": int(e.text)}); close(), true)]))
		if me().crew is Dictionary: add(UiKit.button("Bring into %s" % me().crew.name, func() -> void: Net.act("ask", {"id": id, "what": "crew"}); close(), true))
		say("The loser of a duel pays the stake.", 14, UiKit.SOFT)
		var t := UiKit.edit("What did they do?", 230, 300)
		add(UiKit.row([t, UiKit.button("Report", func() -> void: Net.act("report", {"name": n, "t": t.text}); close(), true)])))

var _offer := {}
func trade() -> void:
	show_panel("trade", "Trade with " + data.with, 720, func() -> void:
		var L := UiKit.col([UiKit.label("You give" + ("  (ready)" if data.mine.ok else ""), 17, UiKit.CYAN, UiKit.font_b)], 6)
		var R := UiKit.col([UiKit.label("%s gives%s" % [data.with, "  (ready)" if data.theirs.ok else ""], 17, UiKit.CYAN, UiKit.font_b)], 6)
		for q: Array in [[L, data.mine], [R, data.theirs]]:
			var f := UiKit.flow()
			f.custom_minimum_size = Vector2(320, 120)
			for s: Dictionary in q[1].items:
				var v := Slot.make(int(s.i), int(s.n))
				if q[0] == L: v.picked.connect(func(i: int) -> void: _offer.erase(i); _send_offer(data.mine.cash))
				f.add_child(v)
			q[0].add_child(f)
			q[0].add_child(UiKit.label("and " + Db.money(q[1].cash), 18, UiKit.TEXT, UiKit.font_b))
			q[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add(UiKit.row([L, R], 20))
		add(UiKit.label("Click items to add them, ten at a time with Shift", 14, UiKit.SOFT))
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
		"ask": show_panel("ask", "A proposition", 460, func() -> void:
			say(d.t, 18)
			add(UiKit.row([UiKit.button("Accept", func() -> void: Net.act("answer", {"what": d.what, "yes": true}); kind = ""; visible = false), UiKit.button("No thanks", close, true)])))
		"bank": bank()
		"front": front()
		"captain": captain()
		"hire": hire()
		"garage": garage()
		"crew": crew()
		"hit_end": hit_end()
		"news": _issue = 0; news()
		"dice": dice()
		"phone": phone()
		"launder": show_panel("launder", "Suds Coin Laundry", 480, func() -> void:
			say("\"We do not ask, you do not tell. %d percent.\"" % roundi(d.cut * 100), 18)
			_amount(int(me().dirty), "Launder", func(n: int) -> void: Net.act("launder", {"n": n}))
			say("You have %s in dirty cash." % Db.money(me().dirty), 15)
			_biz("launder"))
		"counter": show_panel("counter", "Money Counter", 480, func() -> void:
			if d.amt > 0:
				say("Counting %s. %s" % [Db.money(d.amt), "Ready to collect." if d.left <= 0 else "%d seconds left." % int(d.left)], 18)
				add(UiKit.button("Collect", func() -> void: Net.act("counter", {"x": d.x, "y": d.y})))
			else:
				say("Feed it up to $5,000 of dirty cash. It takes five minutes and keeps 12%.", 16)
				_amount(mini(5000, int(me().dirty)), "Start", func(n: int) -> void: Net.act("counter", {"x": d.x, "y": d.y, "n": n})))
		"safe": show_panel("safe", "Wall safe", 640, func() -> void:
			add(UiKit.label("In the safe (click to take)", 16, UiKit.CYAN, UiKit.font_b))
			grid(merged(data.items), func(i: int) -> void: Net.act("safe", {"x": data.x, "y": data.y, "i": i, "n": _in(data.items, i), "out": true}), 0, 130)
			add(UiKit.label("In your bag (click to store)", 16, UiKit.CYAN, UiKit.font_b))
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
			add(UiKit.label("For sale", 17, UiKit.CYAN, UiKit.font_b))
			grid((data.sell as Array).map(func(r: Array) -> Array: return [r[0], 1, Db.money(r[1])]), func(i: int) -> void: _sel = i; _qty = 1; redraw(), _sel, 176 if data.sell.size() > 9 else 84)
			for r: Array in data.sell:
				if int(r[0]) != _sel: continue
				var b := UiKit.button("", func() -> void: Net.act("buy", {"shop": data.shop, "i": _sel, "n": _qty}))
				var f := func() -> void: b.text = "Buy for " + Db.money(r[1] * _qty)
				var it := Db.item(_sel)
				var more: String = it.get("perk", "")
				if it.has("dmg"): more = "Damage %d%s%s" % [int(it.dmg), " x %d" % int(it.pellets) if it.has("pellets") else "", ", quiet" if it.has("quiet") else ""]
				if it.has("food"): more = "Heals %d" % int(it.food)
				if int(it.get("rank", 0)) > 0: more += "  Needs rank: %s." % Db.eco.ranks[int(it.rank)][1]
				add(UiKit.row([UiKit.label(Db.nm(_sel), 17, UiKit.TEXT, UiKit.font_b, true), qty(200, f)]))
				if more != "": say(more, 15, UiKit.LEMON)
				f.call()
				add(b)
		if not (data.buy as Array).is_empty():
			add(UiKit.label("They are buying (click to sell all)", 17, UiKit.CYAN, UiKit.font_b))
			grid((data.buy as Array).map(func(r: Array) -> Array: return [r[0], hud.count(int(r[0])), Db.money(r[1])]), _sell_all)
		add(UiKit.label("You have %s clean%s" % [Db.money(me().cash), " and %s dirty. This shop takes both." % Db.money(me().dirty) if data.dirty else ""], 15, UiKit.SOFT))
		if data.front != "": _biz(data.front))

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
			var l := UiKit.label("%s\n%s each, heat %d" % [Db.nm(i), Db.money(r[1]), int(Db.item(i).heat)], 16, UiKit.TEXT, UiKit.font_b, true)
			var row := UiKit.row([s, l], 12)
			for n: int in ([1, 5] if buy else [1, 999]):
				var b := UiKit.button(("Buy %d" % n) if buy else ("Sell 1" if n == 1 else "Sell all"), func() -> void: Net.act("smuggle", {"side": data.side, "i": i, "n": mini(n, hud.count(i)) if not buy else n}), n != 1)
				b.disabled = not buy and hud.count(i) == 0
				row.add_child(b)
			add(row)
		say("Prices move every ten minutes. You have %s clean and %s dirty." % [Db.money(me().cash), Db.money(me().dirty)], 15, UiKit.SOFT))

func bank() -> void:
	show_panel("bank", "Biscayne Savings & Loan", 560, func() -> void:
		var d := me()
		say("On hand %s.  Savings %s, earning 1%% every game day." % [Db.money(d.cash), Db.money(d.savings)], 17)
		var e := UiKit.edit("Dollars", 140, 9)
		add(UiKit.row([e, UiKit.button("Deposit", func() -> void: Net.act("bank", {"op": "in", "n": int(e.text)})), UiKit.button("Withdraw", func() -> void: Net.act("bank", {"op": "out", "n": int(e.text)}), true)]))
		say("A game day lasts 48 minutes.", 14, UiKit.SOFT)
		_biz("bank"))

# --- the street ----------------------------------------------------------------------------
func _biz(use: String) -> void:
	if use == "news" and hud.game.near_use() != "news": return
	if hud.game.world.info.zone: add(UiKit.button("Talk business", func() -> void: Net.act("front", {"use": use}), true))

func front() -> void:
	show_panel("front", data.title, 600, func() -> void:
		var ask := func(op: String, more := {}) -> void: more.op = op; more.use = data.use; Net.act("front", more)
		if data.mine:
			say("This place answers to %s. It earns $%d a minute for up to two hours." % [data.owner, int(data.rate)], 17)
			var b := UiKit.button("Collect " + Db.money(data.pay), ask.bind("collect"))
			b.disabled = data.pay < 1
			add(b)
			if data.full: say("The till is full. It earns nothing until you empty it.", 15, UiKit.LEMON)
			add(UiKit.label("Back room: sells one unit a minute at %d%% over the price of the goods" % roundi((float(Db.eco.front.stockBonus) - 1) * 100), 15, UiKit.CYAN, UiKit.font_b, true))
			if not (data.stock as Array).is_empty(): grid(merged(data.stock), func(_i: int) -> void: pass)
			var f := UiKit.flow(8)
			for i: int in Db.eco.front.stock.map(func(x: float) -> int: return int(x)): if hud.count(i): f.add_child(UiKit.button("Stock %d %s" % [hud.count(i), Db.nm(i)], func() -> void: ask.call("stock", {"i": i, "n": hud.count(i)}), true))
			if f.get_child_count(): add(f)
			else: say("Bring bags, grass, rum or cassettes to stock it.", 14, UiKit.SOFT)
			var g := UiKit.button("Hire a guard for $%d" % int(Db.eco.front.guard), ask.bind("guard"), true)
			g.disabled = data.guards >= Db.eco.front.maxGuards
			add(UiKit.row([g, UiKit.label("%d of %d guards on the door" % [int(data.guards), int(Db.eco.front.maxGuards)], 15)]))
		else:
			say("%s runs this place." % data.owner if data.owner != "" else "The Salazar family takes a cut here. Nobody asked the owner.", 17)
			say("It would bring you $%d a minute. %d guards are watching the door." % [int(data.rate), int(data.foes)], 15, UiKit.SOFT)
			if data.grace > 0: say("Police are still all over it. Try again in %d minutes." % ceili(data.grace / 60.0), 16, UiKit.LEMON)
			else: add(UiKit.button("Take it by force", ask.bind("take"))))

func captain() -> void:
	show_panel("captain", "Captain Doyle, Vice Squad", 520, func() -> void:
		say("\"I have a boat, two mortgages and a very bad memory. What did you need me to forget?\"", 18)
		var b := UiKit.button("Lose my file, " + Db.money(data.cost), func() -> void: Net.act("bribe"))
		b.disabled = data.cost <= 0
		add(b)
		add(UiKit.button("Put the squad on payroll, " + Db.money(data.payroll), func() -> void: Net.act("bribe", {"op": "payroll"}), true))
		say("On payroll you draw 60%% less heat for ten minutes.%s Dirty money goes first." % ("  %d minutes left." % ceili(data.left / 60.0) if data.left > 0 else ""), 14, UiKit.SOFT))

func hire() -> void:
	show_panel("hire", "Muscle for hire", 480, func() -> void:
		say("\"They follow you, they shoot whoever shoots at you, and they do not talk.\"", 18)
		add(UiKit.button("Hire one for " + Db.money(data.price), func() -> void: Net.act("hire")))
		say("You have %d of %d. When one dies, it is for good." % [int(data.have), int(data.max)], 15, UiKit.SOFT))

func garage() -> void:
	show_panel("garage", "Night Garage", 520, func() -> void:
		say("\"Forty-five seconds of causeway. Four lanes, all of them wrong. Touch three cars and you walk home.\"", 18)
		say("%s for making it, %s for every kilo you grab, 25%% more without a scratch. Owning a faster car pays better." % [Db.money(data.base), Db.money(data.bag)], 15, UiKit.SOFT)
		var b := UiKit.button("Start the Night Run" if data.wait <= 0 else "The engine is hot, %d seconds" % int(data.wait), func() -> void: Net.act("run", {"op": "start"}))
		b.disabled = data.wait > 0
		add(b))

func phone() -> void:
	show_panel("phone", "Somebody is on the line", 640, func() -> void:
		for h: Array in data.hits:
			var b := UiKit.button("Go" if h[4] == "" else h[4], func() -> void: Net.act("travel", {"to": h[0]}))
			b.disabled = h[4] != ""
			b.custom_minimum_size.x = 120
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var v := UiKit.col([UiKit.label("%s   from %s" % [h[1], Db.money(h[3])], 18, UiKit.PINK, UiKit.font_b), UiKit.label(h[2], 16, UiKit.TEXT, null, true)], 2)
			if h[5] > 0: v.add_child(UiKit.label("Your best: %d" % int(h[5]), 14, UiKit.LEMON))
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			add(UiKit.row([v, b], 14))
		say("Bring a weapon, food and friends. You keep your goods if you die in there.", 14, UiKit.SOFT))

func hit_end() -> void:
	show_panel("hit_end", data.name, 520, func() -> void:
		if data.get("none", false): say("The place is clean, but none of it was your work.", 18); return
		var g := UiKit.label(data.rank, 120, UiKit.PINK if data.rank in ["S", "A"] else UiKit.CYAN, UiKit.neon)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.custom_minimum_size.x = 160
		var v := UiKit.col([], 4)
		for q: Array in [["Score", str(int(data.score))], ["Time", "%d:%02d" % [int(data.secs) / 60, int(data.secs) % 60]], ["Kills", "%d of %d" % [int(data.kills), int(data.total)]], ["Longest combo", "%dx" % int(data.top)], ["Deaths", str(int(data.deaths))], ["Paid", Db.money(data.pay) + " dirty"]]:
			var l := UiKit.label(q[0], 17, UiKit.SOFT)
			l.custom_minimum_size.x = 140
			v.add_child(UiKit.row([l, UiKit.label(q[1], 18, UiKit.TEXT, UiKit.font_b)]))
		add(UiKit.row([g, v], 24))
		add(UiKit.button("Walk to the car", func() -> void: Net.act("travel", {"to": hud.game.world.info.last}))))
	Sfx.play("rank")

var _crew_color := ""
func crew() -> void:
	show_panel("crew", "Your crew" if data.get("none", false) else data.name, 560, func() -> void:
		if data.get("none", false):
			say("Start a crew for %s in clean cash, or ask somebody to bring you into theirs." % Db.money(data.price), 17)
			if _crew_color == "": _crew_color = data.colors[0]
			var e := UiKit.edit("Name on the walls", 260, 18)
			var r := UiKit.row([], 6)
			for c: String in data.colors:
				var b := Button.new()
				b.custom_minimum_size = Vector2(34, 34)
				b.focus_mode = Control.FOCUS_NONE
				for st: String in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UiKit.box(Color(c), 17, 3, UiKit.CREAM if c == _crew_color else UiKit.INK))
				b.pressed.connect(func() -> void: _crew_color = c; var was := e.text; redraw(); (_body.find_children("", "LineEdit", true, false)[0] as LineEdit).text = was)
				r.add_child(b)
			add(e)
			add(r)
			add(UiKit.button("Start the crew", func() -> void: Net.act("crew", {"op": "create", "name": e.text, "color": _crew_color})))
			return
		add(UiKit.label("Crew safe: %s dirty" % Db.money(data.bank), 20, Color(data.color), UiKit.head))
		var e := UiKit.edit("Dollars", 130, 9)
		var r := UiKit.row([e, UiKit.button("Put in", func() -> void: Net.act("crew", {"op": "in", "n": int(e.text)}))])
		if data.boss: r.add_child(UiKit.button("Take out", func() -> void: Net.act("crew", {"op": "out", "n": int(e.text)}), true))
		add(r)
		add(UiKit.label("Members, %d of %d" % [(data.members as Array).size(), int(data.max)], 16, UiKit.CYAN, UiKit.font_b))
		var v := UiKit.col([], 5)
		for m: Dictionary in data.members:
			var l := UiKit.label(m.name + ("   boss" if m.id == data.bossId else ""), 17, UiKit.TEXT, UiKit.font_b)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var q := UiKit.row([l])
			if data.boss and m.id != data.me: q.add_child(UiKit.button("Throw out", func() -> void: Net.act("crew", {"op": "kick", "id": m.id}), true))
			v.add_child(q)
		add(UiKit.scroll(v, 170))
		say("Click a player to bring them in. Type /c and a message to talk to the crew only.", 14, UiKit.SOFT)
		add(UiKit.button("Leave the crew", func() -> void: Net.act("crew", {"op": "leave"}), true)))

func deed() -> void:
	show_panel("deed", "Land Deed", 640, func() -> void:
		say("This lot belongs to %s." % data.owner, 18)
		if not data.mine: return
		var e := UiKit.edit("Friend's name", 180, 20)
		add(UiKit.row([e, UiKit.button("May build", func() -> void: Net.act("access", {"name": e.text, "on": true}); close()), UiKit.button("Remove", func() -> void: Net.act("access", {"name": e.text, "on": false}); close(), true)]))
		say("Builders: " + (", ".join(data.access) if not (data.access as Array).is_empty() else "only you"), 15))

func news() -> void:
	var q: Array = data.issues[_issue]
	show_panel("news", "Newsstand", 640, func() -> void:
		var t := UiKit.label("The Biscayne Ledger", 46, UiKit.TEXT, UiKit.script_font)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add(t)
		var s := UiKit.label("%s     Late edition     25 cents, free for you" % Db.date_of(int(q[0])), 14, UiKit.CYAN, UiKit.font_b)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add(s)
		var v := UiKit.col([], 8)
		if (q[1] as Array).is_empty(): v.add_child(UiKit.label("A quiet night. Only two bodies, and one of them was a manatee.", 18, UiKit.TEXT, UiKit.font_b, true))
		var k := 0
		for l: String in q[1]: v.add_child(UiKit.label(l, 20 if k == 0 else 16, UiKit.TEXT, UiKit.font_b if k == 0 else null, true)); k += 1
		var m: Array[String] = []
		for r: Array in q[2]: m.append("%s %s" % [Db.nm(int(r[0])), Db.money(r[1])])
		v.add_child(UiKit.label("On the street today: " + ", ".join(m), 15, UiKit.CYAN, null, true))
		add(UiKit.scroll(v, 250))
		var a := UiKit.button("Older", func() -> void: _issue += 1; news(), true)
		a.disabled = _issue >= data.issues.size() - 1
		var b := UiKit.button("Newer", func() -> void: _issue -= 1; news(), true)
		b.disabled = _issue == 0
		add(UiKit.row([a, b]))
		_biz("news"))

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
		add(UiKit.row([UiKit.col([UiKit.label("You", 15, UiKit.CYAN, UiKit.font_b), a]), UiKit.col([UiKit.label("House", 15, UiKit.CYAN, UiKit.font_b), b])], 60))
		if data.has("win"): say(("You win %s." if data.win else "The house takes %s.") % Db.money(data.n), 20, UiKit.CYAN if data.win else Color("ff6b8f"))
		var r := UiKit.row([])
		for n: int in [10, 50, 100, 500]: r.add_child(UiKit.button("Bet $%d" % n, func() -> void: Net.act("dice", {"n": n}), n != 10))
		add(r)
		say("Pretend money only.", 14, UiKit.SOFT))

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
