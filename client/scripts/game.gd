class_name Game
extends Node2D
## The playable world: input, prediction for the local player, interpolation for everyone else.

const SZ := Vector2(20, 40)
const DELAY := 160.0
var world := WorldView.new()
var back := Backdrop.new()
var hud := Hud.new()
var cam := Camera2D.new()
var tint := CanvasModulate.new()
var me := Avatar.new()
var gore := Gore.new()
var vhs := Vhs.new()
var hit := {} # state of the hit in this world, empty elsewhere
var others := {}
var mobs := {}
var drops := {}
var self_ := {}
var ready_ := false
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var ground := false
var zoom := 1.55
var sel := 0
var touch := {"l": false, "r": false, "j": false, "p": false, "q": false}
var _ents := Node2D.new()
var _fx := Node2D.new()
var _drops := Node2D.new()
var _send := 0.0
var _punch := 0.0
var _coyote := 0.0
var _shake := 0.0
var _rain := CPUParticles2D.new()
var _cursor := Vector2i(-1, -1)
var _last_sent := Vector2.ZERO
var _idle := 0.0
var _held_break := false
var _near_at := Vector2i(-1, -1) # the object F would use
var _near_t := 0.0
var _tags := Node2D.new()
var _roll := 0.0
var _outfit := {
	"thug": {"look": {"g": 0, "hair": 0}, "wear": {"top": "thug", "hat": "thug"}, "hold": 204}, "gunman": {"look": {"g": 0, "hair": 0}, "wear": {"top": "gunman", "face": 240}, "hold": 205},
	"heavy": {"look": {"g": 0, "hair": 1}, "wear": {"top": "heavy", "neck": 250}, "hold": 212}, "boss": {"name": "Perla Salazar", "look": {"g": 1, "hair": 3}, "wear": {"top": "boss", "neck": 250}, "hold": 207},
	"cop": {"name": "Officer", "look": {"g": 0, "hair": 1}, "wear": {"top": "cop", "hat": "cop", "face": 240}, "hold": 204}, "vice": {"name": "Vice Squad", "look": {"g": 0, "hair": 3}, "wear": {"top": "vice", "face": 240}, "hold": 205},
	"muscle": {"look": {"g": 0, "hair": 0}, "wear": {"top": "muscle", "face": 240}, "hold": 207}}

func _ready() -> void:
	add_child(back)
	add_child(tint)
	add_child(world)
	gore.world = world
	add_child(gore)
	gore.z_index = 3
	add_child(_tags)
	_tags.z_index = 7
	add_child(_drops)
	add_child(_ents)
	add_child(_fx)
	_ents.z_index = 5
	_fx.z_index = 30
	_drops.z_index = 4
	me.z_index = 6
	add_child(me)
	add_child(cam)
	cam.position_smoothing_enabled = false
	_setup_rain()
	vhs.layer = 5
	add_child(vhs)
	hud.game = self
	add_child(hud)
	Net.message.connect(_on)
	Net.crew.connect(func(who: String, t: String) -> void: hud.crew_chat(who, t))

func _setup_rain() -> void:
	_rain.amount = 220
	_rain.lifetime = 0.7
	_rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_rain.emission_rect_extents = Vector2(620, 10)
	_rain.direction = Vector2(-0.15, 1)
	_rain.spread = 0
	_rain.initial_velocity_min = 800
	_rain.initial_velocity_max = 950
	_rain.gravity = Vector2.ZERO
	_rain.scale_amount_min = 1
	_rain.color = Color(0.75, 0.88, 1, 0.4)
	var im := Image.create(1, 14, false, Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	_rain.texture = ImageTexture.create_from_image(im)
	_rain.emitting = false
	_rain.z_index = 25
	add_child(_rain)

# --- messages from the server --------------------------------------------------------------
func _on(op: int, d: Variant) -> void:
	match op:
		Net.WORLD: _world(d)
		Net.SNAP: _snap(d)
		Net.TILES: if ready_: world.apply(d)
		Net.JOIN: if d.id != Net.me: _other(d)
		Net.LEAVE:
			if others.has(d.id): hud.chat("", others[d.id].node.label + " left."); others[d.id].node.queue_free(); others.erase(d.id)
		Net.LOOK:
			if d.id == Net.me: me.set_public(d)
			elif others.has(d.id): others[d.id].node.set_public(d)
		Net.SAY:
			if d.has("sys"): hud.chat("", d.t)
			else:
				hud.chat(d.name, d.t)
				var n: Avatar = me if d.id == Net.me else (others[d.id].node if others.has(d.id) else null)
				if n: n.say(d.t)
		Net.SELF:
			var first := self_.is_empty()
			self_ = d
			me.hp = d.hp
			if d.chill == "" and (me.emote == "relax" or me.emote == "dance") and me.emote_t > 100: me.emote_t = 0.01
			hud.update_self(first)
		Net.DROPS: _set_drops(d)
		Net.FX: _effect(d)
		Net.UI: hud.open_ui(d)
		Net.TOAST: hud.toast(d.t, d.bad)
		Net.CORRECT:
			pos = Vector2(d.x, d.y)
			vel = Vector2.ZERO
		Net.ENV:
			if d.has("env"): back.env = d.env; Net.sync_clock(d.now); _weather()
			if d.has("hit"): hit = d.hit; hud.update_hit()
			if d.has("fronts"): _fronts(d.fronts)
			if d.has("owner"): world.info.merge(d, true); hud.update_place()
		Net.GO: hud.travelling(d.to)

func _world(d: Dictionary) -> void:
	ready_ = false
	Net.sync_clock(d.now)
	for k: String in others: others[k].node.queue_free()
	others.clear()
	for k: int in mobs: mobs[k].node.queue_free()
	mobs.clear()
	world.load_world(d)
	gore.clear()
	hit = {}
	hud.update_hit()
	for c in _tags.get_children(): c.queue_free()
	back.pulse = d.name in Db.eco.hits
	back.set_zone(d.last if not d.zone else d.name, d.indoor)
	back.env = d.env
	pos = Vector2(d.x, d.y)
	vel = Vector2.ZERO
	for p: Dictionary in d.players:
		if p.id == Net.me: me.set_public(p)
		else: _other(p)
	_set_drops(d.drops)
	cam.position = pos
	ready_ = true
	hud.arrived()
	_weather()
	Sfx.music("music_hit" if d.name in Db.eco.hits else "music_night" if d.name == "CLUB" else ("music_wild" if d.name in ["EVERGLADES", "KEYS"] else "music_drive"))

func _weather() -> void:
	var r: bool = float(back.env.get("rain", 0)) > 0 and not back.indoor
	_rain.emitting = r
	Sfx.ambience("amb_rain" if r else ("amb_beach" if back.zone in ["OCEANDRIVE", "KEYS", "PORT"] else ("amb_swamp" if back.zone == "EVERGLADES" else "")))

func _other(d: Dictionary) -> void:
	if others.has(d.id): others[d.id].node.queue_free()
	var a := Avatar.new()
	a.show_hp = true
	_ents.add_child(a)
	a.set_public(d)
	a.position = Vector2(d.x, d.y)
	others[d.id] = {"node": a, "buf": []}

func _snap(d: Dictionary) -> void:
	if not ready_: return
	var seen := {}
	for p: Array in d.p:
		if p[0] == Net.me or not others.has(p[0]): continue
		var o: Dictionary = others[p[0]]
		o.buf.append([float(d.t), Vector2(p[1], p[2])])
		if o.buf.size() > 20: o.buf.pop_front()
		o.node.facing = int(p[3])
		o.node.airborne = p[4] == "jump"
		o.node.hp = p[5]
	for m: Array in d.m:
		var id := int(m[0])
		seen[id] = true
		if not mobs.has(id): mobs[id] = {"node": _mob(m[1]), "buf": [], "t": m[1], "hp": 100.0}; mobs[id].node.position = Vector2(m[2], m[3])
		var o: Dictionary = mobs[id]
		o.buf.append([float(d.t), Vector2(m[2], m[3])])
		if o.buf.size() > 20: o.buf.pop_front()
		if o.node is Avatar:
			var a: Avatar = o.node
			a.hp = m[5]
			a.floored = int(m[6]) == 3
			if int(m[6]) == 2 and a._gun: a.aim = m[7]; a.aim_t = 0.5
			if is_nan(a.aim): a.facing = int(m[4])
			if int(m[6]) == 1 and o.get("st", 0) == 0 and m[1] in ["thug", "gunman", "heavy", "boss"]: a.alert = 0.7
			o.st = int(m[6])
		else: o.node.scale.x = int(m[4]); o.node.set_meta("hp", m[5]); o.node.queue_redraw()
	for id: int in mobs.keys():
		if not seen.has(id): mobs[id].node.queue_free(); mobs.erase(id)

func _mob(t: String) -> Node2D:
	if _outfit.has(t):
		var a := Avatar.new()
		a.show_hp = true
		_ents.add_child(a)
		var o: Dictionary = _outfit[t].duplicate(true)
		o.look.skin = randi() % 4
		if t == "thug": o.hold = [204, 208, 201][randi() % 3]; if randi() % 2: o.wear.erase("hat")
		if t == "muscle": o.crew = {"color": "4ff0ff"}; o.name = "Muscle"
		a.set_public(o)
		if t == "cop" or t == "vice": Sfx.play("siren", 0.6)
		return a
	var n := Node2D.new()
	var s := Sprite2D.new()
	s.texture = Db.part(t)
	s.scale = Vector2(0.5, 0.5)
	s.position.y = -2 if t == "gator" else -1
	n.add_child(s)
	n.set_meta("hp", 100.0)
	n.draw.connect(func() -> void:
		var hp: float = n.get_meta("hp")
		if hp < 100: n.draw_rect(Rect2(-16, -24, 32, 4), UiKit.INK); n.draw_rect(Rect2(-15, -23, 30 * hp / 100.0, 2), Color("ff5a6f")))
	_ents.add_child(n)
	return n

func _set_drops(list: Array) -> void:
	var keep := {}
	for r: Dictionary in list:
		var id := int(r.id)
		keep[id] = true
		if drops.has(id): continue
		var s := Sprite2D.new()
		s.texture = Db.icon(int(r.i))
		s.scale = Vector2(0.3, 0.3)
		var y: float = r.y
		for k in 20: # let it rest on the ground
			if world.solid(floori(r.x / 32.0), floori((y + 12) / 32.0)): break
			y += 8
		s.position = Vector2(r.x, y)
		s.set_meta("y", y)
		_drops.add_child(s)
		drops[id] = s
	for id: int in drops.keys():
		if not keep.has(id): drops[id].queue_free(); drops.erase(id)

func _who(id: String) -> Avatar:
	return me if id == Net.me else (others[id].node if others.has(id) else null)

func _effect(d: Dictionary) -> void:
	match d.k:
		"swing":
			if d.id != Net.me and others.has(d.id): others[d.id].node.swing()
		"hit": world.crack(int(d.x), int(d.y), d.p); Sfx.play("hit", _near(d.x * 32, d.y * 32))
		"break" when int(d.id) == 106: _burst(Vector2(d.x * 32 + 16, d.y * 32 + 16), 106); Sfx.play("kick", _near(d.x * 32, d.y * 32)); _shake = maxf(_shake, 3 * _near(d.x * 32, d.y * 32))
		"break": _burst(Vector2(d.x * 32 + 16, d.y * 32 + 16), int(d.id)); Sfx.play("break", _near(d.x * 32, d.y * 32))
		"dmg": float_text(Vector2(d.x, d.y), str(int(d.n)), UiKit.LEMON); Sfx.play("hit", _near(d.x, d.y))
		"hurt":
			float_text(Vector2(d.x, d.y - 24), "-%d" % int(d.n), Color("ff5a6f"))
			var a := _who(d.id)
			if a: a.hurt()
			gore.splash(Vector2(d.x, d.y - 4), 0.0 if d.f > 0 else PI, 0.4)
			if d.id == Net.me: vel = Vector2(d.f * 190, -150); _shake = 6; vhs.jolt = 0.5
			Sfx.play("hurt", _near(d.x, d.y))
		"shot": _shot(d)
		"throw": _thrown(d)
		"mswing":
			if mobs.has(int(d.m)) and mobs[int(d.m)].node is Avatar: mobs[int(d.m)].node.swing()
			Sfx.play("whoosh", 0.4)
		"kill": _kill(d)
		"plane":
			var pl := Sprite2D.new()
			pl.texture = Db.part("plane")
			pl.position = Vector2(d.x - 1500, 120)
			_fx.add_child(pl)
			Sfx.play("plane", 0.7)
			create_tween().tween_property(pl, "position:x", float(d.x) + 1500, 7.0).finished.connect(pl.queue_free)
		"cash":
			float_text(Vector2(d.x, d.y), d.t if d.has("t") else "+" + Db.money(d.n), Color("9dffb0"), 22)
			Sfx.play("cash", _near(d.x, d.y))
		"pick":
			if d.id == Net.me: float_text(Vector2(d.x, d.y - 20), "%s x%d" % [Db.nm(int(d.i)), int(d.n)], UiKit.CREAM); Sfx.play("pick", 0.7)
		"emote":
			var e := _who(d.id)
			if e: e.do_emote(d.e)
		"eat": Sfx.play("eat", _near(d.x, d.y))
		"bust": float_text(Vector2(d.x, d.y - 30), "BUSTED", Color("7fb8ff"), 30); Sfx.play("siren", _near(d.x, d.y))
		"die":
			var dead := _who(d.id)
			if dead:
				var c := Avatar.new()
				_ents.add_child(c)
				c.set_public({"look": dead.look, "wear": dead.wear, "hold": 0})
				gore.splash(Vector2(d.x, d.y), 0.0 if d.f < 0 else PI, 1.6)
				gore.body(c, Vector2(d.x, d.y), int(d.f))
			Sfx.play("splat", _near(d.x, d.y))
			if d.id == Net.me: _shake = 12; vhs.jolt = 1.0; vel = Vector2.ZERO; hud.dead(d.by)
		"dice": Sfx.play("dice", 0.8)

func _shot(d: Dictionary) -> void:
	var from := Vector2(d.x, d.y)
	var a: Avatar = _who(d.id) if d.has("id") else (mobs[int(d.m)].node as Avatar if mobs.has(int(d.m)) else null)
	var w := int(d.w)
	if a and (d.r as Array).size(): a.shoot(d.r[(d.r as Array).size() / 2][0])
	if d.get("id", "") == Net.me: from = pos + Vector2(0, -6); _shake = maxf(_shake, 5.0 if w == 212 else 2.2)
	for r: Array in d.r:
		var dir := Vector2.from_angle(r[0])
		var l := Line2D.new()
		l.points = [from + dir * 24, from + dir * maxf(26, r[1])]
		l.width = 2.2
		l.default_color = Color("ffe9a0")
		_fx.add_child(l)
		create_tween().tween_property(l, "modulate:a", 0.0, 0.1).finished.connect(l.queue_free)
	if (d.r as Array).size():
		var f := Sprite2D.new()
		f.texture = Db.part("flash")
		f.scale = Vector2(0.5, 0.5) * (1.7 if w == 212 else 1.0)
		f.rotation = d.r[(d.r as Array).size() / 2][0]
		f.position = from + Vector2.from_angle(f.rotation) * 30
		_fx.add_child(f)
		get_tree().create_timer(0.05).timeout.connect(f.queue_free)
	Sfx.play({212: "shotgun", 214: "silenced", 207: "smg", 213: "smg"}.get(w, "shot"), _near(d.x, d.y) * 0.8)

func _thrown(d: Dictionary) -> void:
	var s := Sprite2D.new()
	s.texture = Db.icon(int(d.i))
	s.scale = Vector2(0.42, 0.42)
	s.position = Vector2(d.x, d.y)
	_fx.add_child(s)
	var t := maxf(0.05, float(d.d) / 850.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(s, "position", s.position + Vector2.from_angle(d.a) * float(d.d), t)
	tw.tween_property(s, "rotation", t * 30.0, t)
	tw.finished.connect(s.queue_free)
	Sfx.play("whoosh", _near(d.x, d.y))

func _kill(d: Dictionary) -> void:
	var id := int(d.m)
	var p := Vector2(d.x, d.y)
	var hard: bool = d.how in ["execute", "melee", "throw", "car"]
	var dir := -0.3 if d.f < 0 else PI + 0.3
	if d.f < 0 and d.has("by") and d.by == Net.me: dir = -0.3 if pos.x < p.x else PI + 0.3
	gore.splash(p + Vector2(0, -4), dir, 2.0 if hard else 1.3)
	if mobs.has(id):
		gore.body(mobs[id].node, mobs[id].node.position, 1 if cos(dir) < 0 else -1)
		mobs.erase(id)
	Sfx.play("slash" if d.how in ["melee", "execute"] else "splat", _near(p.x, p.y))
	if d.how in ["melee", "execute", "fist"]: Sfx.play("splat", _near(p.x, p.y) * 0.7)
	if d.get("by", "") == Net.me and d.n > 0:
		_shake = maxf(_shake, 7.0 if hard else 4.0)
		cam.zoom *= 1.05
		_roll = 0.03 * signf(cos(dir))
		hud.combo(int(d.c), int(d.n), d.how)
		float_text(p + Vector2(0, -34), "%d%s" % [int(d.n), {"execute": " EXECUTED", "throw": " THROWN", "car": " ROAD KILL"}.get(d.how, "")], Color("ff3f93") if hard else UiKit.LEMON, 24)

## Paints the owner's name above every front that has one.
func _fronts(f: Dictionary) -> void:
	for c in _tags.get_children(): c.queue_free()
	for i in world.fg.size():
		var u: String = Db.item(world.fg[i]).get("use", "") if world.fg[i] >= 110 and world.fg[i] < 130 else ""
		if u == "" or not f.has(u): continue
		var l := UiKit.label(f[u][0], 22, Color(f[u][1]), UiKit.head)
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", UiKit.INK)
		l.scale = Vector2(0.5, 0.5)
		_tags.add_child(l)
		l.position = Vector2(i % world.w * 32 + 16, i / world.w * 32 - 74) - l.get_minimum_size() * 0.25

func _near(x: float, y: float) -> float:
	return clampf(1.0 - pos.distance_to(Vector2(x, y)) / 700.0, 0.0, 1.0)

func float_text(p: Vector2, t: String, c: Color, s := 17) -> void:
	var l := UiKit.label(t, s, c, UiKit.font_b)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", UiKit.INK)
	l.scale = Vector2(0.6, 0.6)
	_fx.add_child(l)
	l.position = p - l.get_minimum_size() * 0.3
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 30, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.7)
	tw.finished.connect(l.queue_free)

func _burst(p: Vector2, id: int) -> void:
	var c := CPUParticles2D.new()
	c.texture = Db.icon(id)
	c.position = p
	c.one_shot = true
	c.explosiveness = 1.0
	c.amount = 9
	c.lifetime = 0.6
	c.spread = 180
	c.initial_velocity_min = 50
	c.initial_velocity_max = 130
	c.gravity = Vector2(0, 420)
	c.angular_velocity_min = -300
	c.angular_velocity_max = 300
	c.scale_amount_min = 0.07
	c.scale_amount_max = 0.15
	_fx.add_child(c)
	c.emitting = true
	get_tree().create_timer(0.8).timeout.connect(c.queue_free)

# --- every frame ---------------------------------------------------------------------------
func _process(dt: float) -> void:
	if not ready_: return
	dt = minf(dt, 0.05)
	_control(dt)
	var t := Net.now() - DELAY
	for k: String in others: _lerp(others[k], t, dt)
	for k: int in mobs: _lerp(mobs[k], t, dt)
	for k: int in drops: drops[k].position.y = float(drops[k].get_meta("y")) + sin(Time.get_ticks_msec() * 0.004 + k) * 2.0
	me.position = pos
	me.speed = absf(vel.x)
	me.airborne = not ground and world.tile(floori(pos.x / 32), floori(pos.y / 32)) != 13
	_shake = move_toward(_shake, 0, dt * 18)
	var vs := get_viewport_rect().size
	cam.zoom = cam.zoom.lerp(Vector2(zoom, zoom), minf(1, dt * 8))
	var half := vs / cam.zoom / 2
	var tgt := pos + Vector2(0, -20 - half.y * 0.22)
	var lim := Vector2(world.w, world.h) * 32.0
	tgt.x = lim.x / 2 if half.x * 2 > lim.x else clampf(tgt.x, half.x, lim.x - half.x)
	tgt.y = minf(tgt.y, lim.y - half.y)
	cam.position = cam.position.lerp(tgt, minf(1, dt * 10))
	_roll = move_toward(_roll, 0.0, dt * 0.25)
	cam.ignore_rotation = false
	cam.rotation = _roll + (sin(Time.get_ticks_msec() * 0.0007) * 0.012 if back.pulse else 0.0)
	cam.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	back.cam = cam.position
	_rain.position = cam.position - Vector2(0, half.y + 10)
	var dk := 0.75 if back.indoor else back.dark
	tint.color = Color.WHITE.lerp(Color(0.62, 0.5, 0.9), dk * 0.85) if not back.pulse else Color.WHITE.lerp(Color.from_hsv(fposmod(Time.get_ticks_msec() * 0.00005, 1.0), 0.45, 1.0), 0.28)
	_find_near(dt)
	world.night(dk)
	queue_redraw()

func _lerp(o: Dictionary, t: float, dt: float) -> void:
	var b: Array = o.buf
	if b.is_empty(): return
	while b.size() > 2 and b[1][0] < t: b.pop_front()
	var p: Vector2 = b[-1][1]
	if b.size() > 1 and b[0][0] <= t: p = (b[0][1] as Vector2).lerp(b[1][1], clampf((t - b[0][0]) / maxf(1, b[1][0] - b[0][0]), 0, 1))
	elif b.size() > 1: p = b[0][1]
	var n: Node2D = o.node
	var was := n.position
	n.position = p if was.distance_to(p) > 200 else was.lerp(p, minf(1, dt * 22))
	if n is Avatar: n.speed = lerpf(n.speed, absf(n.position.x - was.x) / maxf(dt, 0.001), 0.3)

func _key(k: Key) -> bool:
	return Input.is_key_pressed(k) and not hud.typing()

func _control(dt: float) -> void:
	var dir := 0
	if _key(KEY_A) or _key(KEY_LEFT) or touch.l: dir -= 1
	if _key(KEY_D) or _key(KEY_RIGHT) or touch.r: dir += 1
	var up: bool = _key(KEY_W) or _key(KEY_UP) or touch.j
	var down := _key(KEY_S) or _key(KEY_DOWN)
	if hud.blocking() or hud.running(): dir = 0; up = false
	var wear: Dictionary = self_.get("wear", {})
	var feet := Db.item(int(wear.get("feet", 0)))
	var sp := 160.0 * maxf(maxf(float(Db.item(me.ride).get("speed", 1.0)), float(feet.get("speed", 1.0))), 1.2 if int(wear.get("mask", 0)) == 291 else 1.0)
	var wet := world.tile(floori(pos.x / 32), floori(pos.y / 32)) == 13
	if wet: sp *= 0.6
	vel.x = move_toward(vel.x, dir * sp, dt * 1400)
	if dir: me.facing = dir
	if Db.kind(sel) == "gun" and not DisplayServer.is_touchscreen_available() and not hud.blocking():
		me.aim = _angle(); me.aim_t = 0.2; me.facing = -1 if cos(me.aim) < 0 else 1
	_coyote = 0.09 if ground else _coyote - dt
	if up and (_coyote > 0 or wet):
		vel.y = -430.0 * float(feet.get("jump", 1.0)) if not wet else maxf(vel.y - 1500 * dt, -190)
		if not wet and _coyote > 0: Sfx.play("jump", 0.5)
		_coyote = 0
	vel.y = minf(vel.y + (420.0 if wet else 1100.0) * dt, 110.0 if wet else 500.0)
	var n := pos + Vector2(vel.x * dt, 0)
	if world.hits(n, SZ): vel.x = 0
	else: pos.x = n.x
	n = pos + Vector2(0, vel.y * dt)
	ground = false
	if world.hits(n, SZ):
		if vel.y > 0:
			ground = true
			var y := floorf((n.y + 20) / 32.0) * 32.0 - 20.01
			if not world.hits(Vector2(pos.x, y), SZ): pos.y = y
		vel.y = 0
	else:
		if vel.y > 0 and not down:
			var a := floori((pos.y + 20) / 32.0)
			var b := floori((n.y + 20) / 32.0)
			if b > a and Db.kind(world.tile(floori(pos.x / 32), b)) == "platform":
				n.y = b * 32.0 - 20.01
				vel.y = 0
				ground = true
		pos.y = n.y
	pos.x = clampf(pos.x, 11, world.w * 32 - 11)
	_send -= dt
	_idle += dt
	if _send <= 0 and (pos.distance_to(_last_sent) > 0.5 or _idle > 1.0):
		_send = 0.1
		_idle = 0
		_last_sent = pos
		Net.send(Net.MOVE, {"x": snappedf(pos.x, 0.01), "y": snappedf(pos.y, 0.01), "f": me.facing, "a": "" if ground else "jump"})
	_punch -= dt
	if not hud.blocking() and not hud.running():
		if _key(KEY_SPACE) or touch.p: _punch_facing(down)
		elif _held_break and Db.kind(sel) == "gun" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _shoot(_angle())
		elif _held_break: _swing_at(_mouse_tile())
		elif dir and vel.x == 0.0:
			# leaning on a cheap door is enough to kick it in
			var door := Vector2i(floori((pos.x + dir * 20) / 32), floori((pos.y + 8) / 32))
			if world.tile(door.x, door.y) == 106: _punch_at(door)
		if touch.q: touch.q = false; throw_held()

func _angle() -> float:
	return (get_global_mouse_position() - pos - Vector2(0, -6)).angle()

## Without a mouse, fire at the closest enemy in front, or straight ahead.
func _auto_aim() -> float:
	var best := 420.0
	var a := 0.0 if me.facing > 0 else PI
	for k: int in mobs:
		if mobs[k].t == "muscle": continue
		var d: Vector2 = mobs[k].node.position - pos
		if d.length() < best and (d.x * me.facing > 0 or d.length() < 60) and absf(d.y) < 130: best = d.length(); a = (d + Vector2(0, 6)).angle()
	return a

func throw_held() -> void:
	if Db.kind(sel) in ["tool", "gun"]: Net.act("fling", {"a": _auto_aim() if DisplayServer.is_touchscreen_available() else _angle()}); me.swing()

func _find_near(dt: float) -> void:
	_near_t -= dt
	if _near_t > 0: return
	_near_t = 0.15
	var best := 64.0
	_near_at = Vector2i(-1, -1)
	var c := Vector2i(floori(pos.x / 32), floori(pos.y / 32))
	for y in range(c.y - 1, c.y + 2):
		for x in range(c.x - 2, c.x + 3):
			var it := Db.item(world.tile(x, y))
			if not (it.has("use") or it.has("chill")) or it.get("use", "") == "deed": continue
			var d := Vector2(x * 32 + 16, y * 32 + 16).distance_to(pos)
			if d < best: best = d; _near_at = Vector2i(x, y)
	hud.prompt("" if _near_at.x < 0 or hud.blocking() else Db.nm(world.tile(_near_at.x, _near_at.y)))

func near_use() -> String:
	return Db.item(world.tile(_near_at.x, _near_at.y)).get("use", "") if _near_at.x >= 0 else ""

func use_near() -> void:
	if _near_at.x >= 0: _open(_near_at)

func _open(o: Vector2i) -> void:
	if world.tile(o.x, o.y) == 100: hud.open_map()
	else: Net.act("open", {"x": o.x, "y": o.y})

func _mouse_tile() -> Vector2i:
	var m := get_global_mouse_position()
	return Vector2i(floori(m.x / 32), floori(m.y / 32))

func _punch_facing(down: bool) -> void:
	var c := Vector2i(floori(pos.x / 32), floori(pos.y / 32))
	if Db.kind(sel) == "gun":
		_shoot(_auto_aim() if DisplayServer.is_touchscreen_available() else (_angle() if _key(KEY_SPACE) else _auto_aim()))
		return
	var tries: Array[Vector2i] = [c + Vector2i(0, 1)] if down else [c + Vector2i(me.facing, 0), c + Vector2i(me.facing, -1), c + Vector2i(me.facing, 1), c]
	for t in tries:
		var id := world.tile(t.x, t.y)
		if id and int(Db.item(id).get("hard", 0)) > 0: _punch_at(t); return
	_punch_at(c + Vector2i(me.facing, 0))

func _shoot(a: float) -> void:
	if _punch > 0: return
	_punch = float(Db.item(sel).get("rate", 450)) / 1000.0 + 0.02
	Net.act("shoot", {"a": snappedf(a, 0.001)})

## A swing at something out of reach still hits whatever is right in front.
func _swing_at(t: Vector2i) -> void:
	if Vector2(t.x * 32 + 16, t.y * 32 + 16).distance_to(pos) < 120: _punch_at(t); return
	me.facing = 1 if get_global_mouse_position().x > pos.x else -1
	_punch_facing(false)

func _punch_at(t: Vector2i) -> void:
	if _punch > 0: return
	_punch = 0.2
	me.swing()
	Sfx.play("whoosh", 0.25)
	Net.send(Net.PUNCH, {"x": t.x, "y": t.y})

func select(id: int) -> void:
	sel = maxi(id, 0)
	me.hold = sel
	me.refresh()
	Net.act("hold", {"i": sel})

func _unhandled_input(e: InputEvent) -> void:
	if not ready_: return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_held_break = e.pressed
			if e.pressed: me.facing = 1 if get_global_mouse_position().x > pos.x else -1
		elif not e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT: _held_break = false
		elif e.button_index == MOUSE_BUTTON_LEFT: _click()
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP: hud.cycle(-1) if not e.ctrl_pressed else set_zoom(1.1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: hud.cycle(1) if not e.ctrl_pressed else set_zoom(1 / 1.1)
	elif e is InputEventKey and e.pressed and not e.echo: hud.key(e)

func set_zoom(k: float) -> void:
	zoom = clampf(zoom * k, 1.0, 2.6)

func _click() -> void:
	if hud.blocking(): hud.close(); return
	if hud.running(): return
	var m := get_global_mouse_position()
	var t := _mouse_tile()
	me.facing = 1 if m.x > pos.x else -1
	var k := Db.kind(sel)
	if hud.break_mode: _held_break = true; return
	for q: int in mobs:
		if (mobs[q].node as Node2D).position.distance_to(m) < 30 and mobs[q].t != "muscle" and k != "gun": _held_break = true; return
	for id: String in others:
		if k != "gun" and Rect2((others[id].node as Node2D).position - Vector2(16, 46), Vector2(32, 70)).has_point(m): hud.player_menu(id, others[id].node.label); return
	var o := world.object_at(m)
	if k == "gun":
		var foe := false
		for q: int in mobs: foe = foe or (mobs[q].t != "muscle" and mobs[q].node.position.distance_to(pos) < 420)
		if foe or o.x < 0 or Vector2(o.x * 32 + 16, o.y * 32 + 16).distance_to(pos) > 150:
			_held_break = true
			if DisplayServer.is_touchscreen_available(): _shoot(_angle()); _held_break = false
			return
	# Tall objects should not get in the way of building in the empty tiles behind them.
	var building: bool = world.builder() and world.tile(t.x, t.y) == 0 and k in ["block", "bg", "platform", "deco", "door", "seed"]
	if o.x >= 0 and not building:
		if Vector2(o.x * 32 + 16, o.y * 32 + 16).distance_to(pos) > 150: hud.toast("Too far away. Walk closer.", false); return
		_open(o)
		return
	if Db.kind(world.tile(t.x, t.y)) == "crop" and k != "seed": Net.send(Net.PUNCH, {"x": t.x, "y": t.y}); me.swing(); return
	if sel == 0 or k == "tool" and sel != 200: _held_break = true; return
	if k in ["good", "contraband", "food", "wear", "vehicle"]: hud.item_action(sel); return
	Net.send(Net.USE, {"x": t.x, "y": t.y, "i": sel})
	me.swing()
	Sfx.play("place", 0.5)

func _draw() -> void:
	if not ready_ or hud.blocking() or DisplayServer.is_touchscreen_available(): return
	var t := _mouse_tile()
	if not _fx.draw.is_connected(_draw_cursor): _fx.draw.connect(_draw_cursor)
	if Vector2(t.x * 32 + 16, t.y * 32 + 16).distance_to(pos) < 150:
		_cursor = t
	else: _cursor = Vector2i(-1, -1)
	_fx.queue_redraw()

func _draw_cursor() -> void:
	if hud.blocking(): return
	if Db.kind(sel) == "gun":
		var m := _fx.get_global_mouse_position()
		for q: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]: _fx.draw_line(m + q * 4, m + q * 10, UiKit.PINK, 2)
		return
	if _cursor.x >= 0: _fx.draw_rect(Rect2(_cursor.x * 32 + 1, _cursor.y * 32 + 1, 30, 30), Color(1, 1, 1, 0.55), false, 1.5)
