class_name WorldView
extends Node2D
## Draws a tile world and answers questions about it. Tiles use Godot's TileMapLayer.

const T := 32
var w := 0
var h := 0
var fg := PackedInt32Array()
var bg := PackedInt32Array()
var meta := {}
var info := {}
var _bg := TileMapLayer.new()
var _fg := TileMapLayer.new()
var _edge := TileMapLayer.new()
var _objs := Node2D.new()
var _glow := Node2D.new()
var _nodes := {}
var _cracks := {}
var _clock := 0.0
static var _set: TileSet
static var _edges: TileSet

func _ready() -> void:
	if _set == null:
		_set = TileSet.new()
		_set.tile_size = Vector2i(64, 64)
		var src := TileSetAtlasSource.new()
		src.texture = Db.tex_items
		src.texture_region_size = Vector2i(64, 64)
		for id: int in Db.items:
			if id < Db.SEED and not Db.rects.objects.has(str(id)) and Db.kind(id) != "crop": src.create_tile(Vector2i(id % 16, id / 16))
		_set.add_source(src, 0)
		_edges = TileSet.new()
		_edges.tile_size = Vector2i(64, 64)
		var e := TileSetAtlasSource.new()
		e.texture = preload("res://assets/sprites/edges.png")
		e.texture_region_size = Vector2i(64, 64)
		for k in 16: e.create_tile(Vector2i(k, 0))
		_edges.add_source(e, 0)
	_bg.tile_set = _set
	_fg.tile_set = _set
	_edge.tile_set = _edges
	_bg.modulate = Color(0.8, 0.78, 0.88)
	for l: Node2D in [_bg, _objs, _fg, _edge, _glow]:
		if l is TileMapLayer: l.scale = Vector2(0.5, 0.5)
		add_child(l)
	_glow.z_index = 20
	_glow.material = CanvasItemMaterial.new()
	(_glow.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

func _unrle(s: String) -> PackedInt32Array:
	var o := PackedInt32Array()
	for t in s.split(","):
		var p := t.split("*")
		var v := int(p[0])
		if p.size() == 1: o.append(v)
		else:
			var n := o.size()
			o.resize(n + int(p[1]))
			for k in range(n, o.size()): o[k] = v
	return o

func load_world(d: Dictionary) -> void:
	info = d
	w = int(d.w)
	h = int(d.h)
	fg = _unrle(d.fg)
	bg = _unrle(d.bg)
	meta = {}
	for k: String in d.meta: if d.meta[k] is Dictionary: meta[int(k)] = d.meta[k]
	_bg.clear(); _fg.clear(); _edge.clear()
	for k: int in _nodes: _free(k)
	_nodes.clear()
	for k: Node in _cracks.values(): k.queue_free()
	_cracks.clear()
	for i in w * h: _cell(i)
	for i in w * h: _edge_cell(i)

func apply(list: Array) -> void:
	for r: Array in list:
		var i := int(r[0])
		fg[i] = int(r[1])
		bg[i] = int(r[2])
		if r[3] is Dictionary: meta[i] = r[3]
		else: meta.erase(i)
		if _cracks.has(i): _cracks[i].queue_free(); _cracks.erase(i)
		_cell(i)
		for n: int in [i, i - 1, i + 1, i - w, i + w]: if n >= 0 and n < w * h: _edge_cell(n)

func _cell(i: int) -> void:
	var c := Vector2i(i % w, i / w)
	var f := fg[i]
	var b := bg[i]
	if b: _bg.set_cell(c, 0, Vector2i(b % 16, b / 16))
	else: _bg.erase_cell(c)
	if _nodes.has(i): _free(i); _nodes.erase(i)
	var ob: Variant = Db.object(f) if f else null
	if f == 0 or ob != null or f == 141 or f == 142: _fg.erase_cell(c)
	else: _fg.set_cell(c, 0, Vector2i(f % 16, f / 16))
	var made: Array[Node] = []
	if ob != null:
		var s := Sprite2D.new()
		s.texture = ob
		s.centered = false
		s.scale = Vector2(0.5, 0.5)
		var sz: Vector2 = ob.get_size() * 0.5
		s.position = Vector2(c.x * T + 16 - sz.x / 2, c.y * T if f == 78 else (c.y + 1) * T - sz.y)
		if f == 133 or f == 132: s.z_index = -1
		_objs.add_child(s)
		made.append(s)
	elif f == 141 or f == 142:
		var s := Sprite2D.new()
		var a := AtlasTexture.new()
		a.atlas = Db.tex_crops
		s.texture = a
		s.scale = Vector2(0.5, 0.5)
		s.offset = Vector2(0, -32)
		s.position = Vector2(c.x * T + 16, (c.y + 1) * T)
		_objs.add_child(s)
		s.set_meta("crop", i)
		made.append(s)
		_crop(s, i)
	var li: String = Db.item(f).get("light", "") if f else ""
	if li == "" and b and not f: li = Db.item(b).get("light", "")
	if li != "":
		var g := Sprite2D.new()
		g.texture = Db.tex_glow
		g.use_parent_material = true
		var k := 2.6 if f == 87 or f == 78 else (0.9 if Db.kind(b) == "bg" and not f else 1.5)
		g.scale = Vector2(k, k)
		g.position = Vector2(c.x * T + 16, c.y * T + (-64 if f == 87 else 16))
		g.modulate = Color(li, 0.42)
		_glow.add_child(g)
		made.append(g)
	if made: _nodes[i] = made

func _free(i: int) -> void:
	for n: Node in _nodes[i]: n.queue_free()

func _crop(s: Sprite2D, i: int) -> bool:
	var m: Dictionary = meta.get(i, {})
	var crop := m.has("c") and m.c != null
	var src := Db.item(int(m.c) if crop else int(m.get("s", 0)) + Db.SEED)
	var p := clampf((Net.now() - float(m.get("at", 0))) / 1000.0 / float(src.get("grow", 60)), 0, 1)
	var st := 3 if p >= 1.0 else int(p * 3.0)
	(s.texture as AtlasTexture).region = Rect2((st * 64), (5 if int(m.c) == 154 else int(m.c) - 150) * 64, 64, 64) if crop else Rect2(st * 64, 256, 64, 64)
	if not crop and s.get_child_count() == 0:
		var ic := Sprite2D.new()
		ic.texture = Db.icon(int(m.get("s", 2)))
		ic.scale = Vector2(0.36, 0.36)
		ic.position = Vector2(0, -44)
		s.add_child(ic)
	if s.get_child_count(): s.get_child(0).visible = p >= 1.0
	return p >= 1.0

func _edge_cell(i: int) -> void:
	var c := Vector2i(i % w, i / w)
	if not _solid_id(fg[i]): _edge.erase_cell(c); return
	var m := 0
	if not _solid_id(tile(c.x, c.y - 1)): m |= 1
	if not _solid_id(tile(c.x + 1, c.y)): m |= 2
	if not _solid_id(tile(c.x, c.y + 1)): m |= 4
	if not _solid_id(tile(c.x - 1, c.y)): m |= 8
	if m: _edge.set_cell(c, 0, Vector2i(m, 0))
	else: _edge.erase_cell(c)

func crack(x: int, y: int, p: float) -> void:
	var i := y * w + x
	if not _cracks.has(i):
		var s := Sprite2D.new()
		var a := AtlasTexture.new()
		a.atlas = preload("res://assets/sprites/cracks.png")
		s.texture = a
		s.scale = Vector2(0.5, 0.5)
		s.position = Vector2(x * T + 16, y * T + 16)
		s.z_index = 2
		add_child(s)
		_cracks[i] = s
	_cracks[i].set_meta("t", Time.get_ticks_msec())
	(_cracks[i].texture as AtlasTexture).region = Rect2(clampi(int(p * 4), 0, 3) * 64, 0, 64, 64)

func _process(dt: float) -> void:
	_clock += dt
	if _clock < 0.5: return
	_clock = 0
	for i: int in _nodes:
		var n: Node = _nodes[i][0]
		if n.has_meta("crop"):
			var ripe := _crop(n, i)
			n.rotation = sin(Time.get_ticks_msec() * 0.004 + i) * (0.05 if ripe else 0.0)
	for i: int in _cracks.keys():
		if Time.get_ticks_msec() - int(_cracks[i].get_meta("t")) > 5000: _cracks[i].queue_free(); _cracks.erase(i)

func night(d: float) -> void:
	_glow.modulate = Color(1, 1, 1, 0.25 + d * 0.75)

func tile(x: int, y: int) -> int:
	if x < 0 or x >= w or y >= h: return 1
	return 0 if y < 0 else fg[y * w + x]

func _solid_id(id: int) -> bool:
	return Db.item(id).get("kind", "") == "block"

func builder() -> bool:
	return not info.zone and (info.owner == "" or info.ownerId == Net.me or (info.access as Array).has(Net.uname.to_lower()))

func solid(x: int, y: int) -> bool:
	var id := tile(x, y)
	if id == 101:
		var m: Dictionary = meta.get(y * w + x, {})
		return not (m.get("pub") == true or builder() or (m.get("names") is Array and (m.names as Array).has(Net.uname.to_lower())))
	return _solid_id(id)

func hits(p: Vector2, sz: Vector2) -> bool:
	for j in range(floori((p.y - sz.y / 2) / T), floori((p.y + sz.y / 2) / T) + 1):
		for i in range(floori((p.x - sz.x / 2) / T), floori((p.x + sz.x / 2) / T) + 1):
			if solid(i, j): return true
	return false

## The interactive object under a world point, as a tile, or (-1,-1).
func object_at(p: Vector2) -> Vector2i:
	var c := Vector2i(floori(p.x / T), floori(p.y / T))
	for dy in range(0, 4):
		for dx: int in [0, -1, 1]:
			var x := c.x + dx
			var y := c.y + dy
			if x < 0 or x >= w or y < 0 or y >= h: continue
			var id := fg[y * w + x]
			if id == 0: continue
			var it := Db.item(id)
			if not (it.has("use") or it.has("chill") or it.kind == "door"): continue
			var ob: Variant = Db.object(id)
			var sz: Vector2 = ob.get_size() * 0.5 if ob != null else Vector2(T, T)
			if Rect2(x * T + 16 - sz.x / 2, (y + 1) * T - sz.y, sz.x, sz.y).has_point(p): return Vector2i(x, y)
	return Vector2i(-1, -1)
