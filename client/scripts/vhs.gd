class_name Vhs
extends CanvasLayer
## The picture runs through a worn tape: colour bleed, scan lines, dark corners. `jolt` tears it for a moment.

static var on := true
var off := false
var jolt := 0.0
var _r := ColorRect.new()
var _m := ShaderMaterial.new()

func _ready() -> void:
	on = Net.recall("vhs", true)
	var s := Shader.new()
	s.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear; uniform float jolt; uniform float lines = 360.0;
float h(vec2 p){ return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
void fragment(){
	vec2 u = SCREEN_UV; float t = floor(TIME * 12.0);
	float tear = step(0.985 - jolt * 0.25, h(vec2(floor(u.y * 42.0), t))) * (0.0015 + jolt * 0.02); u.x += tear * (h(vec2(t, u.y)) - 0.3);
	vec2 d = u - 0.5; float a = 0.0009 + 0.0022 * dot(d, d) + jolt * 0.006;
	vec3 c = vec3(texture(scr, u + vec2(a, 0.0)).r, texture(scr, u).g, texture(scr, u - vec2(a, 0.0)).b);
	c *= 0.955 + 0.045 * sin(u.y * lines * 6.2831); c += (h(u * 700.0 + t) - 0.5) * 0.035;
	c *= 1.0 - dot(d, d) * 0.75; c = mix(c, c * vec3(1.35, 0.6, 0.7), jolt * 0.6); COLOR = vec4(c * 1.05, 1.0);
}"""
	_m.shader = s
	_r.material = _m
	_r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_r)

func _process(dt: float) -> void:
	_r.visible = on and not off
	jolt = move_toward(jolt, 0.0, dt * 1.8)
	_m.set_shader_parameter("jolt", jolt)
