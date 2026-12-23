extends Node3D
## The area supervisor's van. It comes in off the access road, pulls up on the verge behind the booth, and
## backs out again when he's finished (scripts/story/spot_check.gd).

const CarModel := preload("res://scripts/world/car_model.gd")
const CarSound := preload("res://scripts/world/car_sound.gd")

const G := -0.15
const PARKED := Vector3(-0.45, G, 9.6)
const LANE := -3.3                     ## where it is on the road
const FAR := 44.0
const REG := "D417 KKE"

var world
var _model: CarModel
var _lamps: Array[SpotLight3D] = []
var _snd: Node3D
var _z := FAR
var _parked := false       ## testing: it's been put there (see --inspecttest in main.gd)


func setup(p_world) -> void:
	world = p_world
	name = "WorksVan"
	add_to_group("splashers")
	_model = CarModel.new()
	_model.style = "van"
	_model.paint = Color(0.62, 0.6, 0.5)
	_model.build()
	add_child(_model)
	for hp in _model.head_points:
		var sp := SpotLight3D.new()
		sp.position = hp
		sp.rotation_degrees = Vector3(-7, 180, 0)
		sp.light_color = Color(1.0, 0.92, 0.75)
		sp.light_energy = 3.0
		sp.spot_range = 22.0
		sp.spot_angle = 26.0
		sp.light_volumetric_fog_energy = 0.6
		add_child(sp)
		_lamps.append(sp)
	for p in [[_model.front_plate_z + 0.002, 0.0], [_model.rear_plate_z - 0.002, 180.0]]:
		_words(REG, 56, 0.0014, Vector3(0, _model.plate_y, p[0]), p[1], Color(0.02, 0.02, 0.02))
	for s in [-1.0, 1.0]:                # the firm's name down both sides
		_words("ASHFORD\nPARKING AUTHORITY", 64, 0.0024, Vector3(s * (_model.half_width - 0.044), 1.56, -1.38), s * 90.0, Color(0.1, 0.14, 0.3))
	_snd = CarSound.new()
	_snd.name = "Sound"
	add_child(_snd)
	_snd.setup("van", REG)      # (for when it goes: coming in is one recording, door and all)
	_put(FAR)
	_lights(true)


func _words(t: String, size: int, px: float, at: Vector3, turn: float, colour: Color) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://assets/fonts/LiberationSans-Bold.ttf")
	l.font_size = size
	l.pixel_size = px
	l.modulate = colour
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation_degrees.y = turn
	add_child(l)


## Where he gets in and out.
func door() -> Vector3:
	var p := global_transform * Vector3(-_model.half_width - 0.35, 0.0, _model.seat.z + 0.3)
	return Vector3(p.x, G, p.z)


func arrive() -> void:
	world.ambience.play_at("van_arrive", PARKED + Vector3(0, 0.8, 0), -4.0, "Outside", 8.0)
	await _drive(PARKED.z, 6.0, Tween.EASE_OUT)
	_lights(false)


## The door opens and shuts behind him.
func step_out() -> void:
	_model.open_door(0.3)
	await get_tree().create_timer(1.1).timeout
	_model.close_door()


## He gets in, and it backs out onto the road and away.
func leave() -> void:
	_model.open_door(0.3)
	await get_tree().create_timer(0.9).timeout
	await _model.close_door()
	world.ambience.play_at("car_door", door(), -6.0, "Outside", 6.0)
	_snd.start()
	await get_tree().create_timer(1.6).timeout
	_lights(true)
	await _drive(FAR, 8.0, Tween.EASE_IN)
	queue_free()


func _drive(to: float, seconds: float, how: Tween.EaseType) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(how)
	tw.tween_method(_put, _z, to, seconds)
	await tw.finished
	_snd.speed = 0.0


## `z` down the road: in the lane at first, then over onto the grass.
func _put(z: float) -> void:
	if _parked:
		z = PARKED.z
	var from := _z
	_z = z
	_snd.speed = absf(from - z) / maxf(get_process_delta_time(), 0.001) if from != z else 0.0
	position = Vector3(_x(z), G, z)
	rotation.y = atan2(_x(z - 0.6) - _x(z + 0.6), -1.2)
	_model.roll_wheels(from - z)


static func _x(z: float) -> float:
	return lerpf(PARKED.x, LANE, smoothstep(PARKED.z - 1.0, 20.0, z))


func _lights(on: bool) -> void:
	for l in _lamps:
		l.visible = on
	_model.head_mat.emission_energy_multiplier = 3.0 if on else 0.0
	_model.tail_mat.emission_energy_multiplier = 1.2 if on else 0.0
