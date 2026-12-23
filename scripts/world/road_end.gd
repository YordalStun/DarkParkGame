extends Node3D
## Where the car park stops and the access road starts, behind the booth: a knee-high timber rail across the
## grass, bollards either side of the lanes and between them, a speed hump, a sign with something to say in
## each direction, and an old roadworks lamp that hasn't been collected. This is as far as you can walk
## (LOT in scripts/player/roam.gd ends just this side of it).

const G := -0.15
const Z := 5.85                 ## the line it all stands on
const ROAD := [-8.25, -1.65]    ## the access road's edges
const MIDDLE := -4.62           ## between the way in and the way out
const BLINK := 1.35             ## seconds

var _lens: StandardMaterial3D
var _light: OmniLight3D
var _halo: ShaderMaterial
var _t := 0.0


func _ready() -> void:
	name = "RoadEnd"
	_rails()
	_bollards()
	_hump()
	_sign()
	_lamp()


func _rails() -> void:
	var wood := MK.mat(Color(0.36, 0.42, 0.48), "wood_desk", 0.9, 0.6)
	for r in [[-14.9, -12.55], [-11.45, ROAD[0] - 0.5], [ROAD[1] + 0.5, 18.7]]:   # (round the oak)
		var length: float = r[1] - r[0]
		var n := maxi(1, int(round(length / 2.4)))
		for i in n + 1:
			MK.box(self, Vector3(0.13, 0.52, 0.13), Vector3(r[0] + length * i / n, G + 0.24, Z), wood)
		# The rail sits on its corner in a notch in each post.
		MK.box(self, Vector3(length + 0.2, 0.1, 0.1), Vector3((r[0] + r[1]) * 0.5, G + 0.545, Z), wood, Vector3(45, 0, 0))


func _bollards() -> void:
	var paint := MK.mat(Color(0.75, 0.74, 0.7), "metal", 0.55, 1.0, 0.1)
	var band := MK.mat(Color(0.62, 0.08, 0.05), "", 0.35)
	for x in [ROAD[0], MIDDLE, ROAD[1]]:
		MK.cyl(self, 0.065, 0.075, 0.95, Vector3(x, G + 0.475, Z), paint, 8)
		MK.cyl(self, 0.069, 0.07, 0.12, Vector3(x, G + 0.78, Z), band, 8)
		MK.sphere(self, 0.066, Vector3(x, G + 0.95, Z), paint, 8, 4)


func _hump() -> void:
	var yellow := MK.mat(Color(0.72, 0.55, 0.08), "concrete", 0.7, 1.0)
	var black := MK.mat(Color(0.05, 0.05, 0.05), "", 0.75)
	var x: float = ROAD[0] + 0.2
	var i := 0
	while x < ROAD[1] - 0.3:
		if absf(x + 0.25 - MIDDLE) > 0.3:
			var m: Material = yellow if i % 2 == 0 else black
			MK.box(self, Vector3(0.5, 0.05, 0.2), Vector3(x + 0.25, G + 0.02, Z), m)
			for s in [-1.0, 1.0]:             # sloping sides
				MK.box(self, Vector3(0.496, 0.02, 0.13), Vector3(x + 0.25, G + 0.016, Z + s * 0.152), m, Vector3(s * 20.0, 0, 0))
		x += 0.5
		i += 1


func _sign() -> void:
	var post := MK.mat(Color(0.45, 0.46, 0.46), "metal", 0.5, 1.0, 0.5)
	var white := MK.mat(Color(0.8, 0.8, 0.76), "", 0.5)
	var red := MK.mat(Color(0.65, 0.06, 0.05), "", 0.45)
	var s := Node3D.new()
	s.name = "Sign"
	s.position = Vector3(ROAD[1] + 0.32, G, Z + 0.02)
	s.rotation_degrees.y = 12.0
	add_child(s)
	MK.cyl(s, 0.035, 0.035, 2.35, Vector3(0, 1.175, 0), post, 6)
	# Towards the car park: the round one with the walking man, and a plate under it.
	MK.cyl(s, 0.27, 0.27, 0.02, Vector3(0, 2.05, -0.05), red, 20, Vector3(90, 0, 0))
	MK.cyl(s, 0.215, 0.215, 0.02, Vector3(0, 2.05, -0.058), white, 20, Vector3(90, 0, 0))
	var ink := MK.mat(Color(0.03, 0.03, 0.03), "", 0.6)
	var man := Node3D.new()
	man.position = Vector3(0, 2.05, -0.072)
	s.add_child(man)
	MK.sphere(man, 0.028, Vector3(0, 0.125, 0), ink, 8, 4).scale.z = 0.2
	for part in [[Vector3(0.05, 0.13, 0.006), Vector3(0, 0.025, 0), 0.0], [Vector3(0.026, 0.15, 0.006), Vector3(-0.032, -0.09, 0), -16.0],
			[Vector3(0.026, 0.15, 0.006), Vector3(0.032, -0.09, 0), 16.0], [Vector3(0.02, 0.12, 0.006), Vector3(-0.048, 0.02, 0.0005), -24.0],
			[Vector3(0.02, 0.12, 0.006), Vector3(0.048, 0.02, 0.0005), 24.0]]:
		MK.box(man, part[0], part[1], ink, Vector3(0, 0, part[2]))
	_plate(s, Vector2(0.78, 0.36), Vector3(0, 1.55, -0.05), 180.0, "NO FOOTWAY\nPEDESTRIANS USE\nTHE A&E PATH", white, Color(0.05, 0.05, 0.05), 30)
	# Towards the road: what the drivers get.
	var blue := MK.mat(Color(0.04, 0.12, 0.32), "", 0.5)
	_plate(s, Vector2(1.0, 0.62), Vector3(0, 1.98, 0.05), 0.0, "ASHFORD GENERAL\nCAR PARK  LOT C\nSTOP AT BOOTH 2\n5 MPH", blue, Color(0.92, 0.92, 0.88), 40)


func _plate(parent: Node3D, size: Vector2, at: Vector3, yaw: float, text: String, back: Material, ink: Color, px: int) -> void:
	var p := Node3D.new()
	p.position = at
	p.rotation_degrees.y = yaw
	parent.add_child(p)
	MK.box(p, Vector3(size.x, size.y, 0.008), Vector3(0, 0, 0.003), back)
	MK.box(p, Vector3(size.x - 0.01, size.y - 0.01, 0.008), Vector3(0, 0, -0.005), MK.mat(Color(0.3, 0.31, 0.31), "metal", 0.6, 1.0, 0.4))   # bare tin behind
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/LiberationSans-Bold.ttf")
	l.font_size = px
	l.pixel_size = 0.0025
	l.line_spacing = 2.0
	l.modulate = ink
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position.z = 0.012
	p.add_child(l)


## A yellow roadworks lamp hung on the middle bollard. It blinks. It's been here longer than Dave has.
func _lamp() -> void:
	var body := MK.mat(Color(0.7, 0.45, 0.05), "", 0.6)
	MK.box(self, Vector3(0.15, 0.13, 0.12), Vector3(MIDDLE, G + 1.06, Z), body)
	_lens = StandardMaterial3D.new()
	_lens.albedo_color = Color(0.5, 0.25, 0.02)
	_lens.emission_enabled = true
	_lens.emission = Color(1.0, 0.5, 0.06)
	_lens.emission_energy_multiplier = 0.0
	MK.cyl(self, 0.09, 0.09, 0.1, Vector3(MIDDLE, G + 1.21, Z), _lens, 12, Vector3(90, 0, 0))
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.12)
	_light.omni_range = 5.5
	_light.omni_attenuation = 1.4
	_light.light_energy = 0.0
	_light.light_volumetric_fog_energy = 0.5
	_light.position = Vector3(MIDDLE, G + 1.45, Z - 0.35)
	add_child(_light)
	_halo = ShaderMaterial.new()
	_halo.shader = load("res://shaders/glow_sprite.gdshader")
	_halo.set_shader_parameter("color", Color(1.0, 0.55, 0.15))
	_halo.set_shader_parameter("intensity", 0.0)
	var q := MK.quad(self, Vector2(0.9, 0.9), Vector3(MIDDLE, G + 1.21, Z - 0.07), _halo)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	_t += delta
	# On quick, off slow, like a bulb; and now and then it misses one.
	var n := int(_t / BLINK)
	var c := fmod(_t, BLINK)
	var on := clampf(c / 0.05, 0.0, 1.0) if c < 0.42 else maxf(0.0, 1.0 - (c - 0.42) / 0.16)
	if hash(n) % 9 == 0:
		on *= 0.15
	_lens.emission_energy_multiplier = on * 5.0
	_light.light_energy = on * 1.3
	_halo.set_shader_parameter("intensity", on * 0.5)
