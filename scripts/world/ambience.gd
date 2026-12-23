extends Node
## All ambient sound. Layers follow the Weather state. Outdoor sounds go through
## an "Outside" bus that muffles them (heard through the booth's glass);
## indoor sounds are positional so they pan as the player looks around.

var world  ## the World node (untyped: we read its builder fields)

var _loops := {}            # name -> player
var _tick_timer := 0.0
var _tick_alt := false
var _creak_timer := 20.0
var _thunders: Array[AudioStream] = []
var _muffle: AudioEffectHighShelfFilter  ## the glass and the walls, over everything outside
var _hour := -1
var _far_timer := 40.0

## Sounds with more than one recording (name_1, name_2...): never the same one twice running.
const VARIANTS := {"car_door": 3, "step_floor": 4, "step_wet": 4, "puddle_step": 3, "night_dog": 2}
static var _last := {}
## No filter goes above this: half of the 8 kHz the poorest sound device runs at, less a bit.
const MAX_FILTER_HZ := 3500.0


func _ready() -> void:
	setup_buses()
	_muffle = AudioServer.get_bus_effect(AudioServer.get_bus_index("Outside"), 0)
	_thunders = [_stream("thunder_1"), _stream("thunder_2"), _stream("thunder_3")]

	# Outdoor beds (non-positional, through the glass).
	_loop2d("rain_light", "Outside")
	_loop2d("rain_heavy", "Outside")
	_loop2d("wind", "Outside")
	_loop2d("traffic_distant", "Outside", -16.0)
	# Rain drumming on the booth roof.
	_loop2d("rain_roof", "Interior")

	# Positional loops.
	_loop3d("rain_window", Vector3(0.3, 1.6, -1.15), "Interior", 2.0)
	_loop3d("rain_gutter", Vector3(2.0, 1.2, -1.6), "Outside", 2.0)
	_loop3d("fluorescent_hum", Vector3(0, 2.4, 0.15), "Interior", 1.5)
	_loop3d("crt_hum", Vector3(0.72, 1.0, -0.62), "Interior", 0.8)
	var lamp = world.lot.lamp
	_loop3d("lamp_buzz", lamp.global_position + lamp.head_position, "Outside", 6.0)

	Weather.lightning_struck.connect(_on_lightning)
	world.booth.light_flickered.connect(_on_light_flicker)
	world.lot.lamp.sputtered.connect(func(): _one_shot_3d("light_flicker", lamp.global_position + lamp.head_position, -14.0, 0.6, "Outside", 8.0))


## Creates the mixer buses. Static so the world can call it before anything
## that plays sound (e.g. the radio) is built.
static func setup_buses() -> void:
	if AudioServer.get_bus_index("Outside") != -1:
		return
	for bus_name in ["Outside", "Interior", "UI"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	var out := AudioServer.get_bus_index("Outside")
	# Turns the top down, rather than cutting it off at a frequency that moves. (It used to be a
	# low-pass opening up to 20 kHz outdoors. A filter set above half the sound device's rate runs
	# away: a full-volume shriek, then every sound dead until the game is restarted. A Bluetooth
	# headset drops to 32, 16 or even 8 kHz while its microphone is on, so in a voice call that was
	# one step outside. MAX_FILTER_HZ is safe on all of them, also when the device changes mid-game.)
	var muffle := AudioEffectHighShelfFilter.new()
	muffle.cutoff_hz = MAX_FILTER_HZ
	muffle.resonance = 0.5
	muffle.gain = db_to_linear(-12.0)
	AudioServer.add_bus_effect(out, muffle)
	# The same goes for the filter each 3D sound has for its distance (5 kHz if nobody sets it).
	(Engine.get_main_loop() as SceneTree).node_added.connect(_safe_filter)
	# Ear safety: the whole game sits a little lower, and a limiter on the master
	# output means no combination of sounds can ever clip or spike past -1.5 dBFS.
	Settings.set_fade(0.0)  # silent until fade_in() after loading (Settings owns the Master volume)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.5
	limiter.release = 0.15
	AudioServer.add_bus_effect(0, limiter)
	# Down the phone: a voice with the top and the bottom cut off it, a bit crunchy.
	AudioServer.add_bus()
	var phone := AudioServer.bus_count - 1
	AudioServer.set_bus_name(phone, "Phone")
	AudioServer.set_bus_send(phone, "UI")
	var crunch := AudioEffectDistortion.new()
	crunch.mode = AudioEffectDistortion.MODE_ATAN
	crunch.drive = 0.12
	crunch.post_gain = -3.0
	AudioServer.add_bus_effect(phone, crunch)
	var bottom := AudioEffectHighPassFilter.new()
	bottom.cutoff_hz = 420.0
	AudioServer.add_bus_effect(phone, bottom)
	var top := AudioEffectLowPassFilter.new()
	top.cutoff_hz = 3000.0
	top.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(phone, top)
	var inside := AudioServer.get_bus_index("Interior")
	var verb := AudioEffectReverb.new()
	verb.room_size = 0.12
	verb.damping = 0.7
	verb.wet = 0.06
	verb.dry = 1.0
	AudioServer.add_bus_effect(inside, verb)


static func _safe_filter(n: Node) -> void:
	if n is AudioStreamPlayer3D:
		n.attenuation_filter_cutoff_hz = minf(n.attenuation_filter_cutoff_hz, MAX_FILTER_HZ)


## Bring the sound up from silence (called when the loading screen goes away).
func fade_in(seconds: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float): Settings.set_fade(v), 0.0, 1.0, seconds)


func _stream(n: String) -> AudioStream:
	if VARIANTS.has(n):
		var count: int = VARIANTS[n]
		var i: int = (int(_last.get(n, randi() % count)) + randi_range(1, count - 1)) % count
		_last[n] = i
		n = "%s_%d" % [n, i + 1]
	return load("res://assets/audio/%s.ogg" % n)


func _loop2d(n: String, bus: String, db := -80.0) -> AudioStreamPlayer:
	var s := _stream(n) as AudioStreamOggVorbis
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.name = n
	p.stream = s
	p.bus = bus
	p.volume_db = db
	add_child(p)
	p.play(randf() * s.get_length())
	_loops[n] = p
	return p


func _loop3d(n: String, pos: Vector3, bus: String, unit := 1.0) -> AudioStreamPlayer3D:
	var s := _stream(n) as AudioStreamOggVorbis
	s.loop = true
	var p := AudioStreamPlayer3D.new()
	p.name = n
	p.stream = s
	p.bus = bus
	p.unit_size = unit
	p.max_db = 0.0  # never louder than its set volume, however close the camera is
	p.max_distance = 60.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.position = pos
	world.add_child(p)
	p.play(randf() * s.get_length())
	_loops[n] = p
	return p


func _one_shot_3d(n: String, pos: Vector3, db := 0.0, pitch := 1.0, bus := "Interior", unit := 1.5) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(n)
	p.bus = bus
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = unit
	p.max_db = 0.0
	p.position = pos
	world.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## A positional one-shot for the story (car doors, knocks, buttons...).
func play_at(n: String, pos: Vector3, db := 0.0, bus := "Interior", unit := 1.5) -> void:
	_one_shot_3d(n, pos, db, randf_range(0.96, 1.04), bus, unit)


func play_ui(n: String, db := -6.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _stream(n)
	p.bus = "UI"
	p.volume_db = db
	p.pitch_scale = randf_range(0.95, 1.05)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _vol(n: String, linear: float, base_db: float, channel := "ambience") -> void:
	var p = _loops[n]
	p.volume_db = base_db + linear_to_db(maxf(linear, 0.0001)) + Settings.mix_db(channel)


## 1 while the player is out in the car park (night three on): the outside is loud and clear, the
## booth's roof and window rain fade away.
var outdoors := 0.0
var _out := 0.0


func _process(delta: float) -> void:
	_out = move_toward(_out, outdoors, delta * 1.5)
	var r := Weather.rain
	var ws := Weather.gusty_wind()
	var heavy := smoothstep(0.45, 0.95, r)
	# The side window: open, the outside is louder and much less muffled.
	var win: float = maxf(world.booth.side_open, _out)
	var out_db := win * 4.0 + _out * 3.0
	_vol("rain_light", smoothstep(0.02, 0.25, r) * (1.0 - heavy * 0.5), -4.0 + out_db, "weather")
	_vol("rain_heavy", heavy, -3.0 + out_db, "weather")
	_vol("rain_roof", clampf(r * 1.3, 0.0, 1.0) * (1.0 - _out * 0.85), -7.0, "weather")
	_vol("rain_window", clampf(r * 1.2, 0.0, 1.0) * (1.0 - _out), -6.0, "weather")
	_vol("rain_gutter", Weather.wetness * clampf(0.25 + r, 0.0, 1.0), -8.0 + out_db, "weather")
	_vol("wind", clampf(0.2 + ws * 0.9, 0.0, 1.3), -8.0 + out_db, "weather")
	_vol("traffic_distant", 1.0, -16.0 + out_db)
	(_loops["wind"] as AudioStreamPlayer).pitch_scale = clampf(0.92 + ws * 0.15, 0.5, 1.5)

	var booth_k: float = world.booth.light.light_energy / world.booth.light_base_energy
	_vol("fluorescent_hum", booth_k, -10.0)
	_vol("crt_hum", 1.0, -14.0)
	var lamp_k: float = world.lot.lamp.spot.light_energy / world.lot.lamp.energy
	_vol("lamp_buzz", lamp_k, 2.0)

	# Heavier rain also muffles the outside a bit less (it is louder against the glass).
	_muffle.gain = db_to_linear(lerpf(lerpf(lerpf(-13.0, -8.3, heavy), -1.9, win), 0.0, _out))

	# Wall clock.
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer += 1.0
		_tick_alt = not _tick_alt
		_one_shot_3d("clock_tick", Vector3(0.55, 2.35, -1.03), -10.0 + _tick_boost_db() + Settings.mix_db("ambience"), 1.0 if _tick_alt else 0.9, "Interior", 1.0)

	# Trees creaking in strong wind.
	_creak_timer -= delta
	if _creak_timer <= 0.0:
		_creak_timer = randf_range(25.0, 70.0)
		if ws > 0.3 and not world.lot.trees.is_empty():
			var t: Node3D = world.lot.trees[randi() % mini(9, world.lot.trees.size())]
			_one_shot_3d("tree_creak", t.global_position + Vector3(0, 4, 0), -2.0 + Settings.mix_db("weather"), randf_range(0.8, 1.1), "Outside", 10.0)


	_far_away(delta)


## The rest of the town, a long way off: a dog, an owl by the canal, a siren going somewhere else.
## Heavy rain drowns it, and for a while around three there's nothing out there at all.
func _far_away(delta: float) -> void:
	var h := NightClock.hours_f()
	if NightClock.hour() != _hour:
		if _hour >= 0 and NightClock.hour() in [0, 3]:
			strike(12 if NightClock.hour() == 0 else 3)
		_hour = NightClock.hour()
	_far_timer -= delta
	if _far_timer > 0.0:
		return
	_far_timer = randf_range(50.0, 130.0)
	if Weather.rain > 0.75 or (h > 2.75 and h < 3.75):
		return
	var n: String = ["night_dog", "night_dog", "night_owl", "night_owl", "night_siren"].pick_random()
	var a := randf() * TAU
	_one_shot_3d(n, Vector3(cos(a) * 60.0, 6.0, sin(a) * 60.0), -5.0 - Weather.rain * 6.0 + Settings.mix_db("ambience"), randf_range(0.94, 1.06), "Outside", 40.0)


## The church clock across the canal: midnight, three, and seven when the shift ends.
func strike(times: int) -> void:
	for i in times:
		_one_shot_3d("night_bell", Vector3(-55.0, 20.0, 40.0), -4.0 + Settings.mix_db("ambience"), 1.0, "Outside", 50.0)
		await get_tree().create_timer(2.2).timeout


## The wall clock ticks a little louder at 02:00 (about +7 dB, easing back over the next quarter hour).
func _tick_boost_db() -> float:
	if NightClock.hour() != 2 or NightClock.minute() >= 15:
		return 0.0
	return 7.0 * (1.0 - NightClock.minute() / 15.0)


func _on_lightning(strength: float, distance: float) -> void:
	var delay := 0.25 + distance * 5.0
	var stream: AudioStream
	if distance < 0.35:
		stream = _thunders[1]
	else:
		stream = _thunders[0] if randf() < 0.6 else _thunders[2]
	await get_tree().create_timer(delay).timeout
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "Outside"
	p.volume_db = lerpf(-7.0, -15.0, distance) + linear_to_db(clampf(strength, 0.2, 1.0)) + Settings.mix_db("weather")
	p.pitch_scale = randf_range(0.85, 1.05)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _on_light_flicker() -> void:
	_one_shot_3d("light_flicker", Vector3(0, 2.4, 0.15), -11.0 + Settings.mix_db("ambience"), randf_range(0.9, 1.1))
