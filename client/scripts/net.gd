extends Node
## Connection to Nakama. Everything the server says arrives through `message`.

signal message(op: int, data: Variant)
signal lost()
signal crew(who: String, t: String)
const MOVE := 1
const PUNCH := 2
const USE := 3
const CHAT := 4
const ACT := 5
const SNAP := 20
const TILES := 21
const JOIN := 22
const LEAVE := 23
const SAY := 24
const SELF := 25
const FX := 26
const DROPS := 27
const UI := 28
const TOAST := 29
const WORLD := 30
const CORRECT := 31
const GO := 32
const LOOK := 33
const ENV := 34

const KEY := "snowbird"
const STORE := "user://session.cfg"
var client: NakamaClient
var session: NakamaSession
var socket: NakamaSocket
var match_id := ""
var me := ""
var uname := ""
var _offset := 0.0
var _busy := false

func _ready() -> void:
	var host := "127.0.0.1"
	var port := 7350
	var scheme := "http"
	if OS.has_feature("web"):
		var loc: Variant = JavaScriptBridge.eval("JSON.stringify([location.hostname,location.port,location.protocol,new URLSearchParams(location.search).get('port')])", true)
		var l: Array = JSON.parse_string(str(loc))
		host = l[0]
		scheme = "https" if l[2] == "https:" else "http"
		port = int(l[1]) if str(l[1]) != "" else (443 if scheme == "https" else 80)
		if (host == "127.0.0.1" or host == "localhost") and l[3] != null: port = int(l[3])
	client = Nakama.create_client(KEY, host, port, scheme, 12, NakamaLogger.LOG_LEVEL.ERROR)
	client.auto_retry = false
	# Browsers unpack compressed replies themselves. Godot would try again and fail when a host adds gzip.
	Nakama.get_client_adapter().child_entered_tree.connect(func(n: Node) -> void: if OS.has_feature("web") and n is HTTPRequest: n.accept_gzip = false)

func now() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + _offset

func sync_clock(server_ms: float) -> void:
	_offset = server_ms - Time.get_unix_time_from_system() * 1000.0

func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(STORE)
	return c

func remember(k: String, v: Variant) -> void:
	var c := _cfg()
	c.set_value("s", k, v)
	c.save(STORE)

func recall(k: String, d: Variant = null) -> Variant:
	return _cfg().get_value("s", k, d)

## The password never leaves the browser. The server stores only this slow hash of name and password,
## which also spares a tiny server the cost of hashing.
static func account_key(n: String, password: String) -> String:
	var h := "snowbird84:%s:%s" % [n.to_lower(), password]
	for k in 20000: h = (h + n.to_lower()).sha256_text()
	return h

## Returns "" on success or a message for the player.
func login(n: String, password: String, create: bool) -> String:
	var s: NakamaSession = await client.authenticate_custom_async(account_key(n, password), n if create else null, create)
	if s.is_exception():
		var e := s.get_exception()
		if e.status_code == 401 or e.status_code == 404: return "No match for that name and password."
		if e.status_code == 409 or e.message.contains("already"): return "That name is taken."
		return "The city is waking up. Try again in a few seconds." if e.status_code < 100 or e.status_code >= 500 else e.message
	_keep(s)
	return ""

func resume() -> bool:
	var t: String = recall("token", "")
	if t == "": return false
	var s: NakamaSession = NakamaSession.new(t, false, recall("refresh", ""))
	if s.is_expired() or s.would_expire_in(3600):
		s = await client.session_refresh_async(s)
		if s.is_exception(): return false
	_keep(s)
	return true

func _keep(s: NakamaSession) -> void:
	session = s
	me = s.user_id
	uname = s.username
	remember("token", s.token)
	remember("refresh", s.refresh_token)

func logout() -> void:
	remember("token", "")
	if socket: socket.close()

func connect_socket() -> bool:
	if socket:
		if socket.closed.is_connected(_closed): socket.closed.disconnect(_closed)
		socket.close()
	var ad: NakamaSocketAdapter = Nakama.create_socket_adapter()
	ad._ws.inbound_buffer_size = 1 << 20 # a whole world arrives in one message
	ad._ws.max_queued_packets = 4096
	socket = NakamaSocket.new(ad, client.host, client.port, "wss" if client.scheme == "https" else "ws", true)
	var r: NakamaAsyncResult = await socket.connect_async(session, true, 12)
	if r.is_exception(): return false
	socket.closed.connect(_closed)
	socket.received_match_state.connect(func(m: NakamaRTAPI.MatchData) -> void:
		if m.match_id == match_id or match_id == "": message.emit(m.op_code, JSON.parse_string(m.data)))
	socket.received_notification.connect(func(n: NakamaAPI.ApiNotification) -> void:
		var c: Variant = JSON.parse_string(n.content)
		if n.code == 10 and c is Dictionary: crew.emit(str(c.get("name", "")), str(c.get("t", ""))))
	return true

func _closed(_e: Variant = null) -> void:
	lost.emit()

## Joins the match for the world stored on the server. Used for login, travel and reconnects.
func enter_world() -> bool:
	if _busy: return false
	_busy = true
	for k in 6:
		var r: NakamaAPI.ApiRpc = await socket.rpc_async("enter_world", "")
		if not r.is_exception():
			match_id = JSON.parse_string(r.payload).match
			var j: NakamaRTAPI.Match = await socket.join_match_async(match_id)
			if not j.is_exception():
				_busy = false
				return true
		if not socket.is_connected_to_host(): break
		await get_tree().create_timer(0.6 + k * 0.4).timeout
	_busy = false
	return false

func city() -> Dictionary:
	var r: NakamaAPI.ApiRpc = await socket.rpc_async("city", "")
	return {} if r.is_exception() else JSON.parse_string(r.payload)

func send(op: int, d: Dictionary) -> void:
	if socket and socket.is_connected_to_host() and match_id != "": socket.send_match_state_async(match_id, op, JSON.stringify(d))

func act(k: String, d: Dictionary = {}) -> void:
	d.k = k
	send(ACT, d)
