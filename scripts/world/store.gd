extends Node3D
## "Nite Stop" 24-hour convenience store on the east edge of the lot.
## Its front faces the lot (local -X). Behind the glass there's a real (shallow) shop: shelves,
## fridges, a counter and strip lights, so it looks right from any angle; its light spills
## across the wet tarmac. A backlit sign hangs over the windows and a lamp lights the door.
## Origin = ground level at the middle of the shop front.

const DEPTH := 9.0     # front to back (local +X)
const WIDTH := 12.0    # along the front (local Z)
const HEIGHT := 4.2
const ROOM := 4.4      # how far back the part you can see goes
const HEAD := 2.6      # top of the windows, and the shop's ceiling
const DOOR_Z := 0.0    # door is in the middle of the front

var door_light: SpotLight3D
var door_pos: Vector3  ## local position of the front door (for the CCTV camera)


func _ready() -> void:
	var brick := MK.mat(Color(0.75, 0.7, 0.66), "brick", 0.85, 1.15)
	var trim := MK.mat(Color(0.18, 0.2, 0.24), "metal", 0.5, 1.0, 0.4)
	var concrete := MK.mat(Color(0.65, 0.63, 0.6), "concrete", 0.9, 1.5)
	var hw := WIDTH * 0.5

	# Shell: the back of the building, the sides and top of the shop, and a front wall made of
	# piers around the windows and the door.
	MK.box_from(self, Vector3(ROOM, 0, -hw), Vector3(DEPTH, HEIGHT, hw), brick, "Body")
	MK.box_from(self, Vector3(0.3, HEAD, -hw), Vector3(ROOM, HEIGHT, hw), brick, "Top")
	for side in [-1.0, 1.0]:
		MK.box_from(self, Vector3(0.3, 0, side * hw), Vector3(ROOM, HEAD, side * (hw - 0.2)), brick, "Side")
	MK.box_from(self, Vector3(-0.2, HEIGHT, -hw - 0.2), Vector3(DEPTH + 0.2, HEIGHT + 0.5, hw + 0.2), trim, "Parapet")
	for part in [[-hw, -0.9], [0.9, hw]]:
		MK.box_from(self, Vector3(0, 0, part[0]), Vector3(0.3, 0.6, part[1]), brick, "Kneewall")
	MK.box_from(self, Vector3(0, HEAD, -hw), Vector3(0.3, HEIGHT, hw), brick, "Header")
	for pier in [[-hw, -hw + 0.4], [-1.1, -0.9], [0.9, 1.1], [hw - 0.4, hw]]:
		MK.box_from(self, Vector3(-0.02, 0, pier[0]), Vector3(0.32, HEAD - 0.01, pier[1]), brick)
	_build_inside(hw)

	# Glass, with a frame round each window and a bar up the middle.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.62, 0.78, 0.74, 0.07)
	glass.roughness = 0.06
	for span in [[-hw + 0.4, -1.1], [1.1, hw - 0.4]]:
		var w: float = span[1] - span[0]
		var mid: float = (span[0] + span[1]) * 0.5
		var q := MK.quad(self, Vector2(w, 2.0), Vector3(0.1, 1.6, mid), glass, Vector3(0, -90, 0), "Window")
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MK.box(self, Vector3(0.09, 0.07, w), Vector3(0.1, HEAD - 0.035, mid), trim)
		MK.box(self, Vector3(0.12, 0.07, w), Vector3(0.1, 0.625, mid), trim)
		MK.box(self, Vector3(0.07, 1.9, 0.06), Vector3(0.1, 1.61, mid), trim)

	# Door: two glass leaves with push bars, and the light above.
	var d := MK.quad(self, Vector2(1.8, 2.3), Vector3(0.12, 1.17, DOOR_Z), glass, Vector3(0, -90, 0), "Door")
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bar := MK.mat(Color(0.7, 0.7, 0.68), "", 0.25, 1.0, 0.9)
	for z in [-0.86, 0.0, 0.86]:
		MK.box(self, Vector3(0.07, 2.32, 0.08 if z != 0.0 else 0.1), Vector3(0.12, 1.18, DOOR_Z + z), trim)
	for y in [0.1, 2.36]:
		MK.box(self, Vector3(0.065, 0.12, 1.72), Vector3(0.12, y, DOOR_Z), trim)
	for z in [-0.45, 0.45]:
		MK.box(self, Vector3(0.04, 0.05, 0.6), Vector3(0.05, 1.05, DOOR_Z + z), bar)
	MK.box_from(self, Vector3(0.05, 2.42, -0.9), Vector3(0.28, HEAD, 0.9), trim, "DoorHead")
	door_pos = Vector3(-0.6, 0.0, DOOR_Z)

	# Backlit sign over the windows.
	var sign := MK.picture("store_sign", 0.6, 1.7)
	var sq := MK.quad(self, Vector2(6.0, 1.4), Vector3(-0.06, 3.45, 0), sign, Vector3(0, -90, 0), "Sign")
	sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MK.box(self, Vector3(0.12, 1.5, 6.1), Vector3(0.01, 3.45, 0), trim)

	# Sidewalk in front.
	MK.box_from(self, Vector3(-2.2, 0, -hw - 0.5), Vector3(-0.001, 0.14, hw + 0.5), concrete, "Sidewalk")

	# Light from the windows spilling onto the sidewalk and out over the car park (no shadows: cheap).
	for z in [-3.4, 3.4]:
		var spill := MK.omni(self, Vector3(-0.9, 1.9, z), Color(0.92, 0.98, 0.88), 1.5, 13.0, false, "WindowSpill")
		spill.omni_attenuation = 1.2
		spill.light_volumetric_fog_energy = 0.4
		spill.light_specular = 0.3
	# The sign's own glow on the wall and the ground under it.
	var glow := MK.omni(self, Vector3(-1.4, 3.4, 0), Color(1.0, 0.86, 0.78), 0.6, 6.0, false, "SignGlow")
	glow.light_volumetric_fog_energy = 0.3
	glow.light_specular = 0.0

	# Lamp over the door, under the sign.
	MK.box(self, Vector3(0.26, 0.09, 0.4), Vector3(-0.13, 2.65, DOOR_Z), trim)
	MK.box(self, Vector3(0.2, 0.03, 0.32), Vector3(-0.14, 2.6, DOOR_Z), MK.emissive(Color(1.0, 0.85, 0.6), 5.0))
	door_light = SpotLight3D.new()
	door_light.position = Vector3(-0.2, 2.57, DOOR_Z)
	door_light.rotation_degrees = Vector3(-90, 0, 0)
	door_light.light_color = Color(1.0, 0.82, 0.58)
	door_light.light_energy = 3.0
	door_light.spot_range = 6.0
	door_light.spot_angle = 55.0
	door_light.light_volumetric_fog_energy = 1.0
	door_light.shadow_enabled = false
	add_child(door_light)

	# Odds and ends out front: ice chest, newspaper box, bin.
	MK.box(self, Vector3(0.7, 1.05, 1.6), Vector3(-0.45, 0.665, -4.2), MK.mat(Color(0.85, 0.87, 0.9), "metal", 0.4, 1.0, 0.3))
	MK.box(self, Vector3(0.72, 0.18, 1.62), Vector3(-0.45, 1.25, -4.2), MK.mat(Color(0.15, 0.3, 0.6), "", 0.5))
	MK.box(self, Vector3(0.45, 1.0, 0.45), Vector3(-0.6, 0.64, 2.2), MK.mat(Color(0.65, 0.12, 0.1), "metal", 0.5, 1.0, 0.3))
	MK.cyl(self, 0.25, 0.22, 0.85, Vector3(-0.7, 0.56, 3.4), MK.mat(Color(0.18, 0.22, 0.16), "metal", 0.6, 1.0, 0.3), 10)


## What you see through the glass. It's lit by strip lights that are always on, so everything in
## here simply carries that light itself: no extra lights, and none of it leaks through the walls.
func _build_inside(hw: float) -> void:
	var lit := func(texture: String, k: float) -> StandardMaterial3D:
		var m := MK.picture(texture, 0.9, k)
		m.albedo_color = Color(0.25, 0.25, 0.25)
		return m
	var plain := func(c: Color, k: float) -> StandardMaterial3D:
		return MK.emissive(c, k, c * 0.25)
	var x0 := 0.3
	var side := hw - 0.2
	# Floor, walls and ceiling: brightest under the lights, duller lower down and further back.
	MK.quad(self, Vector2(side * 2.0, ROOM - x0), Vector3((x0 + ROOM) * 0.5, 0.02, 0), plain.call(Color(0.62, 0.6, 0.52), 0.34), Vector3(-90, 90, 0), "ShopFloor")
	MK.quad(self, Vector2(side * 2.0, ROOM - x0), Vector3((x0 + ROOM) * 0.5, HEAD - 0.012, 0), plain.call(Color(0.86, 0.89, 0.84), 0.55), Vector3(90, 90, 0), "ShopCeiling")
	MK.quad(self, Vector2(side * 2.0, HEAD), Vector3(ROOM - 0.01, HEAD * 0.5, 0), plain.call(Color(0.8, 0.82, 0.74), 0.5), Vector3(0, -90, 0), "ShopWall")
	for s in [-1.0, 1.0]:
		MK.quad(self, Vector2(ROOM - x0, HEAD), Vector3((x0 + ROOM) * 0.5, HEAD * 0.5, s * (side - 0.01)), plain.call(Color(0.76, 0.78, 0.7), 0.42), Vector3(0, 180.0 if s > 0.0 else 0.0, 0))
	# Strip lights, front to back.
	var tube := MK.emissive(Color(0.94, 1.0, 0.95), 2.4, Color(0.8, 0.8, 0.8))
	for z in [-4.4, -1.6, 1.6, 4.4]:
		MK.box(self, Vector3(3.2, 0.05, 0.16), Vector3(2.4, HEAD - 0.045, z), tube)
	# Along the back wall: fridges to the left, shelves the rest of the way.
	var fridge: StandardMaterial3D = lit.call("shop_fridge", 0.85)
	var shelf: StandardMaterial3D = lit.call("shop_shelf", 0.62)
	for i in 2:
		MK.quad(self, Vector2(1.5, 2.0), Vector3(ROOM - 0.4, 1.03, -4.95 + i * 1.55), fridge, Vector3(0, -90, 0), "Fridge")
	MK.box_from(self, Vector3(ROOM - 0.39, 0.02, -5.72), Vector3(ROOM - 0.02, 2.05, -2.63), plain.call(Color(0.5, 0.52, 0.54), 0.4))
	var z := -1.9
	while z < 5.4:
		MK.quad(self, Vector2(1.2, 1.7), Vector3(ROOM - 0.35, 0.95, z), shelf, Vector3(0, -90, 0), "Shelf")
		z += 1.22
	MK.box_from(self, Vector3(ROOM - 0.34, 0.02, -2.5), Vector3(ROOM - 0.02, 1.82, 5.6), plain.call(Color(0.6, 0.58, 0.5), 0.36))
	# Two free-standing shelves running back from the windows, and one by the door.
	var grey: StandardMaterial3D = plain.call(Color(0.55, 0.53, 0.47), 0.4)
	for gz in [-4.1, -2.3, 2.1]:
		MK.box_from(self, Vector3(1.2, 0.02, gz - 0.3), Vector3(3.2, 1.36, gz + 0.3), grey, "Aisle")
		for s in [-1.0, 1.0]:
			for k in 2:
				MK.quad(self, Vector2(1.0, 1.32), Vector3(1.7 + k, 0.7, gz + s * 0.306), shelf, Vector3(0, 0.0 if s > 0.0 else 180.0, 0))
		MK.quad(self, Vector2(0.6, 1.32), Vector3(1.194, 0.7, gz), shelf, Vector3(0, -90, 0))
	# The counter: a till, a rack of sweets along the front, and cigarettes behind.
	MK.box_from(self, Vector3(1.3, 0.02, 3.4), Vector3(1.95, 0.98, 5.3), plain.call(Color(0.36, 0.42, 0.52), 0.42), "Counter")
	MK.box_from(self, Vector3(1.24, 0.98, 3.34), Vector3(2.01, 1.03, 5.36), plain.call(Color(0.74, 0.7, 0.6), 0.45))
	MK.box_from(self, Vector3(1.45, 1.03, 3.7), Vector3(1.85, 1.22, 4.1), plain.call(Color(0.2, 0.2, 0.22), 0.35))
	MK.box_from(self, Vector3(1.6, 1.22, 3.74), Vector3(1.72, 1.4, 4.06), plain.call(Color(0.34, 0.7, 0.5), 0.6))
	MK.quad(self, Vector2(1.7, 0.6), Vector3(1.294, 0.6, 4.35), shelf, Vector3(0, -90, 0))
