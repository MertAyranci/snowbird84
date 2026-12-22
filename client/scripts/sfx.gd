extends Node
## Music and sound effects with saved volumes.

var music_vol := 0.5
var sound_vol := 0.8
var _music := AudioStreamPlayer.new()
var _amb := AudioStreamPlayer.new()
var _pool: Array[AudioStreamPlayer] = []
var _cache := {}
var _track := ""

func _ready() -> void:
	add_child(_music)
	add_child(_amb)
	for k in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	music_vol = Net.recall("music", 0.5)
	sound_vol = Net.recall("sound", 0.8)
	_apply()

func _stream(n: String, loop := false) -> AudioStream:
	if not _cache.has(n):
		var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % n)
		s.loop = loop
		_cache[n] = s
	return _cache[n]

func _apply() -> void:
	_music.volume_db = linear_to_db(maxf(music_vol * 0.7, 0.0001))
	_amb.volume_db = linear_to_db(maxf(sound_vol * 0.4, 0.0001))

func set_volumes(m: float, s: float) -> void:
	music_vol = m
	sound_vol = s
	Net.remember("music", m)
	Net.remember("sound", s)
	_apply()

func music(n: String) -> void:
	if n == _track: return
	_track = n
	_music.stream = _stream(n, true)
	_music.play()

func ambience(n: String) -> void:
	if n == "":
		_amb.stop()
		return
	var s := _stream(n, true)
	if _amb.stream == s and _amb.playing: return
	_amb.stream = s
	_amb.play()

func play(n: String, gain := 1.0) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = _stream(n)
			p.pitch_scale = randf_range(0.95, 1.06)
			p.volume_db = linear_to_db(maxf(sound_vol * gain, 0.0001))
			p.play()
			return
