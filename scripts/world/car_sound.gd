extends Node3D
## What a car sounds like: an engine (which one depends on the car) and its tyres on the wet road.
## Used by the visitors and by the cars going home. Everything sits on the "cars" volume slider.
##
##   var snd := CarSound.new();  add_child(snd);  snd.setup(style, reg);  snd.idle()
##   snd.speed = metres a second, every frame

const ENGINE_DB := -15.0    ## ticking over
const TYRES_DB := -13.0     ## at about 5 m/s, in the wet
## By body style; anything else goes by its registration, so a car always sounds like itself.
const ENGINES := {"van": "engine_van", "4x4": "engine_diesel", "mpv": "engine_diesel", "exec": "engine_petrol"}
const ANY := ["engine_petrol", "engine_tired", "engine_petrol", "engine_diesel", "engine_tired"]
## TKM 117 ("it doesn't have an engine, it has a breath"). Nobody hears its tyres either.
const GHOST := "engine_breath"

var speed := 0.0
var kind := ""
var _engine: AudioStreamPlayer3D
var _tyres: AudioStreamPlayer3D
var _on := 0.0        # 0 off .. 1 running
var _want := 0.0
var _rate := 1.0


func setup(style: String, reg: String, ghost := false) -> void:
	kind = GHOST if ghost else str(ENGINES.get(style, ANY[absi(hash(reg)) % ANY.size()]))
	_engine = _player(kind)
	_engine.position = Vector3(0, 0.6, 1.4)
	if not ghost:
		_tyres = _player("tyres_wet")
		_tyres.position = Vector3(0, 0.1, 0)
	_apply()


func _player(n: String, looped := true) -> AudioStreamPlayer3D:
	var s := load("res://assets/audio/%s.ogg" % n) as AudioStreamOggVorbis
	s.loop = looped
	var p := AudioStreamPlayer3D.new()
	p.name = n
	p.stream = s
	p.bus = "Outside"
	p.unit_size = 2.0
	p.max_db = 0.0
	p.volume_db = -80.0
	add_child(p)
	return p


## Already running (a car that turns up from the road).
func idle() -> void:
	_on = 1.0
	_want = 1.0
	_begin()


## Turn the key.
func start() -> void:
	var p := _player("engine_start", false)
	p.volume_db = ENGINE_DB + 2.0 + Settings.mix_db("cars")
	p.position = _engine.position
	p.finished.connect(p.queue_free)
	p.play()
	_want = 1.0
	_rate = 0.9
	_begin()


## Engine off.
func stop() -> void:
	_want = 0.0
	_rate = 2.2


func _begin() -> void:
	for p in [_engine, _tyres]:
		if p:
			p.play(randf() * p.stream.get_length())


func _process(delta: float) -> void:
	_on = move_toward(_on, _want, delta * _rate)
	if _on <= 0.0 and _want <= 0.0:
		if _engine.playing and speed < 0.05:
			_engine.stop()
			if _tyres:
				_tyres.stop()
		return
	_apply()


func _apply() -> void:
	var mix := Settings.mix_db("cars")
	var v := absf(speed)
	_engine.pitch_scale = 1.0 + v * (0.03 if kind == GHOST else 0.1)
	_engine.volume_db = ENGINE_DB + v * 0.6 + linear_to_db(maxf(_on, 0.0001)) + mix
	if _tyres:
		# Hardly there on a dry road, a long hiss on a soaked one.
		var roll := clampf(v / 5.0, 0.0, 1.2)
		_tyres.pitch_scale = 0.75 + roll * 0.3
		_tyres.volume_db = TYRES_DB + linear_to_db(maxf(roll * lerpf(0.35, 1.0, Weather.wetness), 0.0001)) + mix
