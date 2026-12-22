extends Node
## Shared content (items, prices, zones), textures and small helpers.

const SEED := 1000
var items := {}
var eco := {}
var rects := {}
var tex_items: Texture2D = preload("res://assets/sprites/items.png")
var tex_objects: Texture2D = preload("res://assets/sprites/objects.png")
var tex_parts: Texture2D = preload("res://assets/sprites/parts.png")
var tex_crops: Texture2D = preload("res://assets/sprites/crops.png")
var tex_glow: Texture2D = preload("res://assets/sprites/glow.png")
var _icons := {}
const HAIR := [Color("2a1c24"), Color("5c3420"), Color("a8683f"), Color("e8c25a"), Color("d8542e"), Color("f4ead6"), Color("ff6fae"), Color("4fc8d8")]
const SKIN := [Color("ffdfc4"), Color("f0be96"), Color("d79a6c"), Color("a86f48"), Color("74482f")]

func _init() -> void:
	for it: Dictionary in _json("res://content/items.json"):
		var id := int(it.id)
		it.id = id
		items[id] = it
		if it.has("grow") and it.kind != "cropseed":
			items[id + SEED] = {"id": id + SEED, "key": "seed", "name": it.name + " Seed", "kind": "seed", "price": ceili(float(it.get("price", 2)) / 2.0), "grow": it.grow}
	eco = _json("res://content/economy.json")
	rects = _json("res://assets/sprites/rects.json")

func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func item(id: int) -> Dictionary:
	return items.get(id, {})

func kind(id: int) -> String:
	return item(id).get("kind", "")

func nm(id: int) -> String:
	return item(id).get("name", "?")

## Atlas icon for any item. Seeds use a packet drawn by the slot control.
func icon(id: int) -> AtlasTexture:
	if id > SEED: id -= SEED
	if not _icons.has(id):
		var a := AtlasTexture.new()
		a.atlas = tex_items
		a.region = Rect2(id % 16 * 64, id / 16 * 64, 64, 64)
		_icons[id] = a
	return _icons[id]

func part(n: String) -> AtlasTexture:
	return _rect("parts", tex_parts, n)

func object(id: int) -> AtlasTexture:
	return _rect("objects", tex_objects, str(id))

func _rect(group: String, tex: Texture2D, n: String) -> AtlasTexture:
	var k := group + n
	if not _icons.has(k):
		if not rects[group].has(n): return null
		var r: Array = rects[group][n]
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(r[0], r[1], r[2], r[3])
		_icons[k] = a
	return _icons[k]

func money(n: float) -> String:
	var s := str(int(abs(n)))
	var o := ""
	while s.length() > 3:
		o = "," + s.right(3) + o
		s = s.left(-3)
	return ("-$" if n < 0 else "$") + s + o

## Game calendar: the server clock drives a 48 minute day and a date in the eighties.
func tod() -> float:
	return fposmod(Net.now(), float(eco.dayMs)) / float(eco.dayMs)

func date_of(day: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(441763200 + posmod(day - int(eco.dayZero), 2192) * 86400)
	return "%s %d, %d" % [["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.month - 1], d.day, d.year]

func clock() -> String:
	var m := int(tod() * 1440.0)
	var h := m / 60
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, m % 60 / 10 * 10, "AM" if h < 12 else "PM"]
