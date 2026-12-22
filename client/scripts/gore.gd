class_name Gore
extends Node2D
## Blood and bodies. Nothing here matters to the server, and the player can turn it off.

static var on := true
const MAX_STAINS := 130
const MAX_BODIES := 26
var world: WorldView
var _stains: Array[Sprite2D] = []
var _bodies: Array[Node2D] = []

func _ready() -> void:
	on = Net.recall("gore", true)

func clear() -> void:
	for n: Node in _stains + _bodies: n.queue_free()
	_stains.clear()
	_bodies.clear()

func _floor(p: Vector2) -> float:
	var y := floori(p.y / 32)
	for k in 12:
		if Db.kind(world.tile(floori(p.x / 32), y + 1)) in ["block", "platform"]: break
		y += 1
	return (y + 1) * 32.0

func _stain(tex: String, p: Vector2, sc: Vector2, rot := 0.0) -> Sprite2D:
	var s: Sprite2D = _stains.pop_front() if _stains.size() >= MAX_STAINS else Sprite2D.new()
	if s.get_parent() == null: add_child(s)
	s.texture = Db.part(tex)
	s.position = p
	s.rotation = rot
	s.scale = sc
	s.modulate = Color(1, 1, 1, 0.9)
	_stains.append(s)
	return s

## A spray in the direction of the blow. It sticks to whatever wall is behind the victim.
func splash(p: Vector2, dir: float, power := 1.0) -> void:
	if not on: return
	var c := CPUParticles2D.new()
	c.position = p
	c.one_shot = true
	c.explosiveness = 1.0
	c.amount = int(10 + 14 * power)
	c.lifetime = 0.55
	c.direction = Vector2(cos(dir), sin(dir) - 0.35)
	c.spread = 38
	c.initial_velocity_min = 60
	c.initial_velocity_max = 260 * power
	c.gravity = Vector2(0, 720)
	c.scale_amount_min = 1.5
	c.scale_amount_max = 4.0
	c.color = Color("c81432")
	c.z_index = 8
	add_child(c)
	c.emitting = true
	get_tree().create_timer(0.8).timeout.connect(c.queue_free)
	for k in int(ceilf(power)):
		var q := p + Vector2(cos(dir), sin(dir)) * randf_range(8, 26) + Vector2(0, randf_range(-8, 8))
		var x := floori(q.x / 32)
		var y := floori(q.y / 32)
		if x < 0 or y < 0 or x >= world.w or y >= world.h: continue
		if world.bg[y * world.w + x]: _stain("blood%d" % (randi() % 4), q, Vector2(0.6, 0.6) * randf_range(0.7, 1.2) * minf(1.3, 0.7 + power * 0.3), dir + randf_range(-0.25, 0.25))
	_stain("pool", Vector2(p.x + cos(dir) * randf_range(4, 30), _floor(p) + 1), Vector2(randf_range(0.15, 0.35), 0.5))

func body(n: Node2D, p: Vector2, f: int) -> void:
	if not on: n.queue_free(); return
	if n.get_parent(): n.get_parent().remove_child(n)
	add_child(n)
	var y := _floor(p)
	if n is Avatar: (n as Avatar).fall(f); n.position = p; y -= 20
	else: n.position = p; n.rotation = PI; y -= 10
	var tw := create_tween()
	tw.tween_property(n, "position", Vector2(p.x + f * -18, y), 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_bodies.append(n)
	if _bodies.size() > MAX_BODIES: _bodies.pop_front().queue_free()
	var s := _stain("pool", Vector2(p.x + f * -18, _floor(p) + 1), Vector2(0.05, 0.5))
	create_tween().tween_property(s, "scale", Vector2(randf_range(0.6, 0.95), 0.6), 3.0).set_delay(0.2)
	get_tree().create_timer(75.0).timeout.connect(func() -> void:
		if is_instance_valid(n): _bodies.erase(n); n.queue_free())
