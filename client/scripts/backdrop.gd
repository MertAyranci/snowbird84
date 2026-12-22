class_name Backdrop
extends CanvasLayer
## Sky, sun, clouds and parallax skyline. Colours follow the shared game clock.

var zone := "OCEANDRIVE"
var indoor := false
var env := {"cloud": 0.3, "rain": 0.0}
var cam := Vector2.ZERO
var dark := 0.0
var pulse := false # hideouts cycle through colours
var fixed := -1.0 # the title screen always shows dusk
var _sky := ColorRect.new()
var _mat := ShaderMaterial.new()
var _edge := ShaderMaterial.new()
var _layers: Array = []
var _drift := 0.0
const SETS := {
	"city": [["clouds", 0.03, 0, 0.55], ["city_far", 0.06, 40, 1.0], ["city_near", 0.12, 60, 1.0], ["palms", 0.22, 130, 1.0]],
	"keys": [["clouds", 0.03, 0, 0.6], ["keys", 0.08, -10, 1.0], ["palms_front", 0.26, 210, 1.0]],
	"wild": [["clouds", 0.03, 0, 0.5], ["swamp", 0.1, 40, 1.0], ["palms_front", 0.24, 220, 1.0]],
	"club": [["club", 0.3, 0, 1.0]]}
const KEYS := [ # time of day, top, bottom, darkness
	[0.0, "0d0730", "5a1f78", 1.0], [0.18, "160b42", "8a2f86", 0.95], [0.25, "5a4fc0", "ff8f9f", 0.4], [0.33, "3f9fe8", "ffd9c4", 0.0],
	[0.6, "4a8fe4", "ffc0a0", 0.0], [0.7, "7a4cc8", "ff7f8f", 0.25], [0.78, "5a1f9f", "ff4f8f", 0.55], [0.87, "220d55", "c8308f", 0.88], [1.0, "0d0730", "5a1f78", 1.0]]

func _ready() -> void:
	layer = -10
	# Tiling also wraps the bottom row onto the top edge, which shows as a thin line across the sky.
	_edge.shader = Shader.new()
	_edge.shader.code = "shader_type canvas_item; void fragment() { COLOR.a *= step(TEXTURE_PIXEL_SIZE.y, UV.y); }"
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec3 top : source_color; uniform vec3 bot : source_color; uniform float sun_y; uniform float dark; uniform float aspect = 1.7; uniform float moon;
float h(vec2 p){ return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
void fragment(){
	vec2 u = UV; vec3 c = mix(top, bot, smoothstep(0.0, 0.85, u.y));
	vec2 g = floor(u * vec2(aspect, 1.0) * 90.0); float s = step(0.985, h(g)); vec2 q = fract(u * vec2(aspect, 1.0) * 90.0) - 0.5;
	c += s * dark * smoothstep(0.22, 0.0, length(q)) * (0.5 + 0.5 * sin(TIME * 2.0 + h(g + 3.0) * 40.0)) * (1.0 - u.y);
	vec2 d = (u - vec2(0.64, sun_y)) * vec2(aspect, 1.0); float r = length(d);
	float low = smoothstep(0.35, 0.62, sun_y); float bands = mix(1.0, step(0.32 + d.y * 1.5, fract(d.y * 26.0)) , low * step(0.0, d.y));
	vec3 sun = mix(vec3(1.0, 0.97, 0.8), mix(vec3(1.0, 0.88, 0.45), vec3(1.0, 0.32, 0.55), clamp(d.y * 3.4 + 0.5, 0.0, 1.0)), low);
	float sz = mix(0.06, 0.17, low);
	c = mix(c, sun, smoothstep(sz, sz - 0.004, r) * bands); c += sun * 0.22 * exp(-r * 5.0) * (1.0 - dark);
	vec2 m = (u - vec2(0.24, moon)) * vec2(aspect, 1.0); c = mix(c, vec3(1.0, 0.96, 0.88), smoothstep(0.045, 0.042, length(m)) * dark); c += vec3(0.5, 0.4, 0.7) * exp(-length(m) * 9.0) * dark * 0.5;
	COLOR = vec4(c, 1.0);
}"""
	_mat.shader = sh
	_sky.material = _mat
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)
	set_zone(zone, false)

func set_zone(z: String, inside: bool) -> void:
	zone = z
	indoor = inside
	for l: Dictionary in _layers: l.node.queue_free()
	_layers.clear()
	var key := "club" if inside else ("keys" if z == "KEYS" else ("wild" if z == "EVERGLADES" else "city"))
	for d: Array in SETS[key]:
		_add(d[0], d[1], d[2], d[3], false)
		if String(d[0]).begins_with("city"): _add(d[0] + "_lit", d[1], d[2], 1.0, true)

func _add(n: String, f: float, y: float, a: float, lit: bool) -> void:
	var t := TextureRect.new()
	t.texture = load("res://assets/bg/%s.png" % n)
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if n != "club": t.material = _edge
	add_child(t)
	_layers.append({"node": t, "f": f, "y": y, "a": a, "lit": lit, "n": n})

func _process(dt: float) -> void:
	var t := fixed if fixed >= 0.0 else Db.tod()
	var k := 0
	while k < KEYS.size() - 2 and t > KEYS[k + 1][0]: k += 1
	var w: float = inverse_lerp(KEYS[k][0], KEYS[k + 1][0], t)
	var top := Color(KEYS[k][1]).lerp(Color(KEYS[k + 1][1]), w)
	var bot := Color(KEYS[k][2]).lerp(Color(KEYS[k + 1][2]), w)
	dark = lerpf(KEYS[k][3], KEYS[k + 1][3], w)
	var gray := clampf(float(env.get("cloud", 0.0)) * 0.35 + (0.3 if float(env.get("rain", 0)) > 0 else 0.0), 0, 0.6)
	top = top.lerp(Color("5f6a86"), gray * (1.0 - dark * 0.7))
	bot = bot.lerp(Color("9aa3b4"), gray * 0.8 * (1.0 - dark * 0.7))
	var vs := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("top", top)
	_mat.set_shader_parameter("bot", bot)
	_mat.set_shader_parameter("dark", dark)
	_mat.set_shader_parameter("aspect", vs.x / vs.y)
	_mat.set_shader_parameter("sun_y", 1.05 - sin(clampf((t - 0.23) / 0.6, -0.1, 1.1) * PI) * 0.95)
	_mat.set_shader_parameter("moon", 0.2)
	_drift += dt * 9.0
	var tint := Color(1, 1, 1).lerp(bot, 0.35).lerp(Color("3a2a66"), dark * 0.62)
	for l: Dictionary in _layers:
		var n: TextureRect = l.node
		var sz: Vector2 = n.texture.get_size()
		var x: float = -fposmod(cam.x * l.f + (_drift if l.n == "clouds" else 0.0), sz.x)
		n.position = Vector2(x, 0.0 if indoor else (vs.y - sz.y + l.y - cam.y * l.f * 0.55 if l.n != "clouds" else 10.0 - cam.y * 0.02))
		n.size = Vector2(vs.x + sz.x * 2.0, sz.y if not indoor else vs.y)
		n.modulate = Color(1, 1, 1, dark) if l.lit else (Color(1, 1, 1, l.a * 0.7).lerp(Color(bot, 0.35), dark) if l.n == "clouds" else tint)
		if indoor: n.modulate = Color.from_hsv(fposmod(Time.get_ticks_msec() * 0.00004, 1.0), 0.35, 0.85) if pulse else Color(0.75, 0.75, 0.9)
