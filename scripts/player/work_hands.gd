extends Node3D
## The player's own arms while they're doing a job with their hands (fitting a radio mast). Add it to the
## world, then call reach_for(camera, left, right) every frame with what each hand is on (a global point,
## or null to drop that arm out of sight).
##
## Each arm is an upper arm and a forearm in the guard's own sleeve, bent at the elbow, and a hand. If the
## thing's further off than an arm is long, the hand stops short along the same line of sight.

const PlayerModel := preload("res://scripts/world/player_model.gd")
const UPPER := 0.36
const FORE := 0.39
const SHOULDER := Vector3(0.25, -0.4, 0.08)     ## from the eyes (camera space), right side

var _arms: Array = []            ## [upper, fore, hand] per side (0 = left, 1 = right)
var _at: Array = [Vector3.ZERO, Vector3.ZERO]
var _fill: OmniLight3D
var _show: Array = [0.0, 0.0]    ## 0 = arm down out of sight, 1 = on the job


func setup(guard: int) -> void:
	var d: Dictionary = PlayerModel.DESIGNS[guard % PlayerModel.DESIGNS.size()]
	var sleeve := MK.mat(d.spec.top, "", 0.9)
	var band := MK.mat(d.accent, "", 0.5)
	var glove := MK.mat(Color(0.32, 0.25, 0.16), "", 0.85)
	var cuff := MK.mat(Color(0.2, 0.16, 0.11), "", 0.9)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var up := Node3D.new()
		var fo := Node3D.new()
		var ha := Node3D.new()
		for n in [up, fo, ha]:
			add_child(n)
		MK.cyl(up, 0.046, 0.054, UPPER, Vector3(0, 0, -UPPER * 0.5), sleeve, 10, Vector3(90, 0, 0))
		MK.cyl(up, 0.051, 0.057, 0.07, Vector3(0, 0, -UPPER * 0.45), band, 10, Vector3(90, 0, 0))
		MK.sphere(up, 0.047, Vector3(0, 0, -UPPER), sleeve, 10, 6)
		MK.cyl(fo, 0.034, 0.046, FORE * 0.86, Vector3(0, 0, -FORE * 0.43), sleeve, 10, Vector3(-90, 0, 0))
		MK.cyl(fo, 0.04, 0.036, 0.05, Vector3(0, 0, -FORE * 0.88), cuff, 10, Vector3(-90, 0, 0))
		# A work glove: a palm, four fingers curled round whatever it's holding, and a thumb.
		MK.box(ha, Vector3(0.082, 0.034, 0.085), Vector3(0, 0, -0.03), glove)
		for f in 4:
			var x := -0.031 + f * 0.0205
			MK.box(ha, Vector3(0.018, 0.021, 0.045), Vector3(x, -0.006, -0.09), glove, Vector3(-28, 0, 0))
			MK.box(ha, Vector3(0.017, 0.019, 0.034), Vector3(x, -0.03, -0.112), glove, Vector3(-75, 0, 0))
		MK.box(ha, Vector3(0.022, 0.022, 0.06), Vector3(-side * 0.05, -0.012, -0.045), glove, Vector3(-15, side * 28.0, 0))
		_arms.append([up, fo, ha])
	for m in find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# What bounces back off the wall, so your own arms aren't black shapes against the torchlight.
	_fill = MK.omni(self, Vector3.ZERO, Color(1.0, 0.93, 0.8), 0.45, 1.5)
	_fill.light_specular = 0.1
	visible = false


func reach_for(cam: Node3D, left, right) -> void:
	var delta := get_process_delta_time()
	var c := cam.global_transform
	visible = true
	_fill.global_position = c * Vector3(0.0, 0.18, -0.12)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var want = left if i == 0 else right
		var sh: Vector3 = c * Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var rest: Vector3 = c * Vector3(0.3 * side, -0.75, -0.15)
		if want != null:
			# Too far to touch: come back along the line of sight to where the arm reaches.
			var p: Vector3 = want
			var most := (UPPER + FORE) * 0.97
			if sh.distance_to(p) > most:
				for step in 12:
					p = p.lerp(c.origin, 0.12)
					if sh.distance_to(p) <= most:
						break
			if _show[i] <= 0.01:
				_at[i] = rest
			_at[i] = (_at[i] as Vector3).lerp(p, 1.0 - exp(-delta * 16.0))
			_show[i] = 1.0
		else:
			_at[i] = (_at[i] as Vector3).lerp(rest, 1.0 - exp(-delta * 9.0))
			if (_at[i] as Vector3).distance_to(rest) < 0.05:
				_show[i] = 0.0
		for n in _arms[i]:
			(n as Node3D).visible = _show[i] > 0.0
		if _show[i] > 0.0:
			_bend(i, sh, _at[i], c, side)


## Two bones from the shoulder to the hand, the elbow hanging down and out.
func _bend(i: int, sh: Vector3, hand: Vector3, c: Transform3D, side: float) -> void:
	var d := hand - sh
	var l := clampf(d.length(), 0.08, UPPER + FORE - 0.004)
	var dir := d.normalized()
	var a := (UPPER * UPPER - FORE * FORE + l * l) / (2.0 * l)
	var h := sqrt(maxf(0.0, UPPER * UPPER - a * a))
	var pole := (-c.basis.y * 0.9 + c.basis.x * side * 0.55).normalized()
	var out := (pole - dir * pole.dot(dir)).normalized()
	var el := sh + dir * a + out * h
	var up: Vector3 = c.basis.y
	var wrist := sh + dir * l
	(_arms[i][0] as Node3D).global_transform = Transform3D(Basis.looking_at(el - sh, up), sh)
	(_arms[i][1] as Node3D).global_transform = Transform3D(Basis.looking_at(wrist - el, up), el)
	(_arms[i][2] as Node3D).global_transform = Transform3D(Basis.looking_at((wrist - el).lerp(dir, 0.4), up), wrist)
