extends Node3D
## Everything on the desk: CRT terminal, keyboard, mouse, phone, radio,
## logbook, coffee mug (with steam) and flashlight.

const CRTTerminal := preload("res://scripts/ui/crt_terminal.gd")
const DesktopOS := preload("res://scripts/desktop/os.gd")

## The CRT picture area in the monitor's local space (see _build_crt) - used to map the mouse onto the screen.
const SCREEN_SIZE := Vector2(0.34, 0.255)
const SCREEN_CENTER := Vector3(0, 0.262, 0.217)
const CRT_CURVATURE := 0.08
const RadioScript := preload("res://scripts/world/radio.gd")
const DESK_Y := 0.76

var crt: Node3D
var crt_interact: Interactable
var crt_light: OmniLight3D
var terminal: SubViewport
var desktop: SubViewport     ## the NightWin 95 desktop (shown on the CRT instead of the terminal when running)
var crt_screen_mat: ShaderMaterial
var phone_interact: Interactable
var radio_interact: Interactable
var radio_player: Node3D  ## radio.gd: music on/off, playlist
var logbook_interact: Interactable
var notepad_interact: Interactable   ## the yellow pad by the phone (N)
var newsletter: Node3D                ## night three: the staff newsletter Doris hands over (hidden until then)
var newsletter_interact: Interactable
var paper: Node3D                     ## tonight's Ashford Gazette (scripts/story/gazette.gd)
var paper_interact: Interactable
var _t := 0.0


func _ready() -> void:
	_build_crt()
	_build_keyboard_mouse()
	_build_phone()
	_build_radio()
	_build_logbook()
	_build_notepad()
	_build_mug()
	_build_flashlight()
	_build_newsletter()
	_build_paper()


func _build_crt() -> void:
	crt = Node3D.new()
	crt.name = "CRT"
	crt.position = Vector3(0.72, DESK_Y, -0.76)
	crt.rotation_degrees = Vector3(0, -12, 0)  # angled slightly toward the player
	add_child(crt)

	var beige := MK.mat(Color(0.86, 0.81, 0.68), "beige_plastic", 0.55, 0.4)
	var dark := MK.mat(Color(0.12, 0.11, 0.1), "", 0.6)
	# Tilt/swivel base.
	MK.cyl(crt, 0.13, 0.15, 0.04, Vector3(0, 0.02, 0), beige, 12)
	# Body: deep tapered back.
	MK.box(crt, Vector3(0.46, 0.4, 0.08), Vector3(0, 0.25, 0.17), beige)                        # front bezel
	MK.taper(crt, Vector3(0.44, 0.32, 0.38), 0.3, 0.0, Vector3(0, 0.25, -0.03), beige, Vector3(-90, 0, 0), 0.26)  # tube housing
	# Vent slots on top.
	for i in 6:
		MK.box(crt, Vector3(0.22, 0.004, 0.01), Vector3(0, 0.452, 0.08 - i * 0.03), dark)
	# Screen recess and tube glass.
	MK.box(crt, Vector3(0.38, 0.3, 0.02), Vector3(0, 0.26, 0.205), dark)
	terminal = CRTTerminal.new()
	terminal.name = "Terminal"
	add_child(terminal)
	crt_screen_mat = ShaderMaterial.new()
	crt_screen_mat.shader = load("res://shaders/crt_screen.gdshader")
	desktop = DesktopOS.new()
	desktop.name = "Desktop"
	add_child(desktop)
	desktop.state_changed.connect(_on_desktop_state)
	crt_screen_mat.set_shader_parameter("screen", terminal.get_texture())
	var screen := MK.quad(crt, Vector2(0.34, 0.255), Vector3(0, 0.262, 0.217), crt_screen_mat, Vector3.ZERO, "Screen")
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Badge, power button and LED.
	MK.box(crt, Vector3(0.08, 0.012, 0.004), Vector3(-0.14, 0.078, 0.212), MK.mat(Color(0.45, 0.42, 0.36), "", 0.4))
	MK.box(crt, Vector3(0.03, 0.02, 0.01), Vector3(0.16, 0.078, 0.212), MK.mat(Color(0.7, 0.66, 0.55), "", 0.5))
	MK.box(crt, Vector3(0.008, 0.008, 0.004), Vector3(0.12, 0.078, 0.213), MK.emissive(Color(0.3, 1.0, 0.3), 4.0))

	# Green glow the screen throws on the keyboard and desk.
	crt_light = MK.omni(crt, Vector3(0, 0.2, 0.55), Color(0.35, 1.0, 0.5), 0.12, 1.6, false, "ScreenGlow")
	crt_light.light_specular = 0.3
	crt_light.light_volumetric_fog_energy = 0.0

	crt_interact = Interactable.new()
	crt_interact.name = "CRTInteract"
	crt_interact.prompt = "Terminal"
	crt_interact.add_box(Vector3(0.46, 0.42, 0.45), Vector3(0, 0.25, 0.02))
	crt.add_child(crt_interact)
	var marker := Node3D.new()
	marker.name = "ZoomMarker"
	marker.position = Vector3(0, 0.27, 0.62)
	crt.add_child(marker)
	crt_interact.zoom_marker = marker
	crt_interact.zoom_fov = 38.0


func _build_keyboard_mouse() -> void:
	var beige := MK.mat(Color(0.82, 0.78, 0.66), "beige_plastic", 0.6, 0.4)
	var kb := Node3D.new()
	kb.name = "Keyboard"
	kb.position = Vector3(0.62, DESK_Y, -0.48)
	kb.rotation_degrees = Vector3(0, -6, 0)
	add_child(kb)
	MK.taper(kb, Vector3(0.46, 0.035, 0.17), 0.46, 0.0, Vector3(0, 0.018, 0), beige, Vector3(0, 0, 0), 0.15)
	var keys := MK.quad(kb, Vector2(0.44, 0.15), Vector3(0, 0.0365, 0.0), MK.picture("keyboard", 0.6), Vector3(-90 + 4, 0, 0))
	keys.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Coiled cable to the monitor.
	MK.box(kb, Vector3(0.008, 0.008, 0.2), Vector3(0.05, 0.004, -0.18), MK.mat(Color(0.2, 0.19, 0.17), "", 0.6))

	# Mouse pad and mouse.
	MK.box(self, Vector3(0.22, 0.004, 0.19), Vector3(1.04, DESK_Y + 0.002, -0.46), MK.mat(Color(0.1, 0.14, 0.3), "", 0.9))
	var mouse := Node3D.new()
	mouse.position = Vector3(1.03, DESK_Y + 0.004, -0.45)
	mouse.rotation_degrees = Vector3(0, 12, 0)
	add_child(mouse)
	MK.taper(mouse, Vector3(0.06, 0.03, 0.1), 0.045, 0.0, Vector3(0, 0.015, 0), beige, Vector3.ZERO, 0.08)
	MK.box(mouse, Vector3(0.002, 0.002, 0.035), Vector3(0, 0.031, -0.025), MK.mat(Color(0.3, 0.3, 0.28), "", 0.6))
	MK.box(mouse, Vector3(0.006, 0.006, 0.25), Vector3(0, 0.004, -0.17), MK.mat(Color(0.2, 0.19, 0.17), "", 0.6))


func _build_phone() -> void:
	var phone := Node3D.new()
	phone.name = "Phone"
	phone.position = Vector3(-1.35, DESK_Y, -0.72)
	phone.rotation_degrees = Vector3(0, 18, 0)
	add_child(phone)
	var beige := MK.mat(Color(0.8, 0.74, 0.6), "beige_plastic", 0.45, 0.3)
	var dark := MK.mat(Color(0.15, 0.14, 0.12), "", 0.5)
	MK.taper(phone, Vector3(0.21, 0.07, 0.23), 0.21, 0.0, Vector3(0, 0.035, 0), beige, Vector3.ZERO, 0.15)
	# Keypad 4x3.
	for r in 4:
		for c in 3:
			MK.box(phone, Vector3(0.022, 0.008, 0.016), Vector3(-0.03 + c * 0.03, 0.07 + r * 0.004, 0.065 - r * 0.022), MK.mat(Color(0.92, 0.9, 0.84), "", 0.4))
	# Handset resting in the cradle.
	var hs := Node3D.new()
	hs.name = "Handset"
	hs.position = Vector3(0.0, 0.085, -0.055)
	phone.add_child(hs)
	MK.box(hs, Vector3(0.21, 0.03, 0.05), Vector3.ZERO, beige)
	MK.box(hs, Vector3(0.055, 0.045, 0.06), Vector3(-0.085, -0.008, 0), beige)
	MK.box(hs, Vector3(0.055, 0.045, 0.06), Vector3(0.085, -0.008, 0), beige)
	MK.box(phone, Vector3(0.006, 0.006, 0.22), Vector3(-0.115, 0.01, 0.1), dark)

	phone_interact = Interactable.new()
	phone_interact.prompt = "Telephone"
	phone_interact.add_box(Vector3(0.24, 0.12, 0.25), Vector3(0, 0.06, 0))
	phone.add_child(phone_interact)


func _build_radio() -> void:
	var radio := Node3D.new()
	radio.name = "Radio"
	radio.position = Vector3(-1.0, DESK_Y, -0.80)   # clear of the window sill (the aerial used to pass through it)
	radio.rotation_degrees = Vector3(0, 10, 0)
	add_child(radio)
	var black := MK.mat(Color(0.08, 0.08, 0.08), "metal", 0.5, 0.3)
	MK.box(radio, Vector3(0.24, 0.13, 0.07), Vector3(0, 0.065, 0), black)
	MK.box(radio, Vector3(0.1, 0.09, 0.004), Vector3(-0.055, 0.065, 0.036), MK.mat(Color(0.25, 0.25, 0.24), "metal", 0.6, 0.05))
	var dial := MK.mat(Color(0.75, 0.6, 0.3), "", 0.4).duplicate() as StandardMaterial3D
	MK.box(radio, Vector3(0.08, 0.025, 0.004), Vector3(0.06, 0.09, 0.036), dial)  # tuning dial window
	MK.cyl(radio, 0.012, 0.012, 0.012, Vector3(0.06, 0.045, 0.04), MK.mat(Color(0.7, 0.7, 0.68), "", 0.3, 1.0, 0.8), 8, Vector3(90, 0, 0))
	MK.cyl(radio, 0.002, 0.003, 0.45, Vector3(0.1, 0.33, -0.02), MK.mat(Color(0.75, 0.75, 0.72), "", 0.2, 1.0, 1.0), 4, Vector3(8, 0, -14))   # leans back towards the player
	radio_interact = Interactable.new()
	radio_interact.prompt = "Radio"
	radio_interact.add_box(Vector3(0.26, 0.15, 0.09), Vector3(0, 0.07, 0))
	radio.add_child(radio_interact)
	radio_player = RadioScript.new()
	radio_player.name = "RadioPlayer"
	radio_player.dial_mat = dial
	radio_player.interact = radio_interact
	radio.add_child(radio_player)


func _build_logbook() -> void:
	var lb := Node3D.new()
	lb.name = "Logbook"
	lb.position = Vector3(-0.62, DESK_Y, -0.58)
	lb.rotation_degrees = Vector3(0, 9, 0)
	add_child(lb)
	MK.box(lb, Vector3(0.24, 0.006, 0.33), Vector3(0, 0.003, 0), MK.mat(Color(0.45, 0.32, 0.2), "wood_desk", 0.7, 0.3))
	var paper := MK.quad(lb, Vector2(0.21, 0.28), Vector3(0, 0.0075, 0.015), MK.picture("paper_log", 0.9), Vector3(-90, 0, 0))
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MK.box(lb, Vector3(0.1, 0.014, 0.03), Vector3(0, 0.01, -0.153), MK.mat(Color(0.7, 0.7, 0.68), "", 0.25, 1.0, 1.0))
	# Pen.
	MK.cyl(self, 0.004, 0.004, 0.14, Vector3(-0.44, DESK_Y + 0.005, -0.55), MK.mat(Color(0.1, 0.15, 0.5), "", 0.3), 6, Vector3(90, 0, 70))
	logbook_interact = Interactable.new()
	logbook_interact.prompt = "Logbook"
	logbook_interact.add_box(Vector3(0.25, 0.03, 0.34), Vector3(0, 0.01, 0))
	lb.add_child(logbook_interact)


## A yellow legal pad and pencil between the phone and the logbook: your notes (N).
func _build_notepad() -> void:
	var pad := Node3D.new()
	pad.name = "Notepad"
	pad.position = Vector3(-1.05, DESK_Y, -0.5)
	pad.rotation_degrees = Vector3(0, -14, 0)
	add_child(pad)
	MK.box(pad, Vector3(0.15, 0.012, 0.22), Vector3(0, 0.006, 0), MK.mat(Color(0.95, 0.88, 0.42), "", 0.85))
	MK.box(pad, Vector3(0.153, 0.014, 0.025), Vector3(0, 0.007, -0.1), MK.mat(Color(0.7, 0.15, 0.12), "", 0.6))
	for i in 5:
		MK.box(pad, Vector3(0.11, 0.0005, 0.004), Vector3(0.005, 0.0125, -0.06 + i * 0.03), MK.mat(Color(0.3, 0.35, 0.6), "", 0.8))
	MK.cyl(pad, 0.004, 0.004, 0.15, Vector3(0.1, 0.006, 0.02), MK.mat(Color(0.85, 0.7, 0.2), "", 0.5), 6, Vector3(90, 20, 0))
	notepad_interact = Interactable.new()
	notepad_interact.prompt = "Notepad  (N)"
	notepad_interact.add_box(Vector3(0.18, 0.04, 0.25), Vector3(0, 0.015, 0))
	pad.add_child(notepad_interact)


var _steam: GPUParticles3D


func _build_mug() -> void:
	var mug := Node3D.new()
	mug.name = "Mug"
	mug.position = Vector3(-0.18, DESK_Y, -0.52)
	add_child(mug)
	var cer := MK.mat(Color(0.75, 0.2, 0.15), "", 0.35)
	# A hollow mug: an outer wall open at the top, an inner wall seen from inside, a rim and a floor,
	# with the coffee a little below the rim.
	var outer := MK.cyl(mug, 0.04, 0.038, 0.095, Vector3(0, 0.0475, 0), cer, 10)
	(outer.mesh as CylinderMesh).cap_top = false
	var inner_m := (cer.duplicate() as StandardMaterial3D)
	inner_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	inner_m.albedo_color = Color(0.88, 0.84, 0.78)   # glazed white inside
	var inner := MK.cyl(mug, 0.0345, 0.0325, 0.088, Vector3(0, 0.052, 0), inner_m, 10)
	(inner.mesh as CylinderMesh).cap_top = false
	(inner.mesh as CylinderMesh).cap_bottom = false
	MK.cyl(mug, 0.0325, 0.0325, 0.004, Vector3(0, 0.01, 0), inner_m, 10)       # the floor
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.0345
	tm.outer_radius = 0.0405
	tm.rings = 10
	tm.ring_segments = 4
	rim.mesh = tm
	rim.material_override = cer
	rim.position = Vector3(0, 0.095, 0)
	rim.scale = Vector3(1, 0.35, 1)
	mug.add_child(rim)
	MK.cyl(mug, 0.0335, 0.0335, 0.002, Vector3(0, 0.068, 0), MK.mat(Color(0.08, 0.04, 0.02), "", 0.05), 10)   # the coffee, below the rim
	MK.box(mug, Vector3(0.012, 0.06, 0.03), Vector3(0.05, 0.05, 0), cer)
	MK.box(mug, Vector3(0.02, 0.012, 0.03), Vector3(0.042, 0.075, 0), cer)
	MK.box(mug, Vector3(0.02, 0.012, 0.03), Vector3(0.042, 0.025, 0), cer)

	var steam := GPUParticles3D.new()
	_steam = steam
	steam.name = "Steam"
	steam.position = Vector3(0, 0.1, 0)
	steam.amount = 10
	steam.lifetime = 3.0
	steam.preprocess = 3.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.02
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.06
	pm.gravity = Vector3(0, 0.01, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 2.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.05
	pm.scale_min = 0.05
	pm.scale_max = 0.08
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 1.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.25, Color(1, 1, 1, 1))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	steam.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/steam.gdshader")
	q.material = sm
	steam.draw_pass_1 = q
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.visibility_aabb = AABB(Vector3(-0.3, -0.1, -0.3), Vector3(0.6, 0.8, 0.6))
	mug.add_child(steam)


## The hospital's staff newsletter, folded open on the desk between the mug and the keyboard. Hidden
## until someone hands it over (night three: Doris Fenn at the side window).
func _build_newsletter() -> void:
	newsletter = Node3D.new()
	newsletter.name = "Newsletter"
	newsletter.position = Vector3(0.13, DESK_Y, -0.56)
	newsletter.rotation_degrees = Vector3(0, -11, 0)
	newsletter.visible = false
	add_child(newsletter)
	var paper := MK.mat(Color(0.93, 0.92, 0.88), "", 0.9)
	MK.box(newsletter, Vector3(0.21, 0.002, 0.29), Vector3(0, 0.001, 0), paper)
	var ink := MK.mat(Color(0.12, 0.12, 0.14), "", 0.9)
	var grey := MK.mat(Color(0.45, 0.45, 0.47), "", 0.9)
	# A bold masthead, then columns of print.
	MK.box(newsletter, Vector3(0.17, 0.0005, 0.018), Vector3(0, 0.0025, -0.115), ink)
	for col in [-0.045, 0.045]:
		for i in 11:
			MK.box(newsletter, Vector3(0.075, 0.0005, 0.004), Vector3(col, 0.0025, -0.085 + i * 0.016), grey)
	MK.box(newsletter, Vector3(0.17, 0.0005, 0.003), Vector3(0, 0.0025, 0.13), grey)   # the footer line
	newsletter_interact = Interactable.new()
	newsletter_interact.prompt = "Staff newsletter"
	newsletter_interact.add_box(Vector3(0.22, 0.03, 0.3), Vector3(0, 0.01, 0))
	newsletter_interact.enabled = false
	newsletter.add_child(newsletter_interact)


## Put the newsletter on the desk (it drops into place).
func show_newsletter() -> void:
	if newsletter.visible:
		return
	newsletter.visible = true
	newsletter_interact.enabled = true
	newsletter.position.y = DESK_Y + 0.06
	create_tween().tween_property(newsletter, "position:y", DESK_Y, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Tonight's Gazette, folded in half, between the clipboard and the torch.
func _build_paper() -> void:
	paper = Node3D.new()
	paper.name = "Gazette"
	paper.position = Vector3(-0.19, DESK_Y, -0.785)
	paper.rotation_degrees = Vector3(0, 7, 0)
	add_child(paper)
	var sheet := MK.mat(Color(0.74, 0.71, 0.63), "", 0.95)
	var under := MK.mat(Color(0.62, 0.59, 0.52), "", 0.95)
	var ink := MK.mat(Color(0.1, 0.1, 0.11), "", 0.95)
	var grey := MK.mat(Color(0.42, 0.41, 0.39), "", 0.95)
	MK.box(paper, Vector3(0.372, 0.006, 0.262), Vector3(0.003, 0.003, 0.002), under)     # the pages underneath
	MK.box(paper, Vector3(0.37, 0.003, 0.26), Vector3(0, 0.0075, 0), sheet)
	MK.cyl(paper, 0.0045, 0.0045, 0.37, Vector3(0, 0.0045, 0.13), sheet, 6, Vector3(0, 0, 90))   # the fold
	MK.box(paper, Vector3(0.34, 0.0004, 0.0015), Vector3(0, 0.0092, -0.082), ink)
	for col in [-0.125, -0.042]:
		for i in 9:
			MK.box(paper, Vector3(0.074, 0.0004, 0.003), Vector3(col, 0.0092, -0.005 + i * 0.0145), grey)
	MK.box(paper, Vector3(0.155, 0.002, 0.11), Vector3(0.09, 0.0095, 0.045), grey)       # a photograph
	MK.box(paper, Vector3(0.151, 0.002, 0.035), Vector3(0.09, 0.0107, 0.081), ink)
	for t in [["Masthead", "The Ashford Gazette", 40, -0.105, "LiberationSerif-Bold"], ["Headline", "", 34, -0.078, "LiberationSerif-Bold"]]:
		var l := Label3D.new()
		l.name = t[0]
		l.text = t[1]
		l.font = load("res://assets/fonts/%s.ttf" % t[4])
		l.font_size = t[2]
		l.pixel_size = 0.0007
		l.outline_size = 0
		l.modulate = Color(0.07, 0.07, 0.08)
		l.shaded = true
		l.double_sided = false
		l.width = 480
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.line_spacing = -6.0
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if t[0] == "Masthead" else VERTICAL_ALIGNMENT_TOP
		l.position = Vector3(0, 0.0096, t[3])
		l.rotation_degrees.x = -90
		paper.add_child(l)
	paper_interact = Interactable.new()
	paper_interact.prompt = "Tonight's paper"
	paper_interact.add_box(Vector3(0.37, 0.03, 0.26), Vector3(0, 0.012, 0))
	paper.add_child(paper_interact)


## The headline you can read from the chair.
func set_paper(headline: String) -> void:
	(paper.get_node("Headline") as Label3D).text = headline


func _build_flashlight() -> void:
	var fl := Node3D.new()
	fl.name = "Flashlight"
	fl.position = Vector3(0.18, DESK_Y + 0.022, -0.9)
	fl.rotation_degrees = Vector3(0, 70, 0)
	add_child(fl)
	var black := MK.mat(Color(0.06, 0.06, 0.06), "metal", 0.4, 0.3, 0.4)
	MK.cyl(fl, 0.018, 0.018, 0.2, Vector3.ZERO, black, 8, Vector3(0, 0, 90))
	MK.cyl(fl, 0.028, 0.02, 0.05, Vector3(0.12, 0.006, 0), black, 8, Vector3(0, 0, 90))
	MK.cyl(fl, 0.024, 0.024, 0.003, Vector3(0.146, 0.006, 0), MK.mat(Color(0.8, 0.8, 0.7), "", 0.05, 1.0, 0.5), 8, Vector3(0, 0, 90))


func _process(delta: float) -> void:
	_t += delta
	# Screen glow breathes very slightly with the CRT's flicker.
	crt_light.light_energy = 0.12 + 0.006 * sin(_t * 59.0) + 0.008 * sin(_t * 7.3)
	# The coffee goes cold over the night: plenty of steam at 23:00, a thin wisp by 02:00, none by 03:30.
	if _steam:
		var hours_in := fposmod(NightClock.hours_f() - 23.0, 24.0)
		var warm := clampf(1.0 - hours_in / 3.5, 0.0, 1.0)
		_steam.emitting = warm > 0.04
		_steam.amount_ratio = maxf(warm, 0.1)


## The desktop (or terminal) took over the CRT: swap what the screen shows.
func _on_desktop_state(on: bool) -> void:
	if on:
		crt_screen_mat.set_shader_parameter("screen", desktop.get_texture())
		crt_screen_mat.set_shader_parameter("texel", Vector2(1.0 / DesktopOS.W, 1.0 / DesktopOS.H))
		crt_screen_mat.set_shader_parameter("brightness", 2.4)
		crt_screen_mat.set_shader_parameter("bloom", 0.3)
		crt_screen_mat.set_shader_parameter("scan_depth", 0.14)
		crt_screen_mat.set_shader_parameter("gamma", 1.6)
		crt_light.light_color = Color(0.75, 0.88, 1.0)
	else:
		crt_screen_mat.set_shader_parameter("screen", terminal.get_texture())
		crt_screen_mat.set_shader_parameter("texel", Vector2(1.0 / CRTTerminal.W, 1.0 / CRTTerminal.H))
		crt_screen_mat.set_shader_parameter("brightness", 2.2)
		crt_screen_mat.set_shader_parameter("bloom", 1.0)
		crt_screen_mat.set_shader_parameter("scan_depth", 0.3)
		crt_screen_mat.set_shader_parameter("gamma", 1.0)
		crt_light.light_color = Color(0.35, 1.0, 0.5)


## Where the pointer lands on the desktop picture, in desktop pixels (0..640, 0..480),
## accounting for the tube's curvature. Returns Vector2(-1e6, -1e6) if the ray misses the screen plane.
func screen_pixel(cam: Camera3D, pointer: Vector2) -> Vector2:
	var vp := cam.get_viewport()
	var sp := (pointer * 0.5 + Vector2(0.5, 0.5)) * Vector2(vp.size)
	var o := cam.project_ray_origin(sp)
	var d := cam.project_ray_normal(sp)
	var inv := crt.global_transform.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	if absf(ld.z) < 0.00001:
		return Vector2(-1e6, -1e6)
	var t := (SCREEN_CENTER.z - lo.z) / ld.z
	if t < 0.0:
		return Vector2(-1e6, -1e6)
	var h := lo + ld * t
	var uv := Vector2(h.x / SCREEN_SIZE.x + 0.5, 0.5 - (h.y - SCREEN_CENTER.y) / SCREEN_SIZE.y)
	# Same barrel distortion the CRT shader applies when it samples the picture.
	var c := uv * 2.0 - Vector2.ONE
	c += c * Vector2(c.y * c.y, c.x * c.x) * CRT_CURVATURE
	uv = c * 0.5 + Vector2(0.5, 0.5)
	return uv * Vector2(DesktopOS.W, DesktopOS.H)
