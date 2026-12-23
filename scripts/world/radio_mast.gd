extends Node3D
## A radio mast on the side of a hut (co-op, the radio link between the two huts): two wall brackets, a
## pole in two sections, the CB set in a grey box at head height, a cable, and a whip aerial with three
## spokes on top.
##
## Local space: the pole stands at the origin, the wall is behind it (-Z) and you stand in front (+Z).
##
##   m.finished()          up already (loaded from the save)
##   await m.put_up()      somebody's fitting it: the whole job, piece by piece (SECONDS long)
##
## `reach` is how far the brackets hold the pole off the wall (it has to clear the roof's edge): set it
## before adding the mast to the tree. view_point(), look_point() and hands() are for the player fitting it:
## where they stand, what they watch and what each hand's doing.
##
## `pose(t)` draws any moment of the job, so everyone's copy looks the same and it can be tested.
## Once it's up: the aerial bends in the wind, the red tip light blinks, and the lamp on the box
## flickers when something's going over the air (`busy`) or goes red when the signal's lost (`lost`).

signal cue(name: String)      ## a moment in the job worth a sound (see CUES)

const SECONDS := 13.0
const POLE_R := 0.032
const LOWER := 2.0            ## the bottom section's length
const UPPER := 1.7            ## the top section slides up out of it
const POLE_TOP := 3.6
const BOX_Y := 1.42
const BRACKETS := [0.75, 1.85]

## The job: name -> [starts, ends] in seconds.
const STEPS := {
	"carton": [0.0, 0.7],     # the cardboard box goes down
	"bracket0": [0.8, 2.2],   # each bracket is offered up and its bolts are run in
	"bracket1": [2.2, 3.6],
	"stand": [3.7, 5.0],      # the bottom section swings up into the brackets
	"extend": [5.1, 7.0],     # the top section goes up in three pushes
	"set": [7.1, 8.2],        # the CB set is lifted out and hooked on
	"cable": [8.2, 9.4],      # cable: up the pole, and in through the wall
	"whip": [9.5, 10.8],      # the aerial pulls out
	"spokes": [10.5, 11.4],   # and its three spokes drop open
	"power": [11.6, 13.0],    # switch on: the lamp stutters, then the tip light comes on
}
## [when, name]: sounds for the player's ears, sent out through `cue`.
## ("fix" is the box going down, then the ratchet running the brackets' bolts in, 4.5 s of it.)
const CUES := [[0.55, "fix"], [4.9, "clank"], [5.5, "slide"], [6.15, "slide"], [6.8, "clank"], [8.1, "hook"], [8.9, "hook"], [10.0, "slide"],
	[11.3, "hook"], [11.7, "switch"], [11.9, "static"]]

var reach := 0.1              ## the wall's face is this far behind the pole
var busy := false             ## something's being sent: the lamp flickers
var lost := false             ## no signal: the lamp goes red
var on := false               ## up and switched on
var t := 0.0                  ## how far through the job (seconds)

var _carton: Node3D
var _lid: Array[Node3D] = []
var _kit_radio: Node3D
var _brackets: Array[Node3D] = []
var _bolts: Array = []        ## per bracket: its bolts
var _pole: Node3D             ## hinged at the foot
var _upper: Node3D
var _head: Node3D             ## the aerial, on the top section
var _whip: Array[Node3D] = []
var _spokes: Array[Node3D] = []
var _set: Node3D
var _cable: Array = []        ## [mesh, reach from, reach to]
var _lamp_mat: StandardMaterial3D
var _tip_mat: StandardMaterial3D
var _tip: OmniLight3D
var _work: SpotLight3D
var _clock := 0.0
var _spring := 0.0            ## the whip still wobbling from being pulled out


func _init() -> void:
	name = "RadioMast"


func _ready() -> void:
	_build()
	pose(SECONDS if on else 0.0)


## Already up: no job to watch.
func finished() -> void:
	on = true
	t = SECONDS
	if is_node_ready():
		pose(t)


## Somebody fits it, start to finish. Returns when it's switched on.
func put_up() -> void:
	on = false
	t = 0.0
	var next := 0
	while t < SECONDS:
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if not is_inside_tree():
			return
		t = minf(SECONDS, t + get_process_delta_time())
		while next < CUES.size() and t >= float(CUES[next][0]):
			cue.emit(CUES[next][1])
			next += 1
		pose(t)
	on = true


# ------------------------------------------------------------------ building
func _build() -> void:
	var galv := MK.mat(Color(0.58, 0.6, 0.61), "metal", 0.4, 1.0, 0.7)
	var dark := MK.mat(Color(0.3, 0.31, 0.33), "metal", 0.55, 1.0, 0.5)
	var grey := MK.mat(Color(0.42, 0.43, 0.44), "metal", 0.6, 1.0, 0.35)
	var chrome := MK.mat(Color(0.82, 0.83, 0.85), "metal", 0.2, 1.0, 0.95)
	var black := MK.mat(Color(0.05, 0.05, 0.055), "", 0.55)
	var card := MK.mat(Color(0.55, 0.43, 0.28), "", 0.95)

	# The cardboard box it all came in, on the ground beside the pole.
	_carton = Node3D.new()
	add_child(_carton)
	_carton.position = Vector3(0.52, 0, 0.18)
	_carton.rotation_degrees.y = 14.0
	MK.box(_carton, Vector3(0.44, 0.02, 0.32), Vector3(0, 0.01, 0), card)
	for s in [-1.0, 1.0]:
		MK.box(_carton, Vector3(0.44, 0.24, 0.012), Vector3(0, 0.12, s * 0.155), card)
		MK.box(_carton, Vector3(0.012, 0.24, 0.32), Vector3(s * 0.215, 0.12, 0), card)
		var flap := Node3D.new()
		_carton.add_child(flap)
		flap.position = Vector3(0, 0.24, s * 0.155)
		flap.set_meta("side", s)
		MK.box(flap, Vector3(0.43, 0.008, 0.15), Vector3(0, 0, -s * 0.075), card)
		_lid.append(flap)

	# A torch stood in the open carton lights the wall while they work.
	var torch := MK.cyl(_carton, 0.028, 0.024, 0.17, Vector3(-0.13, 0.3, -0.06), black, 8, Vector3(-18, 0, 10))
	torch.name = "WorkTorch"
	_work = SpotLight3D.new()
	_work.light_color = Color(1.0, 0.94, 0.8)
	_work.spot_range = 5.0
	_work.spot_angle = 48.0
	_work.spot_attenuation = 0.9
	_work.light_energy = 0.0
	add_child(_work)
	var lamp := Vector3(0.62, 0.42, 0.7)
	_work.transform = Transform3D(Basis.looking_at(Vector3(-0.15, 1.75, -reach * 0.5) - lamp, Vector3.UP), lamp)

	# Wall brackets: a plate with four bolts, and an arm out to a collar round the pole.
	var wall := -reach
	for y in BRACKETS:
		var b := Node3D.new()
		add_child(b)
		b.position = Vector3(0, y, 0)
		MK.box(b, Vector3(0.2, 0.14, 0.014), Vector3(0, 0, wall + 0.007), galv)
		MK.box(b, Vector3(0.045, 0.045, reach), Vector3(0, 0, wall * 0.5), galv)
		if reach > 0.3:   # a long arm gets a brace under it
			var brace := MK.box(b, Vector3(0.025, 0.025, reach * 0.85), Vector3(0, -0.1, wall + reach * 0.4), galv)
			brace.rotation.x = -atan2(0.2, reach * 0.8)
		MK.cyl(b, POLE_R + 0.014, POLE_R + 0.014, 0.05, Vector3.ZERO, dark, 10)
		var bolts := []
		for bx in [-0.075, 0.075]:
			for by in [-0.045, 0.045]:
				var bolt := Node3D.new()
				b.add_child(bolt)
				bolt.position = Vector3(bx, by, wall + 0.018)
				MK.cyl(bolt, 0.013, 0.013, 0.014, Vector3.ZERO, chrome, 6, Vector3(90, 0, 0))
				bolts.append(bolt)
		_brackets.append(b)
		_bolts.append(bolts)

	# The pole: hinged at its foot so it can be walked up to vertical.
	_pole = Node3D.new()
	add_child(_pole)
	MK.cyl(_pole, POLE_R, POLE_R, LOWER, Vector3(0, LOWER * 0.5, 0), galv, 8)
	MK.cyl(_pole, POLE_R + 0.01, POLE_R + 0.01, 0.07, Vector3(0, LOWER - 0.02, 0), dark, 8)   # the clamp
	MK.box(_pole, Vector3(0.16, 0.02, 0.16), Vector3(0, 0.01, 0), dark)                       # foot plate
	_upper = Node3D.new()
	_pole.add_child(_upper)
	MK.cyl(_upper, POLE_R * 0.72, POLE_R * 0.72, UPPER, Vector3(0, UPPER * 0.5, 0), galv, 8)

	# The aerial on top: a spring, a whip in two pieces, three spokes, and the red light.
	_head = Node3D.new()
	_upper.add_child(_head)
	_head.position = Vector3(0, UPPER, 0)
	MK.cyl(_head, 0.026, 0.03, 0.07, Vector3(0, 0.03, 0), black, 8)
	_tip_mat = MK.emissive(Color(1.0, 0.12, 0.08), 0.0, Color(0.25, 0.03, 0.02))
	MK.box(_head, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.0, 0.045), _tip_mat)
	_tip = MK.omni(_head, Vector3(0, 0.02, 0.12), Color(1.0, 0.15, 0.08), 0.0, 2.2)
	_tip.light_specular = 0.2
	var root := Node3D.new()
	_head.add_child(root)
	root.position = Vector3(0, 0.06, 0)
	_whip.append(root)
	MK.cyl(root, 0.007, 0.011, 0.8, Vector3(0, 0.4, 0), chrome, 6).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var end := Node3D.new()
	root.add_child(end)
	_whip.append(end)
	MK.cyl(end, 0.004, 0.006, 0.8, Vector3(0, 0.4, 0), chrome, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MK.sphere(end, 0.012, Vector3(0, 0.8, 0), black, 6, 4)
	for i in 3:
		var turn := Node3D.new()
		_head.add_child(turn)
		turn.rotation_degrees.y = 60.0 + i * 120.0
		var sp := Node3D.new()
		turn.add_child(sp)
		MK.cyl(sp, 0.004, 0.006, 0.55, Vector3(0, 0.275, 0), chrome, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spokes.append(sp)

	# The CB set: a weatherproof box with a lamp, a dial and a hood.
	_set = Node3D.new()
	add_child(_set)
	MK.box(_set, Vector3(0.28, 0.2, 0.13), Vector3(0, 0, 0), grey)
	MK.box(_set, Vector3(0.32, 0.018, 0.18), Vector3(0, 0.108, 0.015), dark, Vector3(8, 0, 0))
	MK.box(_set, Vector3(0.12, 0.05, 0.006), Vector3(-0.055, 0.03, 0.067), black)
	MK.box(_set, Vector3(0.1, 0.02, 0.008), Vector3(-0.055, 0.03, 0.069), MK.emissive(Color(1.0, 0.55, 0.15), 0.7))
	MK.cyl(_set, 0.022, 0.022, 0.02, Vector3(0.085, 0.025, 0.072), black, 10, Vector3(90, 0, 0))
	_lamp_mat = MK.emissive(Color(1.0, 0.4, 0.1), 0.0, Color(0.12, 0.05, 0.02))
	MK.box(_set, Vector3(0.024, 0.024, 0.01), Vector3(0.085, -0.045, 0.068), _lamp_mat)
	MK.cyl(_set, 0.012, 0.012, 0.03, Vector3(-0.08, -0.112, 0), black, 6)    # glands for the cables
	MK.cyl(_set, 0.012, 0.012, 0.03, Vector3(0.0, 0.112, -0.03), black, 6)

	# The cable, a run at a time: up the pole, and down, back and in through the wall.
	var bx := Vector3(0, BOX_Y, 0.11)
	var runs := [
		[bx + Vector3(0.0, 0.12, -0.03), Vector3(0.045, BOX_Y + 0.3, 0.0)],
		[Vector3(0.045, BOX_Y + 0.3, 0.0), Vector3(0.04, POLE_TOP - 0.02, 0.0)],
		[bx + Vector3(-0.08, -0.12, 0.0), Vector3(-0.1, BOX_Y - 0.42, 0.02)],
		[Vector3(-0.1, BOX_Y - 0.42, 0.02), Vector3(-0.16, BOX_Y - 0.36, wall)],
	]
	for r in runs:
		var a: Vector3 = r[0]
		var b2: Vector3 = r[1]
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = a
		var d := b2 - a
		pivot.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		var c := MK.cyl(pivot, 0.009, 0.009, d.length(), Vector3(0, d.length() * 0.5, 0), black, 5)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.set_meta("len", d.length())
		_cable.append(pivot)
	MK.box(self, Vector3(0.06, 0.06, 0.02), Vector3(-0.16, BOX_Y - 0.36, wall + 0.01), black).name = "Grommet"


# ------------------------------------------------------------------ the job
static func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


## 0..1: how far through one step we are at `at` seconds.
static func step_at(step: String, at: float) -> float:
	var s: Array = STEPS[step]
	return clampf((at - float(s[0])) / (float(s[1]) - float(s[0])), 0.0, 1.0)


## Everything exactly as it is `at` seconds into the job.
func pose(at: float) -> void:
	if _pole == null:
		return
	# The carton comes down out of their hands, and its flaps fold back.
	var c := step_at("carton", at)
	_carton.visible = at < SECONDS and (at > 0.0) or (at >= SECONDS and not on)
	_carton.position.y = lerpf(0.75, 0.0, _ease(c))
	for f in _lid:
		f.rotation_degrees.x = float(f.get_meta("side")) * lerpf(0.0, -150.0, _ease(clampf((c - 0.6) / 0.4, 0.0, 1.0)))
	_work.light_energy = 3.2 * clampf((at - 0.5) / 0.3, 0.0, 1.0) * clampf((SECONDS - at) / 0.4, 0.0, 1.0)
	_work.visible = _work.light_energy > 0.0
	# Brackets: up to the wall, then the bolts wind in one after another.
	for i in 2:
		var k := step_at("bracket%d" % i, at)
		var up := _ease(clampf(k / 0.3, 0.0, 1.0))
		_brackets[i].visible = k > 0.0
		_brackets[i].position = Vector3(0, BRACKETS[i], 0).lerp(Vector3(0.25, BRACKETS[i] - 0.45, 0.45), 1.0 - up)
		for j in 4:
			var w := clampf((k - 0.3 - j * 0.17) / 0.17, 0.0, 1.0)
			_bolts[i][j].position.z = -reach + 0.018 + (1.0 - w) * 0.03
			_bolts[i][j].rotation.z = -w * TAU * 1.5
			_bolts[i][j].visible = w > 0.0 or k >= 1.0
	# The pole swings up from leaning well out to upright, with a knock against the collars.
	var st := step_at("stand", at)
	_pole.visible = st > 0.0
	var lean := lerpf(62.0, 0.0, 1.0 - pow(1.0 - st, 2.2) if st < 1.0 else 1.0)
	if st >= 1.0 and at < STEPS["stand"][1] + 0.5:
		lean = sin((at - float(STEPS["stand"][1])) * 34.0) * 1.2 * (1.0 - (at - float(STEPS["stand"][1])) / 0.5)
	_pole.rotation_degrees.x = lean
	# The top section: three pushes with a breath between them.
	var ex := step_at("extend", at) * 3.0
	var pushes := floorf(ex) + _ease(clampf((ex - floorf(ex)) / 0.75, 0.0, 1.0)) if ex < 3.0 else 3.0
	_upper.position.y = lerpf(LOWER - UPPER + 0.06, POLE_TOP - UPPER, pushes / 3.0)
	# The set: out of the carton, up to head height, dropped on to its hooks.
	var s := step_at("set", at)
	_set.visible = s > 0.0
	var from := _carton.position + Vector3(0, 0.2, 0)
	var home := Vector3(0, BOX_Y, 0.11)
	var over := home + Vector3(0, 0.07, 0.05)
	if s < 0.75:
		var q := _ease(s / 0.75)
		_set.position = from.lerp(over, q) + Vector3(0, 0, sin(q * PI) * 0.25)
		_set.rotation_degrees = Vector3(0, 0, (1.0 - q) * -25.0)
	else:
		_set.position = over.lerp(home, _ease((s - 0.75) / 0.25))
		_set.rotation = Vector3.ZERO
	# The cable runs on, one length after another.
	var cb := step_at("cable", at) * 4.0
	for i in 4:
		var k2 := clampf(cb - i, 0.0, 1.0)
		_cable[i].visible = k2 > 0.0
		_cable[i].scale = Vector3(1, maxf(k2, 0.001), 1)
	(get_node("Grommet") as Node3D).visible = cb >= 3.0
	# The whip telescopes out; the spokes drop open like an umbrella.
	var wh := _ease(step_at("whip", at))
	(_whip[0] as Node3D).scale = Vector3(1, lerpf(0.25, 1.0, clampf(wh * 2.0, 0.0, 1.0)), 1)
	(_whip[1] as Node3D).position.y = 0.8 * maxf(wh * 2.0 - 1.0, 0.0)
	(_whip[1] as Node3D).visible = wh > 0.5
	_spring = maxf(0.0, 1.0 - (at - 10.4) / 2.6) if at > 10.4 else 0.0
	var op := step_at("spokes", at)
	var drop := 1.0 - pow(1.0 - op, 3.0) + sin(op * PI * 3.0) * 0.08 * (1.0 - op)
	for sp in _spokes:
		sp.rotation_degrees.x = lerpf(8.0, 112.0, drop)
	# Switching on.
	var pw := step_at("power", at)
	if at < SECONDS:
		var stutter := pw > 0.0 and (pw > 0.55 or fmod(pw * 23.0, 1.0) > 0.45)
		_lamp(Color(1.0, 0.4, 0.1), 3.0 if stutter else 0.0)
		_tip_glow(1.0 if pw > 0.8 else 0.0)


func _lamp(col: Color, energy: float) -> void:
	_lamp_mat.emission = col
	_lamp_mat.emission_energy_multiplier = energy


func _tip_glow(k: float) -> void:
	_tip_mat.emission_energy_multiplier = 5.0 * k
	_tip.light_energy = 0.7 * k


## A value part way through a list of [when, value] moments, eased between them.
static func _track(keys: Array, at: float) -> Variant:
	for i in range(1, keys.size()):
		if at <= float(keys[i][0]):
			var k := _ease(clampf((at - float(keys[i - 1][0])) / (float(keys[i][0]) - float(keys[i - 1][0])), 0.0, 1.0))
			return lerp(keys[i - 1][1], keys[i][1], k)
	return keys[-1][1]


## Where to look during the job (global): the thing that's moving.
func look_point(at: float) -> Vector3:
	var w := -reach
	return global_transform * (_track([[0.0, Vector3(0.45, 0.5, 0.15)], [0.7, Vector3(0.4, 0.35, 0.1)], [1.1, Vector3(0, 0.8, w)],
		[2.1, Vector3(0, 0.78, w)], [2.6, Vector3(0, 1.75, w)], [3.6, Vector3(0, 1.75, w)], [4.1, Vector3(0, 1.1, 0.4)],
		[5.0, Vector3(0, 1.7, 0)], [5.4, Vector3(0, 2.2, 0)], [7.0, Vector3(0, 2.9, 0)], [7.5, Vector3(0.2, 0.9, 0.1)],
		[8.1, Vector3(0, 1.4, 0.1)], [8.7, Vector3(0, 1.35, 0.05)], [9.4, Vector3(0, 2.2, 0)], [10.1, Vector3(0, 3.6, 0)],
		[11.4, Vector3(0, 3.8, 0)], [11.9, Vector3(0, 1.42, 0.05)], [12.3, Vector3(0, 1.6, 0.05)], [13.0, Vector3(0, 2.5, 0.05)]], at) as Vector3)


## Where the eyes of whoever's fitting it are (global): in close for the bolts, back out of the way of the pole.
func view_point(at: float) -> Vector3:
	var close := 0.62 - reach          # an arm's length from the wall
	return global_transform * (_track([[0.0, Vector3(0.7, 1.4, 1.35)], [0.7, Vector3(0.6, 1.1, 0.95)], [1.2, Vector3(0.36, 1.2, close)],
		[2.2, Vector3(0.36, 1.2, close)], [2.7, Vector3(0.36, 1.58, close)], [3.5, Vector3(0.36, 1.58, close)], [4.0, Vector3(0.7, 1.45, 1.55)],
		[4.9, Vector3(0.42, 1.5, 0.66)], [5.3, Vector3(0.3, 1.52, 0.62)], [7.0, Vector3(0.3, 1.56, 0.62)], [7.5, Vector3(0.42, 1.25, 0.85)],
		[8.1, Vector3(0.12, 1.52, 0.78)], [9.4, Vector3(0.24, 1.54, 0.72)], [10.0, Vector3(0.8, 1.5, 1.9)], [11.4, Vector3(0.8, 1.5, 2.0)],
		[11.75, Vector3(0.2, 1.5, 0.72)], [12.1, Vector3(0.2, 1.5, 0.72)], [13.0, Vector3(0.7, 1.5, 2.5)]], at) as Vector3)


## What the hands are on (global): [left, right], each a point or null when that hand's free.
func hands(at: float) -> Array:
	var l = null
	var r = null
	if at < 0.75:                                   # putting the carton down
		l = _carton.position + Vector3(-0.2, 0.12, 0.17)
		r = _carton.position + Vector3(0.2, 0.12, 0.17)
	elif at < 3.6:                                  # one hand on the bracket, the other running the bolts in
		var i := 0 if at < 2.2 else 1
		var k := step_at("bracket%d" % i, at)
		var b: Vector3 = _brackets[i].position
		l = b + Vector3(-0.13, -0.05, -reach + 0.05)
		var j := clampi(int((k - 0.3) / 0.17), 0, 3)
		var turn := at * 19.0
		r = b + (_bolts[i][j] as Node3D).position + Vector3(cos(turn) * 0.02 + 0.05, sin(turn) * 0.02 - 0.05, 0.07)
		if k < 0.3:
			r = b + Vector3(0.13, -0.05, -reach + 0.05)
	elif at > 3.75 and at < 5.1:                    # walking the pole up
		l = _pole.transform * Vector3(-0.04, 1.25, 0.03)
		r = _pole.transform * Vector3(0.04, 1.55, 0.03)
	elif at >= 5.1 and at < 7.05:                   # pushing the top section up out of the clamp
		var ex := step_at("extend", at) * 3.0
		var push := _ease(clampf((ex - floorf(ex)) / 0.75, 0.0, 1.0)) if ex < 3.0 else 1.0
		l = Vector3(-0.03, 1.5, 0.03)
		r = Vector3(0.03, lerpf(1.62, 2.02, push), 0.04)
	elif at >= 7.05 and at < 8.25:                  # lifting the set on to its hooks
		l = _set.transform * Vector3(-0.15, -0.03, 0.03)
		r = _set.transform * Vector3(0.15, -0.03, 0.03)
	elif at >= 8.25 and at < 9.4:                   # pressing the cable into place
		var cb := step_at("cable", at) * 4.0
		var ci := clampi(int(cb), 0, 3)
		var c := _cable[ci] as Node3D
		r = c.position + c.basis.orthonormalized().y * float(c.get_meta("len")) * clampf(cb - ci, 0.05, 1.0) + Vector3(0.05, -0.05, 0.04)
		r.y = minf(r.y, 1.7)
		l = Vector3(-0.15, BOX_Y - 0.02, 0.13)
	elif at > 11.55 and at < 12.0:                  # the switch
		r = Vector3(0.085, BOX_Y + 0.025, 0.2)
	return [global_transform * (l as Vector3) if l != null else null, global_transform * (r as Vector3) if r != null else null]


# ------------------------------------------------------------------ once it's up
func _process(delta: float) -> void:
	_clock += delta
	# The whip leans with the wind and never quite stops moving.
	var wind := Weather.gusty_wind()
	var sway := wind * (0.05 + 0.035 * sin(_clock * 2.3) + 0.02 * sin(_clock * 5.9)) + _spring * 0.16 * sin(_clock * 17.0)
	if not _whip.is_empty():
		(_whip[0] as Node3D).rotation = Vector3(sway * 0.5, 0, -sway)
		(_whip[1] as Node3D).rotation = Vector3(sway * 0.8, 0, -sway * 1.7)
	if not on:
		return
	_spring = maxf(0.0, _spring - delta * 0.4)
	_tip_glow(1.0 if fmod(_clock, 2.4) < 1.3 else 0.12)
	if lost:
		_lamp(Color(1.0, 0.06, 0.04), 3.5 if fmod(_clock, 0.5) < 0.25 else 0.3)
	elif busy:
		_lamp(Color(1.0, 0.5, 0.12), 3.8 if sin(_clock * 41.0) + sin(_clock * 23.0) > -0.2 else 0.4)
	else:
		_lamp(Color(1.0, 0.4, 0.1), 2.0)
