extends Node3D
## An ambulance on a call. It comes along the far road with its blue lights going (the traffic pulls over for
## it), turns in down the side of the car park and stops at the A&E canopy. A few minutes later it backs out
## and goes off quietly the way it was heading. City scenery only: nothing to do with it (city.gd sends them).

signal gone

const G := -0.15
const ROAD_Z := -72.0
const STOP := Vector3(-52.4, G, -13.3)
const LANE := [Vector3(-44.0, G, ROAD_Z), Vector3(-53.0, G, -64.0), Vector3(-52.8, G, -56.0), Vector3(-51.9, G, -44.0), STOP]
const FAST := 17.0
const SLOW := 6.5
const BACK := 2.6
const FLASH := 0.72                     ## seconds for both lamps to have had their turn

var state := "coming"                   ## coming | stopped | backing | leaving
var blues := true
var wait := 100.0                       ## seconds outside A&E
var _curve: Curve3D
var _d := 0.0
var _road_d := 0.0                      ## how far along the turning off the road is
var _v := FAST
var _t := 0.0
var _wheels: Array = []
var _blue: Array[StandardMaterial3D] = []
var _halo: Array[ShaderMaterial] = []   ## the glare around each lamp: what you see of it from the car park
var _light: OmniLight3D
var _beam: SpotLight3D
var _brake: StandardMaterial3D


## The way in from the road: a strip of tarmac down the side of the car park. (city.gd builds it once.)
static func lane(parent: Node3D, tarmac: Material) -> void:
	var c := _way([])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := c.get_baked_length() + 3.0
	var n := int(length / 1.5)
	var rows := []
	for i in n + 1:
		var d := length * i / n
		var p := c.sample_baked(minf(d, length - 3.0))
		var dir := (c.sample_baked(minf(d + 0.3, length - 3.0)) - c.sample_baked(minf(d, length - 3.3))).normalized()
		p += dir * maxf(d - (length - 3.0), 0.0)
		var side := dir.cross(Vector3.UP) * 2.4
		rows.append([p - side, p + side, d])
	for i in n:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for v in [a[0], b[0], b[1], a[0], b[1], a[1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z) / 4.5)
			st.add_vertex(Vector3(v.x, G - 0.009, v.z))
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "AmbulanceLane"
	mi.mesh = st.commit()
	mi.material_override = tarmac
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## The course: along the road from `from` (if any), then in to A&E.
static func _way(from: Array) -> Curve3D:
	var pts := from + LANE
	var c := Curve3D.new()
	c.bake_interval = 0.25
	for i in pts.size():
		var t := Vector3.ZERO
		if pts[i] == LANE[0]:
			t = Vector3(-4.5, 0, 0)
		elif i > 0 and i < pts.size() - 1:
			t = ((pts[i + 1] - pts[i - 1]) * Vector3(0.18, 0, 0.18))
		c.add_point(pts[i], -t, t)
	return c


## `wait_for` seconds at A&E. `at` starts it part of the way along (testing).
func setup(wait_for: float, at := 0.0) -> void:
	name = "OnACall"
	wait = wait_for
	_curve = _way([Vector3(205.0, G, ROAD_Z)])
	_road_d = _curve.get_closest_offset(LANE[0])
	_d = at
	_build()
	_place()


func _build() -> void:
	var white := MK.mat(Color(0.9, 0.9, 0.86), "", 0.45)
	var orange := MK.mat(Color(0.85, 0.3, 0.05), "", 0.5)
	var glass := MK.mat(Color(0.05, 0.06, 0.08), "", 0.1)
	var black := MK.mat(Color(0.04, 0.04, 0.045), "", 0.7)
	var tyre := MK.mat(Color(0.03, 0.03, 0.03), "", 0.9)
	# The box on the back, the cab, the bonnet.
	MK.box(self, Vector3(2.0, 2.05, 3.6), Vector3(0, 1.5, -0.85), white)
	MK.taper(self, Vector3(1.25, 1.1, 1.86), 0.72, -0.22, Vector3(0, 1.72, 1.5), glass, Vector3(0, 90, 0), 1.7)
	MK.box(self, Vector3(1.7, 0.06, 0.8), Vector3(0, 2.29, 1.25), white)
	MK.box(self, Vector3(1.88, 0.72, 1.95), Vector3(0, 0.82, 1.7), white)
	MK.box(self, Vector3(1.9, 0.16, 0.14), Vector3(0, 0.5, 2.72), black)
	MK.box(self, Vector3(1.94, 0.16, 0.12), Vector3(0, 0.5, -2.7), black)
	MK.box(self, Vector3(0.9, 0.18, 0.03), Vector3(0, 0.85, 2.685), black)
	MK.box(self, Vector3(2.02, 0.26, 3.62), Vector3(0, 1.16, -0.85), orange)                       # the stripe
	MK.box(self, Vector3(1.9, 0.26, 1.0), Vector3(0, 0.99, 1.45), orange)
	for sx in [-0.36, 0.36]:                                                                        # the back windows
		MK.box(self, Vector3(0.6, 0.5, 0.02), Vector3(sx, 1.95, -2.665), MK.emissive(Color(1.0, 0.95, 0.8), 0.9, Color(0.5, 0.48, 0.42)))
	for w in [["AMBULANCE", Vector3(1.012, 1.9, -0.85), 90.0], ["AMBULANCE", Vector3(-1.012, 1.9, -0.85), -90.0], ["AMBULANCE", Vector3(0, 2.4, 2.0), 0.0]]:
		var l := Label3D.new()
		l.text = w[0]
		l.font = load("res://assets/fonts/LiberationSans-Bold.ttf")
		l.font_size = 64
		l.pixel_size = 0.0052 if w[2] != 0.0 else 0.0034
		l.modulate = Color(0.7, 0.1, 0.06)
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.position = w[1]
		l.rotation_degrees.y = w[2]
		add_child(l)
	MK.box(self, Vector3(1.6, 0.3, 0.5), Vector3(0, 2.4, 1.74), white)                             # the board over the cab
	for sx in [-1.0, 1.0]:
		var m := MK.emissive(Color(0.15, 0.35, 1.0), 6.0, Color(0.05, 0.1, 0.35))
		MK.cyl(self, 0.13, 0.15, 0.22, Vector3(sx * 0.62, 2.66, 1.74), m, 10)
		_blue.append(m)
		MK.box(self, Vector3(0.34, 0.2, 0.05), Vector3(sx * 0.68, 0.86, 2.69), MK.emissive(Color(1.0, 0.95, 0.8), 8.0))
	_brake = MK.emissive(Color(1.0, 0.08, 0.04), 4.0)
	for sx in [-0.86, 0.86]:
		MK.box(self, Vector3(0.18, 0.34, 0.04), Vector3(sx, 0.95, -2.67), _brake)
	for sx in [-0.86, 0.86]:
		for sz in [-1.75, 1.75]:
			var wh := Node3D.new()
			wh.position = Vector3(sx, 0.36, sz)
			add_child(wh)
			MK.cyl(wh, 0.36, 0.36, 0.24, Vector3.ZERO, tyre, 10, Vector3(0, 0, 90))
			MK.box(wh, Vector3(0.25, 0.32, 0.07), Vector3.ZERO, MK.mat(Color(0.7, 0.7, 0.7), "metal", 0.4, 1.0, 0.6))
			_wheels.append(wh)
	for c in find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		var h := ShaderMaterial.new()
		h.shader = load("res://shaders/glow_sprite.gdshader")
		h.set_shader_parameter("color", Color(0.12, 0.3, 1.0))
		h.set_shader_parameter("intensity", 1.5)
		h.set_shader_parameter("flicker", 0.0)
		MK.quad(self, Vector2(7.0, 7.0), Vector3(sx * 0.62, 2.72, 1.74), h).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.append(h)
	_light = MK.omni(self, Vector3(0, 3.4, 1.74), Color(0.12, 0.3, 1.0), 0.0, 38.0, false)
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0, 0.9, 2.9)
	_beam.rotation_degrees = Vector3(-6, 180, 0)
	_beam.spot_range = 26.0
	_beam.spot_angle = 28.0
	_beam.light_energy = 4.0
	_beam.light_color = Color(1.0, 0.92, 0.75)
	add_child(_beam)


func _process(delta: float) -> void:
	_t += delta
	var length := _curve.get_baked_length()
	match state:
		"coming":
			# Quick along the road, slow for the turn, and a proper stop.
			var top := FAST if _d < _road_d - 14.0 else SLOW
			var left := length - _d
			_v = move_toward(_v, minf(top, sqrt(2.0 * 2.0 * left) + 0.05), 7.0 * delta)
			_d = minf(_d + _v * delta, length)
			if left < 0.05:
				state = "stopped"
		"stopped":
			_v = 0.0
			wait -= delta
			if blues and wait < 12.0:         # (they've got whoever it was inside)
				blues = false
			if wait <= 0.0:
				state = "backing"
		"backing":
			_v = move_toward(_v, -BACK, delta)
			_d = maxf(_d + _v * delta, _road_d - 2.0)
			if _d <= _road_d - 2.0:
				state = "leaving"
				_v = 0.0
		"leaving":
			_v = move_toward(_v, 12.0, 2.0 * delta)
			position.x -= _v * delta
			if position.x < -215.0:
				gone.emit()
				queue_free()
	if state != "leaving":
		_place()
	for w in _wheels:
		(w as Node3D).rotation.x += _v * delta / 0.36
	_brake.emission_energy_multiplier = 8.0 if state == "stopped" and wait > 80.0 or (state == "coming" and _v < SLOW - 0.5) else 3.0
	# The two lamps take turns, each with a quick double flash.
	var k := fposmod(_t, FLASH) / FLASH
	for i in 2:
		var p := fposmod(k + 0.5 * i, 1.0)
		var on := blues and (p < 0.14 or (p > 0.22 and p < 0.36))
		_blue[i].emission_energy_multiplier = 9.0 if on else 0.15
		_halo[i].set_shader_parameter("flicker", 1.0 if on else 0.0)
	var q := fposmod(k, 0.5)
	_light.light_energy = 14.0 if blues and (q < 0.14 or (q > 0.22 and q < 0.36)) else 0.0


func _place() -> void:
	var length := _curve.get_baked_length()
	position = _curve.sample_baked(_d)
	var f := _curve.sample_baked(minf(_d + 1.2, length)) - _curve.sample_baked(maxf(_d - 1.2, 0.0))
	rotation.y = atan2(f.x, f.z)


## Is it coming up on a car on the far road at `x`? (That car gets out of its way.)
func bearing_down(x: float) -> bool:
	return state == "coming" and _d < _road_d and x < position.x + 9.0 and x > position.x - 42.0
