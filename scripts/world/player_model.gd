extends RefCounted

const Gait := preload("res://scripts/world/gait.gd")
## The four guards a player can be. From night three up to four people can share the shift, so each
## has a different look and a colour (armband, cap or beanie, name tag) to tell them apart at a
## glance, even from a distance in the dark.
##
##   var g := PlayerModel.build(0)       # player 1: blue
##   PlayerModel.set_torch(g, true)      # their torch beam
##   PlayerModel.walk(g, t, moving)      # call every frame to swing the legs
##
## Built on PersonModel: standing figure, feet at y=0, facing +Z, about 1.75 m tall.

const Person := preload("res://scripts/world/person_model.gd")

const DESIGNS := [
	{"name": "Guard 1", "colour": "Blue", "accent": Color(0.2, 0.45, 1.0),
		"spec": {"coat": "jacket", "top": Color(0.13, 0.17, 0.3), "trousers": Color(0.1, 0.11, 0.16), "shoes": Color(0.05, 0.05, 0.05),
			"skin": Color(0.88, 0.7, 0.58), "hair": Color(0.2, 0.14, 0.08), "hair_style": "cap", "cap": Color(0.1, 0.13, 0.25)}},
	{"name": "Guard 2", "colour": "Orange", "accent": Color(1.0, 0.55, 0.1),
		"spec": {"coat": "jacket", "top": Color(0.2, 0.2, 0.22), "trousers": Color(0.14, 0.14, 0.16), "shoes": Color(0.15, 0.1, 0.06),
			"skin": Color(0.36, 0.24, 0.16), "hair": Color(0.05, 0.04, 0.03), "hair_style": "beanie", "beanie": Color(0.9, 0.45, 0.08),
			"vest": Color(1.0, 0.5, 0.08), "glasses": true}},
	{"name": "Guard 3", "colour": "Green", "accent": Color(0.2, 0.8, 0.35),
		"spec": {"coat": "mid", "top": Color(0.2, 0.3, 0.2), "trousers": Color(0.16, 0.17, 0.15), "shoes": Color(0.1, 0.08, 0.06),
			"skin": Color(0.95, 0.8, 0.7), "hair": Color(0.55, 0.3, 0.12), "hair_style": "ponytail", "hood": true}},
	{"name": "Guard 4", "colour": "Red", "accent": Color(0.9, 0.15, 0.12),
		"spec": {"coat": "long", "top": Color(0.18, 0.17, 0.17), "trousers": Color(0.09, 0.09, 0.1), "shoes": Color(0.04, 0.04, 0.04),
			"skin": Color(0.78, 0.6, 0.46), "hair": Color(0.12, 0.1, 0.08), "hair_style": "bald", "beard": true, "scarf": Color(0.85, 0.15, 0.12)}},
]


static func build(index: int, with_torch := true) -> Node3D:
	var d: Dictionary = DESIGNS[index % DESIGNS.size()]
	var accent: Color = d.accent
	var g := Person.build(d.spec, "")
	g.name = "Player%d" % (index + 1)
	var acc := MK.mat(accent, "", 0.5)
	var glow := MK.emissive(accent, 2.0, accent.darkened(0.5))
	var dark := MK.mat(Color(0.06, 0.06, 0.07), "", 0.5, 1.0, 0.2)
	var metal := MK.mat(Color(0.6, 0.6, 0.62), "", 0.3, 1.0, 0.7)

	# Utility belt with a buckle, and a pouch.
	MK.box(g, Vector3(0.45, 0.06, 0.27), Vector3(0, 0.97, 0), dark)
	MK.box(g, Vector3(0.06, 0.05, 0.02), Vector3(0, 0.97, 0.14), metal)
	MK.box(g, Vector3(0.09, 0.1, 0.07), Vector3(0.2, 0.93, 0.02), dark)
	# Shoulder radio with a short aerial and a little LED, and a badge on the chest.
	MK.box(g, Vector3(0.06, 0.1, 0.04), Vector3(-0.15, 1.38, 0.13), dark)
	MK.box(g, Vector3(0.012, 0.1, 0.012), Vector3(-0.17, 1.48, 0.13), dark)
	MK.box(g, Vector3(0.015, 0.015, 0.01), Vector3(-0.13, 1.42, 0.155), glow)
	MK.box(g, Vector3(0.05, 0.06, 0.012), Vector3(0.13, 1.35, 0.135), MK.mat(Color(0.85, 0.7, 0.2), "", 0.3, 1.0, 0.6))
	# Armbands (both upper arms) and an accent stripe down the trouser leg: the colour code.
	for an in ["ArmL", "ArmR"]:
		var arm := g.get_node_or_null(an) as Node3D
		if arm:
			MK.box(arm, Vector3(0.115, 0.07, 0.125), Vector3(0, -0.12, 0.0), acc, Vector3(0, 0, -4 if an == "ArmL" else 4))
	for leg in ["LegL", "LegR"]:
		var lg := g.get_node(leg) as Node3D
		MK.box(lg, Vector3(0.012, 0.5, 0.04), Vector3(0.056 * (-1.0 if leg == "LegL" else 1.0), -0.45, 0.0), acc)
	# A band round the cap or beanie so the colour reads from above and from behind.
	MK.box(g, Vector3(0.235, 0.025, 0.235), Vector3(0, 1.735, 0.0), acc)
	# Player number on the back of the coat.
	var l := Label3D.new()
	l.text = str(index + 1)
	l.font_size = 64
	l.pixel_size = 0.0022
	l.modulate = accent.lightened(0.3)
	l.outline_size = 6
	l.outline_modulate = Color(0, 0, 0)
	l.shaded = false
	l.double_sided = false
	l.position = Vector3(0, 1.22, -0.131)
	l.rotation_degrees.y = 180.0
	g.add_child(l)

	if with_torch:
		# A torch in the hanging left hand, pointing forward, with a beam that starts off.
		var torch := Node3D.new()
		torch.name = "Torch"
		torch.position = Vector3(-0.33, 0.8, 0.08)
		g.add_child(torch)
		MK.cyl(torch, 0.028, 0.028, 0.2, Vector3(0, 0, 0.06), dark, 8, Vector3(90, 0, 0))
		MK.cyl(torch, 0.04, 0.03, 0.05, Vector3(0, 0, 0.17), metal, 8, Vector3(90, 0, 0))
		MK.sphere(torch, 0.028, Vector3(0, 0, 0.19), MK.emissive(Color(1.0, 0.95, 0.8), 5.0, Color(0.6, 0.6, 0.5)), 6, 4)
		var beam := SpotLight3D.new()
		beam.name = "TorchBeam"
		beam.position = Vector3(0, 0, 0.2)
		beam.rotation_degrees = Vector3(0, 180, 0)   # spots shine along -Z; turn it to face the front
		beam.light_color = Color(1.0, 0.95, 0.8)
		beam.light_energy = 4.0
		beam.spot_range = 18.0
		beam.spot_angle = 22.0
		beam.shadow_enabled = false
		beam.visible = false
		torch.add_child(beam)
	g.set_meta("accent", accent)
	return g


static func set_torch(g: Node3D, on: bool) -> void:
	var beam := g.get_node_or_null("Torch/TorchBeam") as Node3D
	if beam:
		beam.visible = on


## Swings the legs. Call every frame with a steadily increasing time; moving=false stands still.
static func walk(g: Node3D, t: float, moving: bool) -> void:
	if moving:
		g.position.y = Gait.walk(g, t * 8.0)
	else:
		Gait.stand(g)
		g.position.y = 0.0


## A floating label for other players to see, e.g. "P2" in their colour. Add it as a child.
static func name_tag(index: int, text := "") -> Label3D:
	var d: Dictionary = DESIGNS[index % DESIGNS.size()]
	var l := Label3D.new()
	l.text = text if text != "" else "P%d" % (index + 1)
	l.font_size = 48
	l.pixel_size = 0.004
	l.modulate = d.accent
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 2.0, 0)
	return l


## The journal in their hands: both arms up, the little black notebook open in front of the chest.
## Built the first time it's needed; `t` (seconds) flicks a page over now and then.
static func set_reading(g: Node3D, on: bool, t := 0.0) -> void:
	var r := g.get_node_or_null("Reading") as Node3D
	if r == null:
		if not on or not g.has_meta("sleeve"):
			return
		r = _build_reading(g)
	r.visible = on
	for n in ["ArmL", "ArmR"]:
		var a := g.get_node_or_null(n) as Node3D
		if a:
			a.visible = not on
	var torch := g.get_node_or_null("Torch") as Node3D
	if torch:
		torch.visible = not on
	if not on:
		return
	# A page lifts and turns every couple of seconds; the book bobs a little as they read.
	var flip := r.get_node("Book/Flip") as Node3D
	var cyc := fmod(t, 2.6)
	var k := clampf((cyc - 1.9) / 0.5, 0.0, 1.0)
	flip.rotation.z = lerpf(-0.05, PI - 0.05, k * k * (3.0 - 2.0 * k))
	flip.visible = k > 0.0 and k < 1.0
	(r.get_node("Book") as Node3D).position.y = 1.29 + sin(t * 1.7) * 0.006


static func _build_reading(g: Node3D) -> Node3D:
	var sleeve: Material = g.get_meta("sleeve", MK.mat(Color(0.13, 0.17, 0.3), "", 0.9))
	var skin: Material = g.get_meta("skin", MK.mat(Color(0.88, 0.7, 0.58), "", 0.8))
	var r := Node3D.new()
	r.name = "Reading"
	g.add_child(r)
	# Upper arms down and in, forearms forward and up to the book.
	for s in [-1.0, 1.0]:
		var sh := Vector3(0.29 * s, 1.42, 0.0)
		var el := Vector3(0.24 * s, 1.12, 0.12)
		var hd := Vector3(0.13 * s, 1.27, 0.32)
		for seg in [[sh, el, 0.1], [el, hd, 0.09]]:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(seg[2], seg[2], 1.0)
			m.mesh = bm
			m.material_override = sleeve
			r.add_child(m)
			var a: Vector3 = seg[0]
			var b: Vector3 = seg[1]
			var d := b - a
			m.transform = Transform3D(Basis.looking_at(d, Vector3.UP) * Basis.from_scale(Vector3(1, 1, d.length())), (a + b) * 0.5)
		MK.sphere(r, 0.045, hd + Vector3(0, -0.01, 0.01), skin, 6, 4)
	# The notebook: two black covers open in a shallow V, cream pages, tilted up towards the face.
	var book := Node3D.new()
	book.name = "Book"
	book.position = Vector3(0, 1.29, 0.35)
	book.rotation_degrees = Vector3(-50, 0, 0)
	r.add_child(book)
	var black := MK.mat(Color(0.06, 0.055, 0.05), "", 0.6)
	var paper := MK.mat(Color(0.93, 0.9, 0.8), "", 0.9)
	for s in [-1.0, 1.0]:
		var half := Node3D.new()
		half.rotation_degrees = Vector3(0, 0, -12.0 * s)
		book.add_child(half)
		MK.box(half, Vector3(0.105, 0.004, 0.15), Vector3(0.054 * s, 0, 0), black)
		MK.box(half, Vector3(0.098, 0.008, 0.142), Vector3(0.052 * s, 0.005, 0), paper)
		for i in 3:   # ruled lines (just a hint at this size)
			MK.box(half, Vector3(0.08, 0.0005, 0.002), Vector3(0.054 * s, 0.0095, -0.04 + i * 0.03), MK.mat(Color(0.4, 0.5, 0.75), "", 0.9))
	# The page being turned: hinged on the spine, swings from the right half to the left.
	var flip := Node3D.new()
	flip.name = "Flip"
	flip.position = Vector3(0, 0.011, 0)
	book.add_child(flip)
	MK.box(flip, Vector3(0.096, 0.002, 0.14), Vector3(0.05, 0, 0), paper)
	flip.visible = false
	return r



## On the walkie-talkie: the right hand comes across to the set on the other shoulder, elbow out in front.
## Call it after the walk (it takes over from whatever that left), `k` 0..1.
static func set_talking(g: Node3D, k: float) -> void:
	var a := g.get_node_or_null("ArmR") as Node3D
	var el := g.get_node_or_null("ArmR/Elbow") as Node3D
	if a == null or el == null:
		return
	a.rotation = Vector3(a.rotation.x, 0, 0)
	el.rotation = Vector3(el.rotation.x, 0, 0)
	if k <= 0.0:
		return
	var elbow := Vector3(0.22, 1.27, 0.26)
	var hand := Vector3(-0.1, 1.36, 0.23)
	var up := Quaternion(Vector3.DOWN, (elbow - a.position).normalized())
	var fore := Quaternion(Vector3.DOWN, (hand - elbow).normalized())
	k = smoothstep(0.0, 1.0, k)
	a.quaternion = a.quaternion.slerp(up, k)
	el.quaternion = el.quaternion.slerp(up.inverse() * fore, k)


## Working on something in front of them: each arm points at what that hand's on (a global point, or null).
static func set_working(g: Node3D, left, right) -> void:
	for side in [["ArmL", left], ["ArmR", right]]:
		var a := g.get_node_or_null(side[0]) as Node3D
		if a == null:
			continue
		var want := 0.0
		if side[1] != null:
			var d: Vector3 = g.to_local(side[1]) - a.position
			want = -atan2(maxf(d.z, 0.05), -d.y)
		a.rotation.x = want + (0.18 if side[1] != null else 0.0)
		var el := a.get_node_or_null("Elbow") as Node3D
		if el:
			el.rotation.x = -0.4 if side[1] != null else -0.12
