extends Node
## Title screen, sign-in and reconnecting.

var game: Game
var _ui := CanvasLayer.new()
var _root := Control.new()
var _back := Backdrop.new()
var _msg := UiKit.label("", 16, Color("ffd9dd"), UiKit.font_b, true)
var _form: Control
var _name := UiKit.edit("Street name", 300, 16)
var _pass := UiKit.edit("Password, 8 letters or more", 300, 64)
var _btns: Array[Button] = []
var _retry := 0
var _tape := Vhs.new()

func _ready() -> void:
	_back.fixed = 0.79
	add_child(_back)
	_ui.layer = 20
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_root)
	add_child(_ui)
	_tape.layer = 15 # above the sky, below the form; the game brings its own
	add_child(_tape)
	_title()
	Net.lost.connect(_lost)
	if await Net.resume(): _play()
	else: _form.visible = true

func _process(dt: float) -> void:
	if _back.visible: _back.cam.x += dt * 40

func _title() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 4)
	var a := UiKit.label("SNOWBIRD '84", 92, Color("ff8fc4"), UiKit.neon)
	a.add_theme_color_override("font_shadow_color", Color("ff2f8f", 0.55))
	a.add_theme_constant_override("shadow_outline_size", 16)
	var b := UiKit.label("The cocaine war is open for business", 40, Color("8ff4ff"), UiKit.script_font)
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_color_override("font_outline_color", Color("2a1758"))
	for l: Label in [a, b]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var sp := Control.new()
	sp.custom_minimum_size.y = 26
	v.add_child(sp)
	_pass.secret = true
	_name.text = Net.recall("name", "")
	var go := func(new: bool) -> void: _sign_in(new)
	_btns = [UiKit.button("Play", go.bind(false)), UiKit.button("I'm new here", go.bind(true), true)]
	for k in _btns: k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(_t: String) -> void: _pass.grab_focus())
	_pass.text_submitted.connect(func(_t: String) -> void: _sign_in(false))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.07, 0.2, 0.82), 12, 2, Color("ff8fc4"), 18))
	_msg.custom_minimum_size = Vector2(300, 44)
	p.add_child(UiKit.col([_name, _pass, UiKit.row(_btns), _msg], 10))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.visible = false
	_form = p
	v.add_child(p)
	_msg.text = "New in town? Choose a name and a password, then press I'm new here."
	_msg.add_theme_color_override("font_color", Color("cfe9ef"))
	_root.add_child(v)

func _sign_in(create: bool) -> void:
	var n := _name.text.strip_edges()
	var re := RegEx.create_from_string("^[A-Za-z0-9_]{3,16}$")
	if re.search(n) == null: _msg.text = "Names use 3 to 16 letters, numbers or _."; return
	if _pass.text.length() < 8: _msg.text = "The password needs at least 8 characters."; return
	for b in _btns: b.disabled = true
	_msg.text = "Driving in..."
	var e := await Net.login(n, _pass.text, create)
	for b in _btns: b.disabled = false
	if e != "": _msg.text = e; return
	Net.remember("name", n)
	_pass.clear()
	_pass.release_focus()
	_name.release_focus()
	_play()

func _play() -> void:
	_msg.text = "Driving in..."
	if not await Net.connect_socket(): _lost(); return
	if game == null:
		game = Game.new()
		add_child(game)
	_root.visible = false
	_back.visible = false
	_tape.off = true
	if not await Net.enter_world(): _lost()
	else: _retry = 0

func _lost() -> void:
	if Net.session == null or Net.recall("token", "") == "": return
	_retry += 1
	if game: game.hud.travelling("Miami"); game.ready_ = false; game.hud._cover_l.text = "Lost the signal. Reconnecting..."
	else: _msg.text = "The city is waking up. This can take a minute."
	await get_tree().create_timer(minf(1.5 * _retry, 10)).timeout
	if Net.session.would_expire_in(3600): await Net.resume()
	_play()
