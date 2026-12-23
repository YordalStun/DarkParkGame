extends Node3D
## The edge of town round the car park: the city's towers on the skyline, rows of terraced
## houses and blocks of flats closer in, two roads with traffic that never turns in, street lights
## and trees.
##
## Every window is one instance of a single MultiMesh. Lights go on and off through the night:
## plenty lit at 23:00, fewer and fewer towards 04:00, a few early risers before dawn. A handful
## are tellies, flickering blue.
##
## Cars on the roads are simple shapes with headlights and tail lights; the near road behind the
## booth has real headlight beams that sweep past, and an engine you hear go by.

const G := -0.15
const NEAR_ROAD_Z := 48.5          ## behind the booth, where the access road meets it
const FAR_ROAD_Z := -72.0          ## behind the trees past the far fence
const CAR_SPEED := Vector2(11.0, 17.0)

var _rng := RandomNumberGenerator.new()
var _wins: MultiMesh
var _win_on: PackedByteArray        ## 1 = lit
var _win_col: PackedColorArray      ## each window's colour when lit
var _win_tv: PackedInt32Array       ## windows that are tellies (flicker)
var _win_n := 0
var _lit := 0
var _toggle_t := 0.0
var _blinkers: Array = []           ## aviation lights on the towers
var _cars: Array = []               ## {node, lane, speed, x, dir, near}
var _spawn_t := {"near": 1.0, "far": 0.5}
var _t := 0.0
var _boost := 2.4                   ## window brightness (for the glow)
var _win_mat: ShaderMaterial

var _pending: Array = []            ## [transform, colour] for windows while building


func _ready() -> void:
	_rng.seed = 1989
	_build_ground()
	_build_skyline()
	_build_terraces()
	_build_flats()
	_build_roads()
	_build_trees()
	_build_parade()
	_build_landmarks()
	_build_viaduct()
	_finish_windows()


# ------------------------------------------------------------------ building
func _build_ground() -> void:
	var grass := MK.mat(Color(0.16, 0.19, 0.13), "grass", 0.95, 2.0)
	_plane(Vector2(400, 90), Vector3(0, G - 0.03, 77), grass)          # behind the booth, beyond the near road
	_plane(Vector2(400, 60), Vector3(0, G - 0.035, -110), grass)       # past the far road
	_plane(Vector2(90, 160), Vector3(-150, G - 0.035, -20), grass)     # far west
	_plane(Vector2(90, 160), Vector3(150, G - 0.035, -20), grass)      # far east
	_plane(Vector2(70, 60), Vector3(105, G - 0.034, -20), grass)


func _plane(size: Vector2, pos: Vector3, m: Material) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = pos
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, m: Material, yaw := 0.0) -> MeshInstance3D:
	var b := MK.box(self, size, pos, m, Vector3(0, yaw, 0))
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return b


## Windows on one face of a block: `origin` is the face's bottom-left corner, `right` and `up`
## its edges (world vectors), `normal` points out of the face.
func _windows(origin: Vector3, right: Vector3, up: Vector3, normal: Vector3, cols: int, rows: int, size: Vector2, lit_bias := 0.0, first_row := 0) -> void:
	var rw := right.length()
	var uh := up.length()
	var rx := right / rw
	var uy := up / uh
	var basis := Basis(rx * size.x, uy * size.y, normal)
	for r in range(first_row, rows):
		for c in cols:
			var p := origin + rx * (rw * (c + 0.5) / cols) + uy * (uh * (r + 0.55) / rows) + normal * 0.06
			var col := _window_colour()
			if lit_bias != 0.0:
				col.a = lit_bias
			_pending.append([Transform3D(basis, p), col])


func _window_colour() -> Color:
	var k := _rng.randf()
	if k < 0.55:
		return Color(1.0, 0.72, 0.38).lerp(Color(1.0, 0.6, 0.25), _rng.randf())      # tungsten
	if k < 0.8:
		return Color(0.85, 0.92, 1.0).lerp(Color(0.75, 0.95, 0.85), _rng.randf())    # strip lights
	if k < 0.92:
		return Color(1.0, 0.85, 0.6)
	return Color(0.4, 0.5, 1.0)                                                       # telly


## The city itself: towers on the horizon beyond the far road (in the mist), with red lights on top.
func _build_skyline() -> void:
	var mats := [MK.mat(Color(0.13, 0.13, 0.15), "concrete", 0.9, 4.0), MK.mat(Color(0.1, 0.11, 0.13), "", 0.6),
		MK.mat(Color(0.16, 0.15, 0.14), "brick", 0.9, 6.0)]
	var x := -240.0
	while x < 240.0:
		var w := _rng.randf_range(14.0, 30.0)
		var d := _rng.randf_range(14.0, 24.0)
		# Taller in the middle (the centre of town is straight ahead, past the lot).
		var mid := 1.0 - clampf(absf(x) / 240.0, 0.0, 1.0)
		var h := _rng.randf_range(14.0, 30.0) + mid * mid * _rng.randf_range(15.0, 55.0)
		var z := _rng.randf_range(-250.0, -185.0)
		var m: Material = mats[_rng.randi_range(0, mats.size() - 1)]
		_box(Vector3(w, h, d), Vector3(x + w * 0.5, G + h * 0.5, z), m)
		# Windows on the face towards us, floor by floor.
		var floors := int(h / 3.4)
		var cols := int(w / 2.6)
		_windows(Vector3(x + 1.0, G + 2.0, z + d * 0.5), Vector3(w - 2.0, 0, 0), Vector3(0, h - 3.0, 0), Vector3(0, 0, 1),
			cols, floors, Vector2(1.5, 1.7), 0.0)
		if h > 48.0:
			var bl := MK.sphere(self, 0.6, Vector3(x + w * 0.5, G + h + 0.8, z), MK.emissive(Color(1.0, 0.1, 0.05), 6.0), 6, 4)
			bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_blinkers.append([bl, _rng.randf() * TAU])
			MK.cyl(self, 0.15, 0.15, 3.0, Vector3(x + w * 0.5, G + h + 1.5, z), m, 4).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		x += w + _rng.randf_range(2.0, 14.0)


## Rows of terraced houses: behind the booth across the near road, and past the far road.
func _build_terraces() -> void:
	var brick := MK.mat(Color(0.36, 0.22, 0.17), "brick", 0.9, 1.15)
	var roof := MK.mat(Color(0.14, 0.13, 0.13), "", 0.8)
	var door := MK.mat(Color(0.18, 0.1, 0.08), "", 0.6)
	# Behind the booth, facing the road (and the lot): z = NEAR_ROAD_Z + 12.
	for row in [[NEAR_ROAD_Z + 13.0, 1.0, -120.0, 120.0], [FAR_ROAD_Z - 14.0, -1.0, -150.0, 150.0]]:
		var zf: float = row[0]
		var face: float = row[1]   # +1: the front faces -z (towards the lot); -1: faces +z
		var x: float = row[2]
		while x < row[3]:
			if face < 0.0 and x > PARADE_X.x - 8.0 and x < PARADE_X.y:   # the shops go here
				x = PARADE_X.y + 6.0
				continue
			var n := _rng.randi_range(4, 7)          # houses in this terrace
			var hw := 5.2
			var w := n * hw
			var h := _rng.randf_range(6.0, 7.2)
			var d := 8.0
			var cz := zf + face * d * 0.5
			_box(Vector3(w, h, d), Vector3(x + w * 0.5, G + h * 0.5, cz), brick)
			# A pitched roof (a long wedge) and chimneys.
			var r := MK.taper(self, Vector3(w, 2.6, d + 0.6), 0.02, 0.0, Vector3(x + w * 0.5, G + h + 1.3, cz), roof)
			r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in n:
				if i % 2 == 0:
					_box(Vector3(0.6, 1.4, 0.9), Vector3(x + hw * (i + 1), G + h + 2.0, cz), brick)
				# Each house: a door and three windows on the front (two up, one down).
				var fx := x + hw * i
				var front := zf - 0.0 * face
				_box(Vector3(1.0, 2.0, 0.1), Vector3(fx + 1.2, G + 1.0, front - face * 0.02), door)
				if _rng.randf() < 0.4:   # a porch light over the door
					var pl := MK.box(self, Vector3(0.18, 0.22, 0.12), Vector3(fx + 1.2, G + 2.35, front - face * 0.1), MK.emissive(Color(1.0, 0.8, 0.45), 5.0))
					pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for wdw in [[3.2, 1.6], [1.4, 4.5], [3.6, 4.5]]:
					var c := _window_colour()
					var p := Vector3(fx + wdw[0], G + wdw[1], front - face * 0.07)
					var bs := Basis(Vector3(1.3, 0, 0), Vector3(0, 1.3, 0), Vector3(0, 0, -face))
					_pending.append([Transform3D(bs, p), c])
			x += w + _rng.randf_range(6.0, 16.0)


## Blocks of flats: past the shop to the east, and beyond the hospital to the west.
func _build_flats() -> void:
	var conc := MK.mat(Color(0.34, 0.33, 0.31), "concrete", 0.9, 3.0)
	var stripe := MK.mat(Color(0.22, 0.22, 0.24), "", 0.8)
	var blocks := [
		[Vector3(62.0, 0, -6.0), -90.0, 34.0, 12.0, 9],
		[Vector3(66.0, 0, -42.0), -90.0, 40.0, 12.0, 12],
		[Vector3(-118.0, 0, -36.0), 90.0, 44.0, 12.0, 14],
		[Vector3(-108.0, 0, 24.0), 90.0, 30.0, 12.0, 6],
		[Vector3(58.0, 0, 30.0), -120.0, 26.0, 11.0, 5],
	]
	for b in blocks:
		var c: Vector3 = b[0]
		var yaw: float = b[1]          # which way the front (+z) faces: -90 = towards -x (the lot), 90 = +x
		var w: float = b[2]
		var d: float = b[3]
		var floors: int = b[4]
		var h := floors * 2.9 + 1.0
		var node := Node3D.new()
		node.position = Vector3(c.x, G, c.z)
		node.rotation_degrees.y = yaw
		add_child(node)
		var bx := MK.box(node, Vector3(w, h, d), Vector3(0, h * 0.5, 0), conc)
		bx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for f in floors:
			MK.box(node, Vector3(w + 0.2, 0.25, d + 0.2), Vector3(0, 1.0 + f * 2.9, 0), stripe).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A lit stairwell running up one end.
		var sw := MK.box(node, Vector3(1.2, h - 1.0, 0.1), Vector3(-w * 0.5 + 2.5, h * 0.5, d * 0.5 + 0.06), MK.emissive(Color(0.75, 0.9, 0.8), 1.2))
		sw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf := node.global_transform if node.is_inside_tree() else Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), node.position)
		var o := xf * Vector3(-w * 0.5 + 4.0, 1.4, d * 0.5)
		var r := xf.basis * Vector3(w - 5.0, 0, 0)
		var u := Vector3(0, floors * 2.9 - 0.6, 0)
		var n := xf.basis * Vector3(0, 0, 1)
		_windows(o, r, u, n, int((w - 5.0) / 3.0), floors, Vector2(1.6, 1.4))


## The near road (behind the booth) and the far one (beyond the trees), with street lights.
func _build_roads() -> void:
	var road := MK.mat(Color(0.12, 0.12, 0.13), "asphalt", 0.5, 4.5)
	var paint := MK.mat(Color(0.75, 0.73, 0.65), "", 0.6)
	var pole := MK.mat(Color(0.1, 0.1, 0.1), "", 0.8)
	var glow := load("res://shaders/glow_sprite.gdshader")
	Ambulance.lane(self, road)
	for z in [NEAR_ROAD_Z, FAR_ROAD_Z]:
		_plane(Vector2(420, 8.0), Vector3(0, G - 0.012, z), road)
		var x := -200.0
		while x < 200.0:   # dashed centre line
			_box(Vector3(3.0, 0.01, 0.15), Vector3(x, G - 0.003, z), paint)
			x += 9.0
		# Street lights along the far side (the near road's are the bright, real ones).
		var lx := -150.0 + _rng.randf_range(0, 10)
		while lx < 150.0:
			var side := -4.6 if z == NEAR_ROAD_Z else 4.6
			var p := Vector3(lx, G, z + side)
			MK.cyl(self, 0.08, 0.11, 7.0, p + Vector3(0, 3.5, 0), pole, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_box(Vector3(0.5, 0.18, 1.4), p + Vector3(0, 7.0, -side * 0.15), pole)
			var hm := ShaderMaterial.new()
			hm.shader = glow
			hm.set_shader_parameter("color", Color(1.0, 0.55, 0.2))
			hm.set_shader_parameter("intensity", 0.8 if z == NEAR_ROAD_Z else 0.5)
			var q := MK.quad(self, Vector2(2.4, 2.4), p + Vector3(0, 6.85, -side * 0.15), hm)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if z == NEAR_ROAD_Z and absf(lx) < 40.0:
				var l := OmniLight3D.new()
				l.position = p + Vector3(0, 6.6, -side * 0.2)
				l.light_color = Color(1.0, 0.6, 0.28)
				l.light_energy = 2.6
				l.omni_range = 16.0
				l.shadow_enabled = false
				add_child(l)
			lx += _rng.randf_range(24.0, 30.0)


func _build_trees() -> void:
	var tb := preload("res://scripts/world/tree_builder.gd")
	var spots: Array = []
	# Along the near road, both sides, and in the front gardens.
	var x := -90.0
	while x < 90.0:
		if absf(x + 4.95) > 6.0:   # (not across the access road)
			spots.append(Vector3(x + _rng.randf_range(-2, 2), 0, NEAR_ROAD_Z - 6.5 - _rng.randf_range(0, 3)))
		spots.append(Vector3(x + _rng.randf_range(-2, 2), 0, NEAR_ROAD_Z + 7.0 + _rng.randf_range(0, 2)))
		x += _rng.randf_range(9.0, 16.0)
	# Clumps round the flats and on the far verges.
	for i in 26:
		var side := 1.0 if i % 2 == 0 else -1.0
		spots.append(Vector3(side * _rng.randf_range(48.0, 95.0), 0, _rng.randf_range(-60.0, 40.0)))
	for i in 14:
		spots.append(Vector3(_rng.randf_range(-120.0, 120.0), 0, FAR_ROAD_Z + 7.0 + _rng.randf_range(0, 4)))
	for p in spots:
		var kind := "pine" if _rng.randf() < 0.35 else "oak"
		var t := tb.make(kind, _rng.randi_range(0, 3), _rng.randf_range(6.0, 11.0))
		t.position = Vector3(p.x, G, p.z)
		t.rotation.y = _rng.randf_range(0, TAU)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)


func _finish_windows() -> void:
	_win_n = _pending.size()
	_wins = MultiMesh.new()
	_wins.transform_format = MultiMesh.TRANSFORM_3D
	_wins.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_wins.mesh = q
	_wins.instance_count = _win_n
	_win_on.resize(_win_n)
	_win_col.resize(_win_n)
	for i in _win_n:
		var it: Array = _pending[i]
		_wins.set_instance_transform(i, it[0])
		var c: Color = it[1]
		_win_col[i] = Color(c.r, c.g, c.b)
		if c.b > c.r:
			if c.r < 0.5:
				_win_tv.append(i)
		_win_on[i] = 0
		_wins.set_instance_color(i, _off())
	_pending.clear()
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Windows"
	mmi.multimesh = _wins
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_win_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float boost = 2.4;
void fragment() {
	vec2 d = abs(UV - 0.5);
	// A frame and a cross-bar, and curtains drawn on some (a soft edge at the sides).
	float frame = step(0.44, max(d.x, d.y)) + step(d.x, 0.025);
	float curtain = smoothstep(0.5, 0.2, d.x) * 0.35 + 0.65;
	vec3 c = COLOR.rgb;
	ALBEDO = mix(c * boost * curtain, c * 0.15, clamp(frame, 0.0, 1.0));
}
"""
	_win_mat.shader = sh
	_win_mat.set_shader_parameter("boost", _boost)
	mmi.material_override = _win_mat
	add_child(mmi)
	# Start with about the right number lit for the time.
	var want := int(_target() * _win_n)
	for i in want:
		_switch(_rng.randi_range(0, _win_n - 1), true)


func _off() -> Color:
	return Color(0.02, 0.022, 0.03)


## The share of windows lit at this time of night.
func _target() -> float:
	var h := NightClock.hours_f()
	if h < 12.0:
		h += 24.0      # 23:00 -> 23, 03:00 -> 27
	var k: float
	if h < 23.0:
		k = 0.5
	elif h < 24.5:
		k = lerpf(0.42, 0.24, (h - 23.0) / 1.5)
	elif h < 28.0:
		k = lerpf(0.24, 0.06, (h - 24.5) / 3.5)
	elif h < 29.5:
		k = lerpf(0.06, 0.14, (h - 28.0) / 1.5)   # early risers, 04:00 to 05:30
	else:
		k = lerpf(0.14, 0.22, clampf((h - 29.5) / 1.5, 0.0, 1.0))
	return k


func _switch(i: int, on: bool) -> void:
	if (_win_on[i] == 1) == on:
		return
	_win_on[i] = 1 if on else 0
	_lit += 1 if on else -1
	_wins.set_instance_color(i, _win_col[i] if on else _off())


# ------------------------------------------------------------------ running
## Testing: a few cars on their way past right now.
func test_traffic() -> void:
	_spawn(true, -40.0, 1.0)
	_spawn(true, 46.0, -1.0)
	_spawn(false, -60.0, 1.0)
	_spawn(false, 20.0, -1.0)


func _process(delta: float) -> void:
	_t += delta
	# Lights going on and off: drift towards the target, and now and then someone gets up or goes to bed.
	_toggle_t -= delta
	# A jump in the clock (a test, a skipped wait): catch up quickly, many windows a frame.
	var gap := int(_target() * _win_n) - _lit
	if absi(gap) > _win_n / 12:
		for k in 40:
			var j := _rng.randi_range(0, _win_n - 1)
			_switch(j, gap > 0)
	if _toggle_t <= 0.0 and _win_n > 0:
		_toggle_t = _rng.randf_range(0.15, 0.5)
		var want := int(_target() * _win_n)
		var i := _rng.randi_range(0, _win_n - 1)
		if _lit > want:
			for k in 12:
				if _win_on[i] == 1:
					_switch(i, false)
					break
				i = _rng.randi_range(0, _win_n - 1)
		elif _lit < want:
			for k in 12:
				if _win_on[i] == 0:
					_switch(i, true)
					break
				i = _rng.randi_range(0, _win_n - 1)
		elif _rng.randf() < 0.5:
			_switch(i, _win_on[i] == 0)
	# Tellies flicker.
	for i in _win_tv:
		if _win_on[i] == 1:
			var f := 0.55 + 0.45 * sin(_t * 7.0 + i) * sin(_t * 2.3 + i * 0.7)
			_wins.set_instance_color(i, Color(0.35, 0.45, 1.0) * (0.6 + 0.5 * f))
	# The red lights on the towers.
	for b in _blinkers:
		var on := fmod(_t + float(b[1]), 1.6) < 0.25
		(b[0] as Node3D).visible = on
	_ambulance_frame(delta)
	_traffic(delta)
	_shops_frame(delta)
	_train_frame(delta)
	_walkers_frame(delta)


# ------------------------------------------------------------------ traffic
## How often a car comes along: busy at 23:00, a trickle at 03:00, picking up from 05:30.
func _gap() -> float:
	var h := NightClock.hours_f()
	if h < 12.0:
		h += 24.0
	var busy: float
	if h < 25.0:
		busy = lerpf(1.0, 0.45, clampf((h - 23.0) / 2.0, 0.0, 1.0))
	elif h < 28.5:
		busy = lerpf(0.45, 0.15, (h - 25.0) / 3.5)
	else:
		busy = lerpf(0.15, 0.7, clampf((h - 28.5) / 2.5, 0.0, 1.0))
	return _rng.randf_range(3.0, 9.0) / maxf(busy, 0.05)


func _traffic(delta: float) -> void:
	for road in ["near", "far"]:
		_spawn_t[road] -= delta
		if _spawn_t[road] <= 0.0:
			_spawn_t[road] = _gap() * (1.0 if road == "near" else 0.6)
			_spawn(road == "near")
	for c in _cars.duplicate():
		var n: Node3D = c.node
		# An ambulance behind (or coming at) them: over to the kerb, and slow right down.
		var over: bool = is_instance_valid(_ambulance) and not c.near and _ambulance.bearing_down(n.position.x)
		c.over = move_toward(c.over, 1.0 if over else 0.0, delta * 0.8)
		n.position.z = c.z + c.dir * 1.0 * smoothstep(0.0, 1.0, c.over)
		var v: float = c.speed * (1.0 - 0.8 * c.over)
		n.position.x += c.dir * v * delta
		for w in n.get_meta("wheels", []):
			(w as Node3D).rotation.x += v * delta / 0.32
		if absf(n.position.x) > 210.0:
			n.queue_free()
			_cars.erase(c)


func _spawn(near: bool, at_x := NAN, dir := 0.0) -> void:
	if dir == 0.0:
		dir = 1.0 if _rng.randf() < 0.5 else -1.0
	var z := (NEAR_ROAD_Z if near else FAR_ROAD_Z) + (1.8 if dir > 0 else -1.8)
	var h := NightClock.hours_f()
	var bus := _rng.randf() < 0.1 and (h > 22.5 or h < 5.5)
	var car := _make_bus() if bus else _make_car(near)
	car.position = Vector3(-205.0 * dir if is_nan(at_x) else at_x, G, z)
	car.rotation.y = PI * 0.5 if dir > 0 else -PI * 0.5
	add_child(car)
	_cars.append({"node": car, "dir": dir, "near": near, "z": z, "over": 0.0, "speed": _rng.randf_range(CAR_SPEED.x, CAR_SPEED.y) * (0.75 if bus else 1.0)})


# ------------------------------------------------------------------ ambulances
const Ambulance := preload("res://scripts/world/ambulance.gd")
var _ambulance: Node3D
var _amb_wait := 0.0


## Once or twice a night: blue lights along the far road, and in to A&E.
func _ambulance_frame(delta: float) -> void:
	if is_instance_valid(_ambulance):
		return
	if _amb_wait <= 0.0:
		_amb_wait = _rng.randf_range(150.0, 420.0)
	_amb_wait -= delta
	if _amb_wait <= 0.0:
		send_ambulance()


func send_ambulance(at := 0.0) -> void:
	if is_instance_valid(_ambulance):
		return
	_ambulance = Ambulance.new()
	add_child(_ambulance)
	_ambulance.setup(_rng.randf_range(90.0, 160.0), at)


## A plain car shape facing +Z, with headlights and tail lights. Near-road cars get real beams
## and an engine you hear go past.
func _make_car(near: bool) -> Node3D:
	var n := Node3D.new()
	n.name = "PassingCar"
	var paints := [Color(0.5, 0.06, 0.05), Color(0.12, 0.14, 0.2), Color(0.6, 0.6, 0.58), Color(0.15, 0.2, 0.12), Color(0.55, 0.5, 0.38), Color(0.08, 0.08, 0.08)]
	var body := MK.mat(paints[_rng.randi_range(0, paints.size() - 1)], "", 0.35, 1.0, 0.4)
	var glass := MK.mat(Color(0.05, 0.06, 0.08), "", 0.1)
	var tyre := MK.mat(Color(0.03, 0.03, 0.03), "", 0.9)
	var van := _rng.randf() < 0.15
	var L := 4.6 if van else 4.2
	var hgt := 1.9 if van else 0.62
	var trim := MK.mat(Color(0.04, 0.04, 0.045), "", 0.7)
	var chrome := MK.mat(Color(0.7, 0.7, 0.72), "metal", 0.3, 1.0, 0.8)
	# Body: a lower box with a slight wedge to the bonnet, bumpers front and back.
	MK.box(n, Vector3(1.7, hgt, L), Vector3(0, 0.33 + hgt * 0.5, 0), body)
	if not van:
		MK.taper(n, Vector3(1.3, 0.18, 1.66), 1.1, 0.0, Vector3(0, 0.33 + hgt + 0.0, L * 0.5 - 0.65), body, Vector3(0, 90, 0), 1.62)
		# The cabin: a sloped glasshouse (narrower on top), with the roof painted.
		var cab_l := 2.1 if _rng.randf() < 0.6 else 2.5
		MK.taper(n, Vector3(cab_l, 0.52, 1.56), cab_l - 0.9, -0.12, Vector3(0, 0.33 + hgt + 0.26, -0.25), glass, Vector3(0, 90, 0), 1.3)
		MK.box(n, Vector3(1.28, 0.04, cab_l - 0.95), Vector3(0, 0.33 + hgt + 0.53, -0.25 - 0.06), body)
	else:
		MK.box(n, Vector3(1.72, 0.5, 0.06), Vector3(0, 1.75, L * 0.5 - 0.02), glass)
	for sz in [-1.0, 1.0]:
		MK.box(n, Vector3(1.74, 0.14, 0.12), Vector3(0, 0.38, sz * (L * 0.5 + 0.04)), trim)
	MK.box(n, Vector3(0.5, 0.12, 0.02), Vector3(0, 0.52, L * 0.5 + 0.06), MK.emissive(Color(0.95, 0.95, 0.9), 0.3, Color(0.9, 0.9, 0.85)))
	MK.box(n, Vector3(0.5, 0.12, 0.02), Vector3(0, 0.52, -L * 0.5 - 0.06), MK.emissive(Color(0.95, 0.8, 0.2), 0.3, Color(0.95, 0.8, 0.2)))
	# Wheels that turn (a hubcap so you can see them go round).
	var wheels := []
	for sx in [-0.82, 0.82]:
		for sz in [-1.3, 1.3]:
			var wh := Node3D.new()
			wh.position = Vector3(sx, 0.32, sz * (L / 4.2))
			n.add_child(wh)
			MK.cyl(wh, 0.32, 0.32, 0.2, Vector3.ZERO, tyre, 10, Vector3(0, 0, 90))
			MK.box(wh, Vector3(0.21, 0.3, 0.06), Vector3(0, 0, 0), chrome)
			wheels.append(wh)
	n.set_meta("wheels", wheels)
	var head := MK.emissive(Color(1.0, 0.95, 0.8), 8.0)
	var tail := MK.emissive(Color(1.0, 0.08, 0.04), 5.0)
	for sx in [-0.6, 0.6]:
		MK.box(n, Vector3(0.32, 0.16, 0.05), Vector3(sx, 0.72, L * 0.5 + 0.01), head)
		MK.box(n, Vector3(0.3, 0.14, 0.05), Vector3(sx, 0.75, -L * 0.5 - 0.01), tail)
	_no_shadows(n)
	if near:
		var beam := SpotLight3D.new()
		beam.position = Vector3(0, 0.75, L * 0.5 + 0.2)
		beam.rotation_degrees = Vector3(-6, 180, 0)
		beam.spot_range = 34.0
		beam.spot_angle = 26.0
		beam.light_energy = 5.0
		beam.light_color = Color(1.0, 0.92, 0.75)
		beam.shadow_enabled = false
		n.add_child(beam)
		var red := OmniLight3D.new()
		red.position = Vector3(0, 0.75, -L * 0.5 - 0.4)
		red.light_color = Color(1.0, 0.1, 0.05)
		red.light_energy = 0.8
		red.omni_range = 4.0
		n.add_child(red)
		var snd := AudioStreamPlayer3D.new()
		var st := load("res://assets/audio/road_car.ogg") as AudioStreamOggVorbis
		if st:
			st = st.duplicate()
			st.loop = true
			snd.stream = st
			snd.pitch_scale = _rng.randf_range(0.85, 1.15) * (0.85 if van else 1.0)
			snd.volume_db = -9.0
			snd.unit_size = 6.0
			snd.max_distance = 90.0
			snd.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
			snd.bus = "Outside" if AudioServer.get_bus_index("Outside") >= 0 else "Master"
			snd.autoplay = true
			n.add_child(snd)
	return n



func _no_shadows(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_no_shadows(c)


## A night bus: a red double-decker, lit inside on both decks, its route on the front.
func _make_bus() -> Node3D:
	var n := Node3D.new()
	n.name = "NightBus"
	var red := MK.mat(Color(0.62, 0.06, 0.05), "", 0.4, 1.0, 0.3)
	var cream := MK.mat(Color(0.85, 0.8, 0.65), "", 0.6)
	var tyre := MK.mat(Color(0.03, 0.03, 0.03), "", 0.9)
	var lit := MK.emissive(Color(1.0, 0.92, 0.72), 2.2, Color(0.9, 0.85, 0.7))
	var L := 9.6
	MK.box(n, Vector3(2.45, 4.0, L), Vector3(0, 2.35, 0), red)
	MK.box(n, Vector3(2.47, 0.2, L + 0.02), Vector3(0, 2.45, 0), cream)          # the band between the decks
	for deck in [1.75, 3.45]:                                                    # windows, both sides, lit
		for sx in [-1.24, 1.24]:
			MK.box(n, Vector3(0.02, 0.85, L - 1.4), Vector3(sx, deck, -0.2), lit)
	MK.box(n, Vector3(2.0, 0.85, 0.02), Vector3(0, 3.45, L * 0.5 + 0.01), lit)   # upstairs front
	MK.box(n, Vector3(1.4, 1.1, 0.02), Vector3(-0.4, 1.75, L * 0.5 + 0.01), MK.mat(Color(0.05, 0.06, 0.08), "", 0.1))
	var head := MK.emissive(Color(1.0, 0.95, 0.8), 8.0)
	var tail := MK.emissive(Color(1.0, 0.08, 0.04), 5.0)
	for sx in [-0.95, 0.95]:
		MK.box(n, Vector3(0.28, 0.2, 0.05), Vector3(sx, 0.8, L * 0.5 + 0.02), head)
		MK.box(n, Vector3(0.22, 0.3, 0.05), Vector3(sx, 0.9, -L * 0.5 - 0.02), tail)
	var blind := Label3D.new()
	blind.text = "N29  TOWN CENTRE"
	blind.font_size = 48
	blind.pixel_size = 0.008
	blind.modulate = Color(1.0, 0.75, 0.2)
	blind.shaded = false
	blind.position = Vector3(0, 4.05, L * 0.5 + 0.03)
	n.add_child(blind)
	var wheels := []
	for sx in [-1.1, 1.1]:
		for sz in [-3.3, 3.0]:
			var wh := Node3D.new()
			wh.position = Vector3(sx, 0.5, sz)
			n.add_child(wh)
			MK.cyl(wh, 0.5, 0.5, 0.3, Vector3.ZERO, tyre, 10, Vector3(0, 0, 90))
			MK.box(wh, Vector3(0.31, 0.45, 0.08), Vector3.ZERO, MK.mat(Color(0.6, 0.6, 0.6), "metal", 0.4, 1.0, 0.6))
			wheels.append(wh)
	n.set_meta("wheels", wheels)
	_no_shadows(n)
	var glow := OmniLight3D.new()   # light spilling out of the windows onto the road
	glow.position = Vector3(0, 2.0, 0)
	glow.light_color = Color(1.0, 0.9, 0.7)
	glow.light_energy = 0.8
	glow.omni_range = 7.0
	n.add_child(glow)
	return n


# ------------------------------------------------------------------ the shops across the far road
const PARADE_X := Vector2(-34.0, 30.0)
## name, sign colour, window light, open until (hour, 24h+; 0 = shut all night)
const SHOPS := [
	["FRYER TUCK'S", Color(1.0, 0.85, 0.3), Color(1.0, 0.92, 0.7), 25.0],
	["VIDEO CITY", Color(0.3, 0.6, 1.0), Color(0.75, 0.85, 1.0), 24.5],
	["BOOKMAKERS", Color(0.2, 0.8, 0.3), Color(0, 0, 0), 0.0],
	["LAUNDERETTE", Color(0.9, 0.95, 1.0), Color(0.85, 0.95, 1.0), 31.0],
	["TAJ MAHAL", Color(1.0, 0.35, 0.6), Color(1.0, 0.7, 0.5), 25.5],
	["OFF LICENCE", Color(1.0, 0.25, 0.2), Color(1.0, 0.85, 0.6), 27.0],
	["DOREEN'S", Color(0.9, 0.7, 0.9), Color(0, 0, 0), 0.0],
	["NEWS  &  FOOD", Color(1.0, 0.95, 0.5), Color(1.0, 0.95, 0.85), 30.0],
]
var _shops: Array = []        ## {win: material, sign: Label3D, until, light, flick}
var _shop_t := 0.0


func _build_parade() -> void:
	var brick := MK.mat(Color(0.33, 0.24, 0.2), "brick", 0.9, 1.15)
	var fascia := MK.mat(Color(0.06, 0.06, 0.07), "", 0.5)
	var shutter := MK.mat(Color(0.42, 0.43, 0.45), "metal", 0.6, 3.0, 0.4)
	var front_z := FAR_ROAD_Z - 12.0          # facing the road (and the lot), +z
	var w := (PARADE_X.y - PARADE_X.x) / SHOPS.size()
	var h := 7.0
	_box(Vector3(PARADE_X.y - PARADE_X.x, h, 10.0), Vector3((PARADE_X.x + PARADE_X.y) * 0.5, G + h * 0.5, front_z - 5.0), brick)
	_box(Vector3(PARADE_X.y - PARADE_X.x + 0.4, 0.5, 0.5), Vector3((PARADE_X.x + PARADE_X.y) * 0.5, G + h + 0.2, front_z - 0.1), brick)
	_plane(Vector2(PARADE_X.y - PARADE_X.x + 6.0, 5.0), Vector3((PARADE_X.x + PARADE_X.y) * 0.5, G - 0.008, front_z + 2.5), MK.mat(Color(0.3, 0.3, 0.3), "concrete", 0.7, 6.0))
	# Street lamps along the parade's pavement light up the shop fronts and the flats above.
	for k in 4:
		var lx := PARADE_X.x + (PARADE_X.y - PARADE_X.x) * (k + 0.5) / 4.0
		var wash := OmniLight3D.new()
		wash.position = Vector3(lx, G + 5.2, front_z + 3.5)
		wash.light_color = Color(1.0, 0.62, 0.3)
		wash.light_energy = 1.1
		wash.omni_range = 14.0
		wash.omni_attenuation = 1.4
		add_child(wash)
		_box(Vector3(0.12, 5.4, 0.12), Vector3(lx, G + 2.7, front_z + 4.2), fascia)
		_box(Vector3(0.5, 0.12, 0.25), Vector3(lx, G + 5.35, front_z + 3.8), fascia)
		var bulb := MK.emissive(Color(1.0, 0.65, 0.3), 3.0, Color(1.0, 0.6, 0.3))
		_box(Vector3(0.35, 0.06, 0.18), Vector3(lx, G + 5.27, front_z + 3.75), bulb)
	for i in SHOPS.size():
		var sh: Array = SHOPS[i]
		var cx := PARADE_X.x + w * (i + 0.5)
		# The fascia board and its sign.
		_box(Vector3(w - 0.3, 0.8, 0.25), Vector3(cx, G + 3.4, front_z + 0.12), fascia)
		var sign := Label3D.new()
		sign.text = sh[0]
		sign.font_size = 72
		sign.pixel_size = 0.0105
		sign.outline_size = 0
		sign.modulate = sh[1] * (1.6 if float(sh[3]) > 0.0 else 0.35)
		sign.shaded = false
		sign.position = Vector3(cx, G + 3.42, front_z + 0.26)
		add_child(sign)
		# The window: lit and open, or a roller shutter down.
		var win_mat := MK.emissive(sh[2], 0.75, sh[2] * 0.45)
		var open_m: bool = float(sh[3]) > 0.0
		var ww := w - 1.8
		var wx0 := cx - 0.5
		_box(Vector3(ww, 2.3, 0.05), Vector3(wx0, G + 1.65, front_z + 0.03), win_mat if open_m else shutter)
		_box(Vector3(1.0, 2.3, 0.05), Vector3(cx + w * 0.5 - 0.9, G + 1.65, front_z + 0.03), win_mat if open_m else shutter)
		if open_m:
			# Frames, a transom bar, a counter and shelves seen against the light inside.
			for fx in [-ww * 0.5, -ww * 0.17, ww * 0.17, ww * 0.5]:
				_box(Vector3(0.07, 2.3, 0.04), Vector3(wx0 + fx, G + 1.65, front_z + 0.07), fascia)
			_box(Vector3(ww, 0.07, 0.04), Vector3(wx0, G + 2.25, front_z + 0.07), fascia)
			_box(Vector3(ww, 0.5, 0.03), Vector3(wx0, G + 0.75, front_z + 0.06), fascia)
			var shelf := MK.mat(Color(0.05, 0.05, 0.05), "", 0.8)
			for k in 3:
				var bx := wx0 - ww * 0.33 + ww * 0.33 * k
				_box(Vector3(ww * 0.22, 0.05, 0.02), Vector3(bx, G + 1.45 + 0.35 * (k % 2), front_z + 0.055), shelf)
				_box(Vector3(0.12 + 0.05 * k, 0.22, 0.02), Vector3(bx - 0.15, G + 1.6 + 0.35 * (k % 2), front_z + 0.055), shelf)
			# Door frame and its handle.
			_box(Vector3(0.07, 2.3, 0.04), Vector3(cx + w * 0.5 - 1.4, G + 1.65, front_z + 0.07), fascia)
			_box(Vector3(0.07, 2.3, 0.04), Vector3(cx + w * 0.5 - 0.4, G + 1.65, front_z + 0.07), fascia)
			_box(Vector3(0.04, 0.3, 0.04), Vector3(cx + w * 0.5 - 1.25, G + 1.4, front_z + 0.09), fascia)
		# A striped awning over every other shop.
		if i % 3 == 1:
			var aw := MK.mat(sh[1] * 0.45, "", 0.9)
			var a := _box(Vector3(w - 0.4, 0.06, 1.3), Vector3(cx, G + 2.95, front_z + 0.65), aw)
			a.rotation.x = deg_to_rad(18.0)
		var light: OmniLight3D = null
		if open_m and i % 2 == 0:   # light spilling on the pavement (a few, so it stays cheap)
			light = OmniLight3D.new()
			light.position = Vector3(cx, G + 1.6, front_z + 1.6)
			light.light_color = sh[2]
			light.light_energy = 1.4
			light.omni_range = 7.0
			add_child(light)
		# Flats above: two windows each (part of the town's windows, going on and off).
		for wx in [-w * 0.25, w * 0.25]:
			_pending.append([Transform3D(Basis(Vector3(1.4, 0, 0), Vector3(0, 1.3, 0), Vector3(0, 0, 1)), Vector3(cx + wx, G + 5.4, front_z + 0.06)), _window_colour()])
		_shops.append({"win": win_mat, "sign": sign, "until": float(sh[3]), "light": light, "col": sh[1] * 1.6, "flick": i == 5})


## Shops shut through the night (the window goes dark, the sign goes off). One neon sign stutters.
func _shops_frame(delta: float) -> void:
	_shop_t -= delta
	var h := NightClock.hours_f()
	if h < 12.0:
		h += 24.0
	for s in _shops:
		var open_now: bool = float(s.until) > 0.0 and h < float(s.until)
		if s.flick and open_now:
			var bad := fmod(_t * 3.7, 5.0) < 0.35 and sin(_t * 41.0) > 0.0
			(s.sign as Label3D).modulate = s.col * (0.25 if bad else 1.0)
		if _shop_t > 0.0:
			continue
		if float(s.until) > 0.0:
			(s.win as StandardMaterial3D).emission_energy_multiplier = 0.75 if open_now else 0.0
			(s.win as StandardMaterial3D).albedo_color = Color.BLACK if open_now else Color(0.08, 0.08, 0.09)
			(s.sign as Label3D).visible = open_now
			if s.light:
				(s.light as OmniLight3D).visible = open_now
	if _shop_t <= 0.0:
		_shop_t = 2.0


# ------------------------------------------------------------------ landmarks on the skyline
func _build_landmarks() -> void:
	# The glow of the town on the low cloud, behind the towers.
	var glow := load("res://shaders/glow_sprite.gdshader")
	for gx in [-120.0, 0.0, 120.0]:
		var hm := ShaderMaterial.new()
		hm.shader = glow
		hm.set_shader_parameter("color", Color(1.0, 0.5, 0.22))
		hm.set_shader_parameter("intensity", 0.22)
		var q := MK.quad(self, Vector2(260, 90), Vector3(gx, G + 20.0, -300.0), hm)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A tower crane on a building site, with a red light at the tip of its jib.
	var steel := MK.mat(Color(0.5, 0.42, 0.12), "", 0.7)
	var cx := 70.0
	var cz := -210.0
	_box(Vector3(2.0, 72.0, 2.0), Vector3(cx, G + 36.0, cz), steel)
	var jib := _box(Vector3(58.0, 1.6, 1.6), Vector3(cx - 12.0, G + 72.5, cz), steel)
	jib.rotation_degrees.y = 18.0
	_box(Vector3(4.0, 3.0, 3.0), Vector3(cx + 2.0, G + 70.0, cz), MK.mat(Color(0.25, 0.25, 0.27), "", 0.7))
	var tip := Vector3(cx - 12.0, G + 73.6, cz) + Vector3(-29.0, 0, 0).rotated(Vector3.UP, deg_to_rad(18.0))
	var bl := MK.sphere(self, 0.7, tip, MK.emissive(Color(1.0, 0.1, 0.05), 6.0), 6, 4)
	bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blinkers.append([bl, 0.7])
	var top := MK.sphere(self, 0.7, Vector3(cx, G + 75.0, cz), MK.emissive(Color(1.0, 0.1, 0.05), 6.0), 6, 4)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blinkers.append([top, 1.1])
	# A church spire, floodlit, off to the left.
	var stone := MK.mat(Color(0.55, 0.5, 0.42), "concrete", 0.9, 2.0)
	var sx := -95.0
	var sz := -175.0
	_box(Vector3(7.0, 24.0, 7.0), Vector3(sx, G + 12.0, sz), stone)
	var sp := MK.taper(self, Vector3(7.0, 22.0, 7.0), 0.3, 0.0, Vector3(sx, G + 35.0, sz), stone, Vector3.ZERO, 0.3)
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fl := SpotLight3D.new()
	fl.position = Vector3(sx, G + 1.0, sz + 14.0)
	fl.rotation_degrees = Vector3(62, 0, 0)
	fl.light_color = Color(1.0, 0.85, 0.6)
	fl.light_energy = 9.0
	fl.spot_range = 60.0
	fl.spot_angle = 20.0
	add_child(fl)
	var clock := MK.cyl(self, 1.4, 1.4, 0.2, Vector3(sx, G + 19.0, sz + 3.6), MK.emissive(Color(1.0, 0.95, 0.8), 1.5), 16, Vector3(90, 0, 0))
	clock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ------------------------------------------------------------------ the railway
const VIADUCT_Z := -150.0
const VIADUCT_H := 16.0
var _train: Node3D
var _train_x := 0.0
var _train_dir := 1.0
var _train_wait := 25.0


func _build_viaduct() -> void:
	var brick := MK.mat(Color(0.3, 0.2, 0.16), "brick", 0.9, 4.0)
	_box(Vector3(560.0, 1.6, 7.0), Vector3(0, G + VIADUCT_H - 0.8, VIADUCT_Z), brick)
	var x := -276.0
	while x < 280.0:   # the piers (the arches between them are the gaps)
		_box(Vector3(3.0, VIADUCT_H - 1.6, 7.0), Vector3(x, G + (VIADUCT_H - 1.6) * 0.5, VIADUCT_Z), brick)
		x += 16.0
	_box(Vector3(560.0, 0.8, 0.3), Vector3(0, G + VIADUCT_H + 0.4, VIADUCT_Z + 3.4), brick)


func _make_train() -> Node3D:
	var n := Node3D.new()
	n.name = "Train"
	var body := MK.mat(Color(0.2, 0.22, 0.28), "", 0.5, 1.0, 0.3)
	var stripe := MK.mat(Color(0.85, 0.75, 0.2), "", 0.6)
	var lit := MK.emissive(Color(1.0, 0.95, 0.85), 2.4, Color(0.9, 0.9, 0.85))
	for i in 5:
		var z := -i * 20.5
		MK.box(n, Vector3(2.8, 3.4, 20.0), Vector3(0, 2.0, z), body)
		MK.box(n, Vector3(2.84, 0.3, 20.04), Vector3(0, 0.6, z), stripe)
		for sx in [-1.42, 1.42]:
			MK.box(n, Vector3(0.02, 0.8, 17.0), Vector3(sx, 2.4, z), lit)
	MK.box(n, Vector3(2.0, 0.6, 0.04), Vector3(0, 1.4, 10.02), MK.emissive(Color(1.0, 0.95, 0.8), 9.0))   # headlights
	MK.box(n, Vector3(2.0, 0.4, 0.04), Vector3(0, 1.2, -4 * 20.5 - 10.02), MK.emissive(Color(1.0, 0.1, 0.05), 5.0))
	_no_shadows(n)
	var snd := AudioStreamPlayer3D.new()
	snd.name = "Rumble"
	snd.stream = load("res://assets/audio/train_pass.ogg")
	snd.volume_db = 4.0
	snd.unit_size = 40.0
	snd.max_distance = 400.0
	snd.position = Vector3(0, 2, -40)
	snd.bus = "Outside" if AudioServer.get_bus_index("Outside") >= 0 else "Master"
	n.add_child(snd)
	return n


## Late trains across the viaduct, now and then (none in the dead of night).
func _train_frame(delta: float) -> void:
	if _train == null:
		_train_wait -= delta
		var h := NightClock.hours_f()
		if _train_wait <= 0.0 and not (h > 1.5 and h < 5.0):
			_train = _make_train()
			_train_dir = 1.0 if _rng.randf() < 0.5 else -1.0
			_train_x = -300.0 * _train_dir
			_train.position = Vector3(_train_x, G + VIADUCT_H, VIADUCT_Z + (1.6 if _train_dir > 0 else -1.6))
			_train.rotation.y = PI * 0.5 if _train_dir > 0 else -PI * 0.5
			add_child(_train)
			(_train.get_node("Rumble") as AudioStreamPlayer3D).play()
		elif _train_wait <= 0.0:
			_train_wait = 60.0
		return
	_train_x += _train_dir * 24.0 * delta
	_train.position.x = _train_x
	if absf(_train_x) > 400.0:
		_train.queue_free()
		_train = null
		_train_wait = _rng.randf_range(160.0, 320.0)


func test_train() -> void:
	_train_wait = 0.0


# ------------------------------------------------------------------ people on the pavements
## Now and then someone walks along a pavement: home from the pub (not quite straight), out with
## the dog, or under an umbrella. Fewer as the night goes on.
const PersonModel := preload("res://scripts/world/person_model.gd")
const Gait := preload("res://scripts/world/gait.gd")
var _walkers: Array = []          ## {node, dir, speed, phase, kind, dog, wob}
var _walker_t := 4.0


func _walkers_frame(delta: float) -> void:
	_walker_t -= delta
	if _walker_t <= 0.0:
		var h := NightClock.hours_f()
		var late := h > 2.0 and h < 5.5
		_walker_t = _rng.randf_range(25.0, 60.0) * (2.5 if late else 1.0)
		if _walkers.size() < 4:
			_spawn_walker()
	for w in _walkers.duplicate():
		var n: Node3D = w.node
		var sp: float = w.speed
		if w.kind == "drunk":   # stops now and then, sways, drifts across the pavement
			w.wob += delta
			if fmod(w.wob, 9.0) > 7.6:
				sp = 0.0
			var drift := sin(w.wob * 0.9) * 0.6
			n.position.z = float(w.z) + drift
			n.rotation.z = sin(w.wob * 1.7) * 0.06
		n.position.x += w.dir * sp * delta
		var body: Node3D = n.get_node("Body")
		if sp > 0.0:
			w.phase += delta * sp / 0.72 * PI
			body.position.y = Gait.walk(body, w.phase, 1.0)
		else:
			Gait.stand(body)
		if w.dog:
			var d: Node3D = w.dog
			d.position = Vector3(0.6, 0, 0.9 + sin(w.phase * 0.5) * 0.15)
			for i in 4:
				(d.get_child(i) as Node3D).rotation.x = sin(w.phase * 2.0 + (PI if i % 2 == 0 else 0.0)) * 0.6
		if absf(n.position.x) > 130.0:
			n.queue_free()
			_walkers.erase(w)


func _spawn_walker() -> void:
	var near := _rng.randf() < 0.5
	var dir := 1.0 if _rng.randf() < 0.5 else -1.0
	# The pavements: the far side of the near road, and in front of the shops on the far road.
	var z := NEAR_ROAD_Z + 5.4 if near else FAR_ROAD_Z - 9.5
	var k := _rng.randf()
	var kind := "drunk" if k < 0.3 else ("dog" if k < 0.6 else "plain")
	var coats := [Color(0.2, 0.2, 0.22), Color(0.35, 0.25, 0.15), Color(0.15, 0.2, 0.32), Color(0.4, 0.12, 0.1), Color(0.3, 0.32, 0.25)]
	var spec := {"coat": ["jacket", "mid", "long"][_rng.randi_range(0, 2)], "top": coats[_rng.randi_range(0, coats.size() - 1)],
		"trousers": Color(0.12, 0.13, 0.16), "skin": [Color(0.9, 0.72, 0.6), Color(0.55, 0.38, 0.27), Color(0.36, 0.24, 0.16), Color(0.85, 0.66, 0.52)][_rng.randi_range(0, 3)],
		"hair": Color(0.1, 0.08, 0.06), "hair_style": ["cap", "beanie", "short", "long"][_rng.randi_range(0, 3)],
		"cap": Color(0.15, 0.15, 0.17), "beanie": Color(0.4, 0.1, 0.1)}
	var n := Node3D.new()
	n.name = "Walker"
	var body := PersonModel.build(spec, "classic" if kind == "plain" and _rng.randf() < 0.6 else "")
	body.name = "Body"
	n.add_child(body)
	n.position = Vector3(-128.0 * dir, G, z)
	n.rotation.y = PI * 0.5 if dir > 0 else -PI * 0.5
	add_child(n)
	if body.has_meta("umbrella"):
		PersonModel.open_umbrella(body)
	var dog: Node3D = null
	if kind == "dog":
		dog = _make_dog()
		n.add_child(dog)
	_no_shadows(n)
	_walkers.append({"node": n, "dir": dir, "speed": 0.9 if kind == "drunk" else _rng.randf_range(1.2, 1.5), "phase": 0.0,
		"kind": kind, "dog": dog, "wob": _rng.randf() * 5.0, "z": z})


## A scruffy little dog on a lead (four legs that trot, a tail up).
func _make_dog() -> Node3D:
	var d := Node3D.new()
	var fur := MK.mat([Color(0.5, 0.35, 0.2), Color(0.15, 0.13, 0.12), Color(0.8, 0.78, 0.72)][_rng.randi_range(0, 2)], "", 0.95)
	for i in 4:
		var leg := Node3D.new()
		leg.position = Vector3(-0.08 if i % 2 == 0 else 0.08, 0.26, 0.17 if i < 2 else -0.17)
		d.add_child(leg)
		MK.box(leg, Vector3(0.05, 0.26, 0.05), Vector3(0, -0.13, 0), fur)
	MK.box(d, Vector3(0.2, 0.18, 0.5), Vector3(0, 0.33, 0), fur)
	MK.box(d, Vector3(0.16, 0.16, 0.2), Vector3(0, 0.46, 0.3), fur)
	MK.box(d, Vector3(0.08, 0.07, 0.1), Vector3(0, 0.42, 0.43), fur)
	MK.box(d, Vector3(0.04, 0.2, 0.04), Vector3(0, 0.48, -0.27), fur, Vector3(-30, 0, 0))
	MK.box(d, Vector3(0.012, 0.012, 0.7), Vector3(-0.25, 0.65, 0.0), MK.mat(Color(0.6, 0.1, 0.1), "", 0.6), Vector3(-35, -30, 0))   # the lead
	return d


func test_walkers() -> void:
	for i in 3:
		_spawn_walker()
		(_walkers[-1].node as Node3D).position.x = -12.0 + i * 9.0
