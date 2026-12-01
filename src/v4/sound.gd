extends Node
## Tidewater's sounds: the sea and gulls always, a soft workshop hum that grows
## with how many machines are working near you, and short effects for chopping,
## building, belts, taking things, shipping and unlocks. Two volumes in Settings
## (Effects and Ambience), on their own audio buses. The sounds are made by
## tools/make_sounds.py, so there's no recorded audio to licence.

const NAMES := ["sea", "gull", "chop", "rock", "rustle", "click", "place", "belt", "remove", "horn", "unlock", "machines", "take"]
const LOOPS := ["sea", "machines"]
const VOICES := 8            # effects that can play at once
const MIN_GAP := {"click": 0.05, "chop": 0.06, "take": 0.05}   # seconds between repeats

var game
var streams := {}
var played := {}             # name -> how many times (tests)
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var sea: AudioStreamPlayer
var hum: AudioStreamPlayer
var _gull_t := 8.0
var sfx_vol := 0.8           # 0..1, saved in settings
var amb_vol := 0.6
var _bus_sfx := -1
var _bus_amb := -1


func setup(g) -> void:
	game = g
	_bus_sfx = _bus("Effects")
	_bus_amb = _bus("Ambience")
	for n in NAMES:
		var path := "res://assets/sound/%s.wav" % n
		if ResourceLoader.exists(path):
			var st: AudioStreamWAV = load(path)
			if n in LOOPS:
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_begin = 0
				st.loop_end = int(st.get_length() * st.mix_rate)
			streams[n] = st
	for i in range(VOICES):
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_voices.append(p)
	sea = _loop("sea", -9.0)
	hum = _loop("machines", -80.0)
	apply_volumes()


func _bus(name: String) -> int:
	var i := AudioServer.get_bus_index(name)
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Master")
	return i


func _loop(name: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Ambience"
	p.volume_db = db
	if streams.has(name):
		p.stream = streams[name]
		add_child(p)
		p.play()
	else:
		add_child(p)
	return p


## Volumes from the Settings sliders (0 = off).
func apply_volumes() -> void:
	for pair in [[_bus_sfx, sfx_vol], [_bus_amb, amb_vol]]:
		var v: float = pair[1]
		AudioServer.set_bus_mute(pair[0], v <= 0.001)
		AudioServer.set_bus_volume_db(pair[0], linear_to_db(maxf(v, 0.001)))


## Play a short effect (a little random pitch so repeats don't sound stamped).
func play(name: String, db: float = 0.0, pitch_spread: float = 0.08) -> void:
	played[name] = int(played.get(name, 0)) + 1
	if not streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < float(MIN_GAP.get(name, 0.0)):
		return
	_last[name] = now
	var p := _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = streams[name]
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	p.play()


func _process(dt: float) -> void:
	if game == null or not game.loaded:
		return
	# gulls now and then, a little louder near the shore at low zoom
	_gull_t -= dt
	if _gull_t <= 0.0:
		_gull_t = randf_range(14.0, 34.0)
		play("gull", -12.0 + randf_range(-3.0, 2.0), 0.12)
	# the workshop hum follows how many machines are working on screen
	var n := 0
	for e in game.placed:
		if e.has("m") and e["m"]["working"]:
			var p3 := Vector3(e["pos"].x, e["y"], e["pos"].y)
			if not game.cam.is_position_behind(p3):
				var sp: Vector2 = game.cam.unproject_position(p3)
				var vs: Vector2 = game.get_viewport().get_visible_rect().size
				if sp.x > 0 and sp.y > 0 and sp.x < vs.x and sp.y < vs.y:
					n += 1
	var want := -80.0 if n == 0 else lerpf(-20.0, -9.0, clampf(n / 6.0, 0.0, 1.0)) - clampf((game.cur_dist - 16.0) * 0.25, 0.0, 12.0)
	hum.volume_db = lerpf(hum.volume_db, want, clampf(dt * 2.0, 0.0, 1.0))
