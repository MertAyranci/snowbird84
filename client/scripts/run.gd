class_name RunView
extends Control
## Night Run: a palm highway drawn as a stack of road slices. The server dealt the traffic and keeps the score.
## The same road, on autopilot, is what you see while travelling.

signal closed()
var auto := false
var rows: Array = []
var secs := 45.0
var lives := 3
var hits := 0
var bags := 0
var _t0 := 0.0
var _lane := 1
var _x := -0.5
var _z := 0.0
var _boom := 0.0
var _done := {}
var _end := {}
var _btn: Button
var _touch_x := 0.0
const FAR := 90.0
const CAM := 1.15
const COLORS := ["2ee6ff", "ffd23f", "ff4a4a", "b07bff", "f4f0ff", "7dff8a"]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_t0 = _ms()

func _ms() -> float:
	return Time.get_ticks_usec() / 1000.0

func begin(d: Dictionary) -> void:
	rows = d.rows
	secs = d.secs
	lives = int(d.lives)
	_t0 = _ms() + float(d.lead)
	Sfx.music("music_run")

func state(d: Dictionary) -> void:
	hits = int(d.hits)
	bags = int(d.bags)

func finish(d: Dictionary) -> void:
	_end = d
	hits = int(d.hits)
	bags = int(d.bags)
	Sfx.play("done" if d.ok else "crash")
	_btn = UiKit.button("Take the money" if d.ok else "Walk home", func() -> void: closed.emit())
	add_child(_btn)
	_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_btn.position.y += 120

func _steer(d: int) -> void:
	if auto or not _end.is_empty(): return
	var l := clampi(_lane + d, 0, 3)
	if l == _lane: return
	_lane = l
	Net.act("run", {"op": "lane", "l": l})
	Sfx.play("whoosh", 0.4)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _steer(-1 if e.position.x < size.x / 2 else 1)

func _unhandled_key_input(e: InputEvent) -> void:
	if auto or not e.pressed or e.echo or not is_visible_in_tree(): return
	if e.keycode in [KEY_A, KEY_LEFT]: _steer(-1)
	elif e.keycode in [KEY_D, KEY_RIGHT]: _steer(1)
	elif e.keycode == KEY_ENTER and _btn: closed.emit()

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	var t := _ms() - _t0
	_z = t / 1000.0 * 26.0
	_x = lerpf(_x, (_lane - 1.5) if not auto else 0.5 + sin(t * 0.0004) * 0.4, minf(1, dt * 12))
	_boom = maxf(0, _boom - dt * 1.6)
	if not auto and _end.is_empty():
		for k in rows.size():
			if _done.has(k) or t < rows[k][0]: continue
			_done[k] = true
			if int(rows[k][1]) & (1 << _lane): _boom = 1.0; Sfx.play("crash")
			elif int(rows[k][2]) == _lane: Sfx.play("cash", 0.7)
	queue_redraw()

func _curve(z: float) -> float:
	return sin(z * 0.012) * 1.6 + sin(z * 0.031) * 0.5

func _at(x: float, d: float) -> Vector3: # screen x, y and scale of a road point at distance d
	var s := CAM / (CAM + d * 0.16)
	var bend := (_curve(_z + d) - _curve(_z)) * d * 0.035
	return Vector3(size.x * 0.5 + (x * 0.95 - _x * 0.72 + bend) * s * size.y * 0.42, size.y * 0.44 + s * size.y * 0.52, s)

func _quad(x0: float, x1: float, d0: float, d1: float, c: Color) -> void:
	var a := _at(x0, d0); var b := _at(x1, d0); var e := _at(x1, d1); var f := _at(x0, d1)
	if a.y - e.y < 0.4: return
	draw_primitive(PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(e.x, e.y), Vector2(f.x, f.y)]), PackedColorArray([c, c, c, c]), PackedVector2Array())

func _draw() -> void:
	var W := size.x
	var H := size.y
	var hz := H * 0.445
	for k in 14: draw_rect(Rect2(0, hz * k / 14.0, W, hz / 14.0 + 1), Color("12063a").lerp(Color("ff4f9f"), pow(k / 13.0, 1.7)))
	var sun := Vector2(W * 0.5 - _curve(_z) * 50 - _x * 8, hz - H * 0.075)
	var r := H * 0.17
	draw_circle(sun, r * 1.35, Color(1, 0.4, 0.6, 0.12))
	for k in 60:
		var y := -r + k * r * 2 / 60.0
		if k > 26 and k % 7 < 2: continue
		var hw := sqrt(maxf(0, r * r - y * y))
		draw_rect(Rect2(sun.x - hw, sun.y + y, hw * 2, r * 2 / 60.0 + 0.6), Color("ffe86b").lerp(Color("ff2f8f"), k / 59.0))
	for k in 34: # skyline
		var h := (0.03 + 0.085 * absf(sin(k * 12.9898))) * H
		var x := fposmod(k * W / 30.0 - _curve(_z) * 70 - _x * 12, W * 34 / 30.0) - W / 20.0
		draw_rect(Rect2(x, hz - h, W / 30.0 + 2, h + 2), Color("24104a"))
		for q in 4: if (k * 7 + q * 3) % 5 < 2: draw_rect(Rect2(x + 6 + q * W / 150.0, hz - h + 8 + (q * 13 + k * 5) % int(maxf(1, h - 10)), 3, 3), Color("ffd98a") if q % 2 else Color("4ff0ff"))
	draw_rect(Rect2(0, hz, W, H - hz), Color("160a36"))
	var step := 3.0
	var n0 := floorf(_z / step)
	for k in range(int(FAR / step), -1, -1):
		var d0 := maxf(0.0, (n0 + k) * step - _z)
		var d1 := (n0 + k + 1) * step - _z
		var odd := int(n0 + k) % 2 == 0
		var fog := clampf(1.0 - d0 / FAR, 0, 1)
		_quad(-14, 14, d0, d1, Color("1d0d45").lerp(Color("2a1258"), 1.0 if odd else 0.0).lerp(Color("7a2a7f"), 1 - fog))
		_quad(-2.35, 2.35, d0, d1, Color("ff3f93") if odd else Color("4ff0ff"))
		_quad(-2.2, 2.2, d0, d1, Color("2b2340").lerp(Color("241c38"), 1.0 if odd else 0.0).lerp(Color("5a2a6a"), (1 - fog) * 0.8))
		if odd:
			for l: float in [-1.0, 0.0, 1.0]: _quad(l - 0.03, l + 0.03, d0, d1, Color(1, 0.95, 0.8, 0.85))
	var things: Array = [] # far to near: [distance, kind, x, look]
	for k in 16:
		var z := (floorf(_z / 7.0) + k) * 7.0
		if z - _z > 0.4: things.append([z - _z, "palm", -3.3 - fposmod(z, 3.0) * 0.4, k]); things.append([z - _z, "palm" if int(z / 7.0) % 3 else "sign", 3.3 + fposmod(z, 4.0) * 0.3, int(z / 7.0)])
	if _end.is_empty():
		var t := _ms() - _t0
		for q: Array in rows:
			var d: float = (q[0] - t) / 1000.0 * 26.0
			if d < 0.1 or d > FAR: continue
			for l in 4: if int(q[1]) & (1 << l): things.append([d, "car", l - 1.5, int(q[3]) + l])
			if int(q[2]) >= 0: things.append([d, "bag", int(q[2]) - 1.5, 0])
	things.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for q: Array in things:
		var p := _at(q[2], q[0])
		var s := p.z * H * 0.42
		match q[1]:
			"palm": _palm(Vector2(p.x, p.y), s, -1.0 if q[2] < 0 else 1.0)
			"sign":
				var c := Color(COLORS[int(q[3]) % 6])
				draw_rect(Rect2(p.x - s * 0.02, p.y - s * 1.3, s * 0.04, s * 1.3), Color("24104a"))
				draw_rect(Rect2(p.x - s * 0.32, p.y - s * 1.7, s * 0.64, s * 0.42), Color("1a0a36"))
				draw_rect(Rect2(p.x - s * 0.32, p.y - s * 1.7, s * 0.64, s * 0.42), c, false, maxf(1, s * 0.03))
				if s > 30: draw_string(UiKit.neon, Vector2(p.x - s * 0.32, p.y - s * 1.42), ["MOTEL", "BAR", "GIRLS", "PAWN", "CLUB", "GAS"][int(q[3]) % 6], HORIZONTAL_ALIGNMENT_CENTER, s * 0.64, int(clampf(s * 0.17, 8, 90)), c)
			"car": _car(Vector2(p.x, p.y), s * 0.66, Color(COLORS[int(q[3]) % 6]) if int(q[3]) % 6 != 4 else Color("f4f0ff"), int(q[3]) % 6 == 4)
			"bag":
				var y := p.y - s * 0.22 - absf(sin(_ms() * 0.006)) * s * 0.08
				draw_circle(Vector2(p.x, y), s * 0.26, Color(0.3, 1, 0.6, 0.22))
				draw_texture_rect(Db.icon(182), Rect2(p.x - s * 0.19, y - s * 0.19, s * 0.38, s * 0.38), false)
	var me := _at(_x * 1.0, 0.7)
	var sh := Vector2(randf_range(-9, 9), randf_range(-6, 6)) * _boom
	_car(Vector2(lerpf(W * 0.5, me.x, 0.9), H * 0.955) + sh, H * 0.3, Color("ff3f93"), false, true)
	if _boom > 0.5: draw_rect(Rect2(0, 0, W, H), Color(1, 0.2, 0.2, (_boom - 0.5) * 0.6))
	if auto: return
	var left := maxf(0, secs - (_ms() - _t0) / 1000.0)
	_text("%0.0f" % left if _ms() > _t0 else "GO", Vector2(W / 2, 64), 56, Color("ffe86b"), UiKit.neon)
	_text("%d kilos" % bags, Vector2(W * 0.14, 50), 26, Color("7dff8a"))
	_text("Damage %d / %d" % [hits, lives], Vector2(W * 0.86, 50), 26, Color("ff6b7f") if hits else UiKit.CREAM)
	if _ms() - _t0 < 2500: _text("A and D change lanes. Grab the bags, dodge everything else.", Vector2(W / 2, H * 0.3), 24, UiKit.CREAM)
	if not _end.is_empty():
		draw_rect(Rect2(0, H * 0.28, W, H * 0.4), Color(0.05, 0.02, 0.12, 0.82))
		_text("DELIVERED" if _end.ok else "WRECKED", Vector2(W / 2, H * 0.4), 70, Color("4ff0ff") if _end.ok else Color("ff4a5f"), UiKit.neon)
		_text("%d kilos, %s in dirty cash%s" % [int(_end.bags), Db.money(_end.pay), "  ·  not a scratch" if _end.ok and int(_end.hits) == 0 else ""], Vector2(W / 2, H * 0.49), 26, UiKit.CREAM)

func _text(t: String, p: Vector2, s: int, c: Color, f: Font = null) -> void:
	if f == null: f = UiKit.head
	draw_string_outline(f, p - Vector2(size.x / 2, 0), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, 12, UiKit.INK)
	draw_string(f, p - Vector2(size.x / 2, 0), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, c)

func _palm(p: Vector2, s: float, lean: float) -> void:
	var top := p + Vector2(-lean * s * 0.18, -s * 1.75)
	draw_line(p, top, Color("1b0a33"), maxf(1.5, s * 0.075))
	for k in 9:
		var a := PI * (1.1 - 1.2 * k / 8.0)
		var out := Vector2(cos(a), -sin(a) * 0.62)
		var tip := top + out * s * 0.72 + Vector2(0, s * 0.3)
		var mid := top + out * s * 0.46
		var th := s * 0.13
		if s < 14: draw_line(top, tip, Color("2c1150"), 1.5); continue
		draw_colored_polygon(PackedVector2Array([top + Vector2(0, -th * 0.4), mid + Vector2(0, -th * 0.5), tip, mid + Vector2(-out.x * th * 0.6, th * 1.1), top + Vector2(0, th * 0.4)]), Color("2c1150") if k % 2 else Color("381560"))
		if s > 50: draw_polyline(PackedVector2Array([top, mid + Vector2(0, -th * 0.5), tip]), Color("ff4fa8", 0.55), maxf(1, s * 0.012))

func _car(p: Vector2, w: float, c: Color, cop: bool, mine := false) -> void:
	var h := w * 0.42
	var f := func(x: float, y: float, a: float, b: float, col: Color) -> void: draw_rect(Rect2(p.x + x * w, p.y - y * h, a * w, b * h), col)
	draw_circle(p + Vector2(0, 0), w * 0.5, Color(0, 0, 0, 0.12))
	for x: float in [-0.45, 0.3]: f.call(x, 0.22, 0.15, 0.24, Color("0d0818"))
	f.call(-0.5, 0.72, 1.0, 0.54, c.darkened(0.15))
	f.call(-0.5, 0.72, 1.0, 0.12, c.lightened(0.25))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-0.38 * w, -0.72 * h), p + Vector2(-0.28 * w, -1.18 * h), p + Vector2(0.28 * w, -1.18 * h), p + Vector2(0.38 * w, -0.72 * h)]), c.darkened(0.3))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-0.32 * w, -0.76 * h), p + Vector2(-0.25 * w, -1.1 * h), p + Vector2(0.25 * w, -1.1 * h), p + Vector2(0.32 * w, -0.76 * h)]), Color("2a1f5a"))
	f.call(-0.46, 0.55, 0.26, 0.16, Color("ff2f4a")); f.call(0.2, 0.55, 0.26, 0.16, Color("ff2f4a"))
	f.call(-0.11, 0.5, 0.22, 0.18, Color("f4ead6"))
	if cop:
		var on := int(_ms() / 130) % 2 == 0
		f.call(-0.2, 1.3, 0.2, 0.13, Color("ff2f4a") if on else Color("5a1020")); f.call(0.0, 1.3, 0.2, 0.13, Color("2f6bff") if not on else Color("10205a"))
	if mine:
		draw_circle(p + Vector2(-0.33 * w, -0.47 * h), w * 0.12, Color(1, 0.2, 0.35, 0.25)); draw_circle(p + Vector2(0.33 * w, -0.47 * h), w * 0.12, Color(1, 0.2, 0.35, 0.25))
		if w > 100: draw_string(UiKit.font_b, p + Vector2(-0.11 * w, -0.36 * h), "BIRD 84", HORIZONTAL_ALIGNMENT_CENTER, 0.22 * w, int(w * 0.045), UiKit.INK)
