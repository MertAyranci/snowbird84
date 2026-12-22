class_name Avatar
extends Node2D
## A person built from separate parts, so clothes combine and poses are animated in code.

var look := {}
var wear := {}
var hold := 0
var ride := 0
var label := ""
var state := ""
var facing := 1
var speed := 0.0
var airborne := false
var hp := 100.0
var show_hp := false
var emote := ""
var emote_t := 0.0
var _t := randf() * 9.0
var _swing := 0.0
var _kick := 0.0
var _flash := 0.0
var _blink := 3.0
var _gun: AtlasTexture
var _s := {}
var _body := Node2D.new()
var _bubble := ""
var _bubble_t := 0.0
var aim := NAN # world angle of the weapon, NAN when it hangs loose
var aim_t := 0.0
var floored := false
var dead := false
var alert := 0.0
var tag := Color("fff4e3")
const TWO_HANDS := [211, 212, 213, 209]

func _ready() -> void:
	add_child(_body)
	for n: String in ["arm_b", "slv_b", "leg_b", "shoe_b", "leg_f", "shoe_f", "top", "neck", "vehicle", "head", "eyes", "face", "hair", "hat", "mask", "item", "arm_f", "slv_f"]:
		var s := Sprite2D.new()
		s.scale = Vector2(0.5, 0.5)
		_body.add_child(s)
		_s[n] = s
	for n: String in ["arm_b", "slv_b", "arm_f", "slv_f", "leg_b", "leg_f"]:
		_s[n].centered = false
		_s[n].offset = Vector2(-8, -3)
	_s.shoe_b.offset = Vector2(3, 0)
	_s.shoe_f.offset = Vector2(3, 0)
	refresh()

func set_public(d: Dictionary) -> void:
	look = d.get("look", {}) if d.get("look") is Dictionary else {}
	wear = d.get("wear", {})
	hold = int(d.get("hold", 0))
	ride = int(d.get("ride", 0))
	label = d.get("name", "")
	tag = Color(d.crew.color) if d.get("crew") is Dictionary else Color("fff4e3")
	refresh()

func refresh() -> void:
	if _s.is_empty(): return
	var top := str(wear.top) if wear.has("top") else "0"
	if wear.has("top") and not (wear.top is String): top = str(int(wear.top))
	var skin: Color = Db.SKIN[int(look.get("skin", 1))]
	_s.top.texture = Db.part("top_" + top)
	for q: String in ["_b", "_f"]:
		_s["arm" + q].texture = Db.part("arm_" + top)
		_s["arm" + q].modulate = skin
		_s["slv" + q].texture = Db.part("slv_" + top)
		_s["leg" + q].texture = Db.part("leg_" + top)
		_s["shoe" + q].texture = Db.part("shoe_" + str(int(wear.get("feet", 0))))
	_s.head.texture = Db.part("head")
	_s.head.modulate = skin
	_s.eyes.texture = Db.part("eyes")
	_s.hair.texture = Db.part("hair" + str(int(look.get("g", 0))))
	_s.hair.modulate = Db.HAIR[int(look.get("hair", 1))]
	_s.hat.texture = Db.part("hat_" + (str(wear.hat) if wear.get("hat") is String else str(int(wear.get("hat", 0)))))
	_s.face.texture = Db.part("face_" + str(int(wear.get("face", 0))))
	_s.neck.texture = Db.part("neck_" + str(int(wear.get("neck", 0))))
	_s.vehicle.texture = Db.part("v_" + str(ride)) if ride else null
	var masked := int(wear.get("mask", 0)) if not wear.get("mask") is String else 1
	_s.mask.texture = Db.part("mask_%d" % masked) if masked else null
	for n: String in ["head", "eyes", "face", "hair", "hat"]: _s[n].visible = not masked
	_gun = Db.part("gun_%d" % hold) if hold and Db.kind(hold) == "gun" else null
	_s.item.texture = _gun if _gun else (Db.icon(hold) if hold else null)
	queue_redraw()

func swing() -> void:
	_swing = 1.0

func shoot(a: float) -> void:
	aim = a
	aim_t = 0.7
	facing = -1 if cos(a) < 0.0 else 1
	_kick = 1.0

func hurt() -> void:
	_flash = 1.0

func say(t: String) -> void:
	_bubble = t
	_bubble_t = 5.0
	queue_redraw()

func do_emote(e: String) -> void:
	emote = e
	emote_t = 3.0 if e != "relax" and e != "dance" else 9999.0

func _process(dt: float) -> void:
	if dead: return
	_t += dt
	_kick = maxf(0.0, _kick - dt * 9.0)
	if alert > 0.0:
		alert -= dt
		queue_redraw()
	if aim_t > 0.0:
		aim_t -= dt
		if aim_t <= 0.0: aim = NAN
	_swing = maxf(0.0, _swing - dt * 5.0)
	_flash = maxf(0.0, _flash - dt * 4.0)
	_blink -= dt
	if _blink < 0.0: _blink = randf_range(2.0, 5.0)
	if emote_t > 0.0:
		emote_t -= dt
		if speed > 20.0 or emote_t <= 0.0: emote = ""; emote_t = 0.0
	if _bubble_t > 0.0:
		_bubble_t -= dt
		if _bubble_t <= 0.0: queue_redraw()
	_body.modulate = Color(1, 1, 1).lerp(Color(3, 0.6, 0.7), _flash)
	_body.scale = Vector2(0.95 * facing, 0.95)
	_s.eyes.texture = Db.part("eyes_shut" if _blink < 0.12 or emote == "relax" else "eyes")
	var run := clampf(speed / 150.0, 0.0, 1.0)
	var ph := _t * 13.0
	var a := sin(ph) * 0.75 * run
	var bob := -absf(cos(ph)) * 1.6 * run + sin(_t * 2.4) * 0.35 * (1.0 - run)
	var lb := a; var lf := -a
	var ab := -a * 1.1; var af := a * 1.1
	var tilt := 0.05 * run
	if airborne: lb = 0.5; lf = -0.6; ab = 2.3; af = -2.3; bob = 0
	if emote == "dance": bob = -absf(sin(_t * 7.5)) * 3.0; af = -2.3 + sin(_t * 7.5) * 0.7; ab = 1.0 + cos(_t * 7.5) * 0.9; lb = sin(_t * 7.5) * 0.3; lf = -lb; tilt = sin(_t * 3.75) * 0.12
	elif emote == "wave": af = -2.6 + sin(_t * 14.0) * 0.4
	elif emote == "laugh": bob = sin(_t * 22.0) * 1.2; tilt = -0.12
	elif emote == "shrug": af = -0.9; ab = 0.9; bob = -1.0
	elif emote == "relax": tilt = -0.18
	if hold and af > -1.0: af = af * 0.4 - 0.75
	if _swing > 0.0: af = -2.2 + sin((1.0 - _swing) * PI) * 2.0
	var la := NAN
	if _gun and _swing <= 0.0:
		la = atan2(sin(aim), cos(aim) * facing) if not is_nan(aim) else 0.35
		af = la - PI / 2 - _kick * 0.35
		if hold in TWO_HANDS: ab = af + 0.25
	elif hold in TWO_HANDS and _swing > 0.0: ab = af
	var oy := 0.0
	if ride: lb = -1.1; lf = -1.3; af = -1.15; ab = -1.0; bob = sin(_t * 18.0) * 0.4 * run; oy = -9.0; tilt = 0.0
	_body.rotation = tilt * facing if not floored else -PI / 2 * facing
	_body.position.y = 12.0 if floored else 0.0
	var y := bob + oy
	_put("leg_b", -3.4, 5 + oy, lb); _put("leg_f", 2.4, 5 + oy, lf)
	for q: String in ["_b", "_f"]:
		var L: Sprite2D = _s["leg" + q]
		_s["shoe" + q].position = L.position + Vector2(0, 10).rotated(L.rotation)
		_s["shoe" + q].rotation = L.rotation * 0.7
	_s.top.position = Vector2(-0.5, -1 + y); _s.neck.position = _s.top.position
	_put("arm_b", -5.6, -6 + y, ab); _put("slv_b", -5.6, -6 + y, ab)
	_put("arm_f", 4.8, -6 + y, af); _put("slv_f", 4.8, -6 + y, af)
	for n: String in ["head", "eyes", "face"]: _s[n].position = Vector2(0, -18 + y * 1.15)
	_s.hair.position = Vector2(0, -14 + y * 1.15)
	_s.mask.position = Vector2(2.6, -20 + y * 1.15)
	_s.hat.position = Vector2(0, -28 + y * 1.15)
	if _gun:
		_s.item.centered = false
		_s.item.offset = Vector2(-10, -16)
		_s.item.position = Vector2(4.8, -6 + y) + Vector2(-sin(af), cos(af)) * (10.0 - _kick * 3.0)
		_s.item.rotation = af + PI / 2
		_s.item.scale = Vector2(0.42, 0.42)
	else:
		_s.item.centered = true
		_s.item.offset = Vector2.ZERO
		var big := Db.kind(hold) == "tool"
		_s.item.position = Vector2(4.8, -6 + y) + Vector2(5 if big else 2, 15).rotated(af)
		_s.item.rotation = af + 1.0
		_s.item.scale = Vector2(0.42, 0.42) if big else Vector2(0.3, 0.3)
	_s.item.visible = hold > 0 and not ride
	if ride: _s.vehicle.position = Vector2(0 if ride == 280 else -4, 5 + bob * 0.5)

func _put(n: String, x: float, y: float, r: float) -> void:
	_s[n].position = Vector2(x, y)
	_s[n].rotation = r

func _draw() -> void:
	var f := UiKit.font_b
	if label != "":
		var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * 0.5
		draw_set_transform(Vector2(-w / 2, -40), 0, Vector2(0.5, 0.5))
		draw_string_outline(f, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 8, Color("2b1a3f"))
		draw_string(f, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, tag)
		draw_set_transform(Vector2.ZERO)
	if alert > 0.0:
		draw_set_transform(Vector2(0, -46 - sin(alert * 14.0) * 2.0))
		draw_string_outline(UiKit.head, Vector2(-5, 0), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, UiKit.INK)
		draw_string(UiKit.head, Vector2(-5, 0), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiKit.LEMON)
		draw_set_transform(Vector2.ZERO)
	if show_hp and hp < 100.0:
		draw_rect(Rect2(-16, -38, 32, 4), Color("2b1a3f"))
		draw_rect(Rect2(-15, -37, 30 * clampf(hp / 100.0, 0, 1), 2), Color("ff5a6f"))
	if _bubble_t > 0.0:
		var s := f.get_multiline_string_size(_bubble, HORIZONTAL_ALIGNMENT_CENTER, 340, 21) * 0.5
		var r := Rect2(-s.x / 2 - 7, -66 - s.y, s.x + 14, s.y + 10)
		draw_colored_polygon(PackedVector2Array([Vector2(-5, r.end.y - 1), Vector2(5, r.end.y - 1), Vector2(0, r.end.y + 6)]), Color("fff4e3"))
		draw_style_box(UiKit.bubble, r)
		draw_set_transform(Vector2(r.position.x + 7, r.position.y + 14), 0, Vector2(0.5, 0.5))
		draw_multiline_string(f, Vector2.ZERO, _bubble, HORIZONTAL_ALIGNMENT_CENTER, s.x * 2 + 1, 21, -1, Color("2b1a3f"))
		draw_set_transform(Vector2.ZERO)

## Freezes the figure on the floor. `f` is the direction it fell.
func fall(f: int) -> void:
	dead = true
	facing = f
	label = ""
	show_hp = false
	alert = 0.0
	_bubble_t = 0.0
	_body.modulate = Color(0.82, 0.74, 0.8)
	_body.scale = Vector2(0.95 * f, 0.95)
	_body.rotation = -PI / 2 * f
	_body.position.y = 13
	_s.eyes.texture = Db.part("eyes_shut")
	_s.item.visible = false
	_put("arm_f", 4.8, -6, -2.0); _put("slv_f", 4.8, -6, -2.0); _put("arm_b", -5.6, -6, 0.9); _put("slv_b", -5.6, -6, 0.9)
	_put("leg_f", 2.4, 5, -0.5); _put("leg_b", -3.4, 5, 0.35)
	_s.top.position = Vector2(-0.5, -1); _s.neck.position = _s.top.position
	for n: String in ["head", "eyes", "face"]: _s[n].position = Vector2(0, -18)
	_s.hair.position = Vector2(0, -14); _s.hat.position = Vector2(0, -28); _s.mask.position = Vector2(2.6, -20)
	for q: String in ["_b", "_f"]:
		var L: Sprite2D = _s["leg" + q]
		_s["shoe" + q].position = L.position + Vector2(0, 10).rotated(L.rotation)
		_s["shoe" + q].rotation = L.rotation
	queue_redraw()
