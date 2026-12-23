extends RefCounted
## Drivers look where they're going: a car stops for anybody on foot in its way, waits, and gets cross about it.
## Used by the visitors (visitor_car.gd) and by the cars going home (leaving_car.gd).
##
## Whoever's out in the car park is in the group "on_foot" (this guard's camera, and the other guards' figures).
## CO-OP: every machine works it out for itself from the same people, so there's nothing to send.
##
## TKM 117 stops for you as well. It doesn't sound its horn.

const LOOK := 11.0         ## metres ahead a driver takes notice of
const GAP := 1.7           ## how far off they stop
const BODY := 0.35         ## half a person, and a bit
const BRAKE := 4.0         ## stopping in good time (m/s2)...
const STAMP := 9.0         ## ...and when you've jumped out
const PATIENCE := [1.4, 5.5, 12.0]     ## seconds stood still before the tap, the two taps, and leaning on it
const AGAIN := 11.0        ## and every so often after that

const HORN := ["car_horn_1", "car_horn_2", "car_horn_3"]     ## a tap, two taps, leaning on it

const SAY := {
	"Sandra Pike": ["Dave, love! I'm on in five minutes!", "Dave! Handbrake's not what it was!"],
	"Michael Adeyemi": ["You directing the traffic now?", "I can do this all night, boss. I can't, actually. Move."],
	"Kevin Platt": ["Mind your toes, mate!", "I've got the dog in the back! He'll start!"],
	"Dr Helen Marsh": ["I have patients. They're bleeding. MOVE.", "Is this a joke? Is somebody filming this?"],
	"Tom Baxter": ["What are you doing? Not in the headlights. Move.", "Please. People can see me."],
	"Janet Lowe": ["Eleven years, and nobody's ever stood there.", "I've got all night, dear. No, I haven't."],
	"Mick Doyle": ["Oi! It's me brother's car! He'll kill me!", "Come on, pal, I've only just got better!"],
	"Doris Fenn": ["You're in the road, dear!", "Are you all right, dear? Shall I get somebody?"],
}
const GOING_HOME := ["I've just done twelve hours! Shift!", "Come on, mate, I want me bed!", "Do you mind? Some of us have homes!", "Out the road!"]
const CLOSE_ONE := ["Are you trying to get killed?", "Jesus! Look where you're going!", "I nearly had you then!"]

var car: Node3D
var driver := ""            ## who's driving ("" = somebody going home)
var ghost := false
var held := false           ## stopped, or stopping, for somebody
var waited := 0.0           ## seconds stood still for them
var honks := 0
var _said := 0
var _next := 0.0
var _close := false


func _init(p_car: Node3D, p_driver := "", p_ghost := false) -> void:
	car = p_car
	driver = p_driver
	ghost = p_ghost


## The fastest this car should be going, with `ahead` metres between its bumper and whoever's in the way.
## curve/dist: the path and how far along it the middle of the car is. dir: 1 forwards, -1 backing out.
## bumper: from the middle to the end that's leading. left: how much further it means to go.
func speed_limit(curve: Curve3D, dist: float, dir: float, bumper: float, half_width: float, left: float, speed: float, delta: float) -> float:
	var ahead := INF
	var who: Node3D = null
	for n in car.get_tree().get_nodes_in_group("on_foot"):
		var p: Vector3 = (n as Node3D).global_position
		var off := curve.get_closest_offset(Vector3(p.x, -0.15, p.z))
		var on := curve.sample_baked(off)
		if Vector2(on.x - p.x, on.z - p.z).length() > half_width + BODY:
			continue
		var d := (off - dist) * dir - bumper
		if d > -0.4 and d < minf(LOOK, left + 0.6) and d < ahead:
			ahead = d
			who = n
	if who == null:
		if held and waited > 0.4:      # a moment to be sure you've gone
			waited = minf(waited, 0.9) - delta
			return 0.0
		held = false
		waited = 0.0
		honks = 0
		_said = 0
		_next = PATIENCE[0]
		_close = false
		return INF
	if not held:
		_next = PATIENCE[0]
		_close = speed > 2.0 and speed * speed / (2.0 * STAMP) > ahead - 0.7
	held = true
	if speed < 0.05:
		waited += delta
		_cross(who)
	return 0.0 if ahead < 0.25 else sqrt(2.0 * BRAKE * maxf(ahead - GAP, 0.0))


## Stopping for somebody is harder than easing up to the window.
func slow(speed: float, limit: float, delta: float) -> float:
	return move_toward(speed, limit, STAMP * delta)


func _cross(who: Node3D) -> void:
	if _close and not ghost:          # that was too near for a polite toot
		_close = false
		_horn(3)
		_shout(who, CLOSE_ONE[absi(hash(driver)) % CLOSE_ONE.size()])
		_next = waited + PATIENCE[1]
		honks = 1
		return
	if ghost or waited < _next:
		return
	_horn(mini(honks + 1, 3) if honks < 3 else 2)
	honks += 1
	_next = PATIENCE[honks] if honks < PATIENCE.size() else waited + AGAIN
	if honks >= 2:
		var lines: Array = SAY.get(driver, GOING_HOME)
		if _said < lines.size():
			_shout(who, lines[_said])
			_said += 1


func _horn(n: int) -> void:
	if car.world:
		car.world.ambience.play_at(HORN[n - 1], car.global_position + car.global_basis * Vector3(0, 0.7, 1.8), -6.0 + Settings.mix_db("cars"), "Outside", 6.0)


## Only the one who's stood there gets shouted at (the camera's this guard's; the others have their own).
func _shout(who: Node3D, line: String) -> void:
	if who.has_signal("shouted_at"):
		who.emit_signal("shouted_at", driver, line)
