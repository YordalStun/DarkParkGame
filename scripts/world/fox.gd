extends Node3D
## A fox, some nights after midnight. It trots across the car park, stops to look at things, puts its nose in
## the bin by the booth, and it's off the moment somebody comes near or a car moves. Nothing to do with it:
## you either see it or you don't.
##
## CO-OP: the host decides when, and sends the way it's going (night_events.gd, "fox"); each machine runs its own.

const G := -0.15
const TROT := 1.9
const BOLT := 7.0
const SHY := 6.5                 ## how near you can get
const CAR_SHY := 10.0
## Ways across: [x, z, what it does there].
const WAYS := [
	[[-19.0, -6.2, ""], [-13.6, -7.2, ""], [-7.6, -6.7, "look"], [-0.4, -5.2, ""], [2.3, -2.95, "sniff"], [4.6, -4.6, "look"], [12.0, -6.6, ""], [23.0, -5.4, ""]],
	[[24.0, -20.4, ""], [16.0, -19.6, ""], [6.0, -19.0, "sniff"], [-2.0, -19.0, "look"], [-8.6, -18.88, ""], [-13.4, -18.88, ""], [-20.0, -20.2, ""]],
	[[-19.0, -19.8, ""], [-13.4, -18.88, ""], [-8.9, -18.88, "sniff"], [0.8, -18.6, ""], [0.8, -8.0, "look"], [2.3, -2.95, "sniff"], [9.8, -5.8, ""], [23.0, -4.8, ""]],
]

var story
var tame := false                ## testing: stays put to have its picture taken
var state := "trot"              ## trot | sniff | look | bolt
var _way: Array = []
var _t := 0.0
var _phase := 0.0
var _legs: Array = []
var _head: Node3D
var _tail: Node3D
var _body: Node3D
var _eyes: StandardMaterial3D


func setup(p_story, way: int, backwards: bool) -> void:
	story = p_story
	name = "Fox"
	_way = WAYS[way].duplicate()
	if backwards:
		_way.reverse()
	_build()
	var a: Array = _way.pop_front()
	position = Vector3(a[0], G, a[1])
	_turn(Vector3(_way[0][0], G, _way[0][1]) - position, 1.0)


func _build() -> void:
	var red := MK.mat(Color(0.21, 0.085, 0.032), "", 0.95)
	var white := MK.mat(Color(0.42, 0.38, 0.33), "", 0.95)
	var dark := MK.mat(Color(0.035, 0.028, 0.025), "", 0.95)
	_body = Node3D.new()
	add_child(_body)
	for i in 4:
		var hip := Node3D.new()
		hip.position = Vector3(-0.06 if i % 2 == 0 else 0.06, 0.3, 0.17 if i < 2 else -0.17)
		_body.add_child(hip)
		MK.box(hip, Vector3(0.045, 0.16, 0.06), Vector3(0, -0.07, 0), red)
		MK.box(hip, Vector3(0.035, 0.16, 0.04), Vector3(0, -0.22, 0.005), dark)
		_legs.append(hip)
	MK.box(_body, Vector3(0.15, 0.15, 0.46), Vector3(0, 0.36, 0), red)
	MK.box(_body, Vector3(0.12, 0.04, 0.4), Vector3(0, 0.275, 0.02), white)
	MK.box(_body, Vector3(0.11, 0.13, 0.16), Vector3(0, 0.43, 0.26), red, Vector3(-30, 0, 0))          # neck
	_head = Node3D.new()
	_head.position = Vector3(0, 0.5, 0.33)
	_body.add_child(_head)
	MK.box(_head, Vector3(0.13, 0.11, 0.12), Vector3(0, 0, 0.03), red)
	MK.box(_head, Vector3(0.055, 0.05, 0.13), Vector3(0, -0.025, 0.14), red)
	MK.box(_head, Vector3(0.05, 0.03, 0.12), Vector3(0, -0.057, 0.13), white)
	MK.box(_head, Vector3(0.025, 0.025, 0.02), Vector3(0, -0.01, 0.21), dark)
	_eyes = MK.emissive(Color(0.9, 1.0, 0.55), 0.0, Color(0.05, 0.04, 0.02))
	for sx in [-1.0, 1.0]:
		MK.taper(_head, Vector3(0.05, 0.1, 0.025), 0.008, 0.0, Vector3(sx * 0.045, 0.1, 0.0), dark, Vector3(0, 0, -sx * 8.0))
		MK.box(_head, Vector3(0.018, 0.014, 0.01), Vector3(sx * 0.036, 0.018, 0.093), _eyes)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.4, -0.22)
	_body.add_child(_tail)
	MK.box(_tail, Vector3(0.07, 0.07, 0.14), Vector3(0, 0, -0.06), red)
	MK.box(_tail, Vector3(0.1, 0.1, 0.22), Vector3(0, 0, -0.22), red)
	MK.box(_tail, Vector3(0.075, 0.075, 0.09), Vector3(0, 0, -0.37), white)
	_tail.rotation_degrees.x = -28.0


func _process(delta: float) -> void:
	if _way.is_empty():
		queue_free()
		return
	_t += delta
	var them := _nearest()
	if state != "bolt" and not tame and (_too_near() or _car_coming()):
		_bolt()
	match state:
		"trot", "bolt":
			var to := Vector3(_way[0][0], G, _way[0][1]) - position
			var v := TROT if state == "trot" else BOLT
			if to.length() < v * delta + 0.05:
				var at: Array = _way.pop_front()
				if state == "trot" and str(at[2]) != "" and not _way.is_empty():
					state = at[2]
					_t = 0.0
				return
			_turn(to, minf(1.0, delta * (5.0 if state == "trot" else 12.0)))
			position += to.normalized() * v * delta
			_run(delta, v)
		"sniff":
			_rest(delta)
			_head.rotation.x = lerpf(_head.rotation.x, 0.9 + sin(_t * 9.0) * 0.08, delta * 5.0)
			_head.position.y = lerpf(_head.position.y, 0.36, delta * 5.0)
			if _t > 4.5 and not tame:
				state = "look"
				_t = 0.0
		"look":
			_rest(delta)
			# Straight at whoever's about; otherwise at nothing in particular.
			var want := sin(_t * 0.9) * 0.7
			if them != Vector3.INF:
				var d := them - position
				want = clampf(wrapf(atan2(d.x, d.z) - rotation.y, -PI, PI), -1.5, 1.5)
			_head.rotation.y = lerp_angle(_head.rotation.y, want, minf(1.0, delta * 7.0))
			if _t > 2.8 and not tame:
				state = "trot"
	if state in ["trot", "bolt"]:
		_head.rotation = _head.rotation.lerp(Vector3.ZERO, minf(1.0, delta * 6.0))
		_head.position.y = lerpf(_head.position.y, 0.5, minf(1.0, delta * 6.0))
	_eyes.emission_energy_multiplier = _shine()


func _run(delta: float, v: float) -> void:
	_phase += delta * v * (7.5 if state == "trot" else 3.6)
	for i in 4:
		# A trot: opposite corners together. Flat out: front pair, then back pair.
		var off := (PI if i in [1, 2] else 0.0) if state == "trot" else (0.0 if i < 2 else PI * 0.8)
		(_legs[i] as Node3D).rotation.x = sin(_phase + off) * (0.5 if state == "trot" else 0.95)
	_body.position.y = absf(sin(_phase)) * (0.012 if state == "trot" else 0.05)
	_tail.rotation.y = sin(_phase * 0.5) * 0.12
	_tail.rotation.x = lerpf(_tail.rotation.x, deg_to_rad(-28.0 if state == "trot" else -4.0), delta * 6.0)


func _rest(delta: float) -> void:
	for l in _legs:
		(l as Node3D).rotation.x = lerpf((l as Node3D).rotation.x, 0.0, minf(1.0, delta * 10.0))
	_body.position.y = lerpf(_body.position.y, 0.0, minf(1.0, delta * 10.0))


func _turn(to: Vector3, k: float) -> void:
	if to.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), k)


## Off, whichever edge is away from them.
func _bolt() -> void:
	state = "bolt"
	var from := _nearest()
	var away := 1.0 if position.x > 0.0 else -1.0
	if from != Vector3.INF and _flat(from) < SHY * 1.6:
		away = 1.0 if position.x >= from.x else -1.0
	# Out to the open aisle first, then along it. (Not through a parked car.)
	var z := -7.0 if position.z > -13.0 else -18.88
	_way = [[position.x + away * 2.0, z, ""], [away * 15.0, z, ""], [away * 26.0, z + 0.8, ""]]


## Where the nearest person on foot is, or INF.
func _nearest() -> Vector3:
	var best := Vector3.INF
	for n in get_tree().get_nodes_in_group("on_foot"):
		var p: Vector3 = (n as Node3D).global_position
		if best == Vector3.INF or _flat(p) < _flat(best):
			best = p
	return best


func _too_near() -> bool:
	var p := _nearest()
	return p != Vector3.INF and _flat(p) < SHY


func _car_coming() -> bool:
	for c in get_tree().get_nodes_in_group("splash_car"):
		if c.get("state") in ["approach", "entering", "leaving", "moving"] and _flat((c as Node3D).global_position) < CAR_SHY:
			return true
	return false


## Its eyes in your torch.
func _shine() -> float:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or story == null or story.roam == null or not story.roam.outside:
		return 0.0
	var at := _head.global_position
	var from := at - cam.global_position
	var beam := clampf((-cam.global_basis.z.dot(from.normalized()) - 0.9) * 14.0, 0.0, 1.0)
	var facing := clampf(-(_head.global_basis.z.normalized().dot(from.normalized())) * 1.6 - 0.4, 0.0, 1.0)
	return 7.0 * beam * facing * clampf(1.4 - from.length() / 22.0, 0.0, 1.0)


func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()
