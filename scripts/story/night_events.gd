extends Node
## Night three on: the set pieces outside the booth (docs/design/night-three-lore.md).
##   - The night's required tasks (top right): they stay until done, night after night.
##   - The alarm car: a random parked car goes off, lights going mad. Nothing's wrong with it, but
##     there's a note by the door that says "DEALER" and names Baxter.
##   - Baxter by the payphone (after he's been asked about the note at the window): sell to him.
##   - The police walk-round with a torch, after the second or third car. You can talk to them.
##     From night four, if they pass a car with its boot open, they come and look in the hut.
##   - The Nite Stop sells a pick lock (2 coins, it can break).
##   - The old hut at the back of the lot, locked until you've got a pick lock. Inside: a box to keep
##     things in (everyone), and in co-op an old PC. Leave its door open and the police notice.
## The host runs all of it; guests get what they need to see through guest_event, and ask the host
## through remote_action.

const NightThree := preload("res://scripts/story/dialogs/night_three.gd")
const PersonModel := preload("res://scripts/world/person_model.gd")
const Haggle := preload("res://scripts/story/haggle.gd")
const G := -0.15                       ## the car park's ground
const PICK_LOCK_COST := 2
const PICK_BREAK_CHANCE := 0.3
const HUT_POS := Vector3(15.6, G, -39.4)
const HUT_BLOCK := Rect2(14.3, -40.6, 2.6, 2.4)
## Once it's open you can walk in: just its walls (with the doorway) and the desk are in the way.
const HUT_WALLS := [Rect2(14.3, -40.6, 2.6, 0.25), Rect2(14.3, -40.6, 0.25, 2.3), Rect2(16.65, -40.6, 0.25, 2.3),
	Rect2(14.3, -38.45, 0.85, 0.2), Rect2(16.1, -38.45, 0.8, 0.2), Rect2(14.9, -40.45, 1.4, 0.7)]
## The doorway, when the door's shut behind you.
const HUT_DOORWAY := Rect2(15.15, -38.45, 0.95, 0.2)
## The box in the hut (by the right-hand wall).
const HUT_BOX_BLOCK := Rect2(16.0, -39.33, 0.6, 0.45)
const PCStation := preload("res://scripts/world/pc_station.gd")
const Dialogs := preload("res://scripts/desktop/dialogs.gd")
const RadioMast := preload("res://scripts/world/radio_mast.gd")
const RadioLink := preload("res://scripts/story/radio_link.gd")
const WorkHands := preload("res://scripts/player/work_hands.gd")
const LinkSetup := preload("res://scripts/desktop/link_setup.gd")
const BAXTER_SPOT := Vector3(11.2, G, -41.8)   ## where Baxter waits: the back of the lot, near the old hut
const POLICE_PATH := [Vector3(-4.4, G, 6.0), Vector3(-4.4, G, -16.8), Vector3(17.0, G, -16.8), Vector3(17.0, G, -34.0),
	Vector3(-6.0, G, -34.0), Vector3(-6.0, G, -16.8), Vector3(-4.4, G, -16.8), Vector3(-4.4, G, 6.0)]

var story
var world
var hud
var _tick := 0.0

# ------------------------------------------------------------------ tasks
## [id, text]. Each one is ticked off once, for good (kept in the save).
const TASKS := [
	["t_ids", "Inspect IDs and plates at the window (3 cars)"],
	["t_calls", "Take the call that adds someone to the list"],
	["t_doc", "Get the printed sheet with the web address and IP"],
	["t_lock", "Buy a pick lock at the Nite Stop (2 coins)"],
]
var _done := {}


func setup(p_story) -> void:
	story = p_story
	world = story.world
	hud = story.hud
	if SaveGame.story("dealer_note"):
		story.flags["dealer_note"] = true
	_build_shop()
	_build_hut()
	_setup_radio()
	owners = Owners.new()
	owners.name = "Owners"
	add_child(owners)
	owners.setup(story, world, hud)
	nerves = Nerves.new()
	nerves.name = "Nerves"
	add_child(nerves)
	nerves.setup(story)


func task_open(id: String) -> bool:
	return not _done.has(id) and not SaveGame.story("task_" + id)


func add_tasks() -> void:
	for t in TASKS:
		if task_open(t[0]):
			hud.add_objective(t[0], t[1])
	if Net.active() and task_open("t_lookout"):     # (somebody has to be out there to see them: co-op)
		hud.add_objective("t_lookout", "Keep a lookout: radio in when you see the police ({radio})")
	if task_open("t_hut"):
		hud.add_objective("t_hut", "Look round the old hut at the back of the lot")


func task_done(id: String) -> void:
	if not task_open(id) or story.guest:
		return
	_done[id] = true
	SaveGame.set_story("task_" + id)
	hud.complete_objective(id)


func _process(delta: float) -> void:
	_radio_frame(delta)
	_alarm_frame(delta)
	_smoke_frame(delta)
	_police_frame(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	# The hut: anyone walking up to it has had a look round.
	if hut and task_open("t_hut") and story.roam and story.roam.outside:
		var cam: Node3D = story.camera
		if Vector2(cam.global_position.x - HUT_POS.x, cam.global_position.z - HUT_POS.z).length() < 6.0:
			if story.guest:
				Net.request("hut_seen")
				_done["t_hut"] = true
			else:
				task_done("t_hut")
	if story.guest:
		return
	if task_open("t_ids"):
		var n := 0
		for r in story.results:
			if r.checked and r.get("plate_seen", false):
				n += 1
		if n >= 3:
			task_done("t_ids")
	if task_open("t_doc") and world.props.newsletter and world.props.newsletter.visible:
		task_done("t_doc")


# ------------------------------------------------------------------ the alarm car
var alarm_car: CarModel
var _alarm_t := 0.0
var _alarm_on := false
var _alarm_snd: AudioStreamPlayer3D
var _alarm_lights: Array = []    ## [OmniLight3D front, OmniLight3D rear, SpotLight3D x2]
var _alarm_glow: Array = []      ## [material, normal energy]
var _note: Node3D


## Host: a random parked car goes off. (Guests are told which one.)
func start_alarm() -> void:
	var cars: Array = world.lot.cars.filter(func(c): return c is CarModel)
	if cars.is_empty():
		return
	var i := randi() % cars.size()
	_alarm_go(i)
	Net.send("n3_alarm", [i])
	hud.add_objective("t_note", "Find out why that car alarm went off")
	await story._wait(75.0)
	if _alarm_on:   # nobody came: it gives up on its own (the note's still there)
		_alarm_stop()
		Net.send("n3_alarm_off")


func _alarm_go(i: int) -> void:
	alarm_car = world.lot.cars[i]
	_alarm_on = true
	_alarm_t = 0.0
	var horn := load("res://assets/audio/car_alarm.ogg") as AudioStreamOggVorbis
	horn.loop = true
	_alarm_snd = AudioStreamPlayer3D.new()
	_alarm_snd.stream = horn
	_alarm_snd.bus = "Outside"
	_alarm_snd.unit_size = 9.0
	_alarm_snd.volume_db = 0.0
	_alarm_snd.max_distance = 120.0
	alarm_car.add_child(_alarm_snd)
	_alarm_snd.play()
	# Lights: amber hazards at both ends, the headlamps strobing on the wet tarmac.
	for z in [alarm_car.S.f + 0.3, alarm_car.S.r - 0.3]:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.55, 0.12)
		o.omni_range = 8.0
		o.omni_attenuation = 1.2
		o.light_energy = 0.0
		o.position = Vector3(0, 0.7, z)
		alarm_car.add_child(o)
		_alarm_lights.append(o)
	for hp in alarm_car.head_points:
		var sp := SpotLight3D.new()
		sp.light_color = Color(1.0, 0.95, 0.85)
		sp.spot_range = 20.0
		sp.spot_angle = 28.0
		sp.spot_attenuation = 0.8
		sp.light_energy = 0.0
		sp.position = hp
		sp.rotation_degrees = Vector3(-11, 180, 0)
		alarm_car.add_child(sp)
		_alarm_lights.append(sp)
	var spill := OmniLight3D.new()   # white light thrown back over the bonnet and the tarmac
	spill.light_color = Color(0.95, 0.95, 1.0)
	spill.omni_range = 5.0
	spill.light_energy = 0.0
	spill.position = Vector3(0, 0.9, alarm_car.S.f + 0.9)
	alarm_car.add_child(spill)
	_alarm_lights.append(spill)
	var rear := OmniLight3D.new()
	rear.light_color = Color(1.0, 0.1, 0.05)
	rear.omni_range = 3.5
	rear.light_energy = 0.0
	rear.position = alarm_car.rear_point + Vector3(0, 0, -0.3)
	alarm_car.add_child(rear)
	_alarm_lights.append(rear)
	_alarm_glow = [[alarm_car.amber_mat, alarm_car.amber_mat.emission_energy_multiplier],
		[alarm_car.head_mat, alarm_car.head_mat.emission_energy_multiplier],
		[alarm_car.tail_mat, alarm_car.tail_mat.emission_energy_multiplier]]
	# Something to click once you're out there.
	var it := Interactable.new()
	it.outdoor = true   # used from the car park
	it.name = "AlarmCheck"
	it.prompt = "Check the car (the alarm's going)"
	it.add_box(Vector3(alarm_car.S.w * 2.2, 1.5, (alarm_car.S.f - alarm_car.S.r) * 0.7), Vector3(0, 0.75, (alarm_car.S.f + alarm_car.S.r) * 0.5))
	alarm_car.add_child(it)
	it.activated.connect(_on_check_car)
	hud.notify("A car alarm is going off out in the lot.", 5.0)


## Flashing, in time with the siren's four parts (car_alarm.ogg, 6.9 s): rising whoops (the headlamps
## wig-wag), a warble (everything flashes with it), a slow wail (slow wig-wag), then horn honks (the
## lot flashes with each honk). The amber hazards blink twice a second the whole time. Nothing here
## flashes more than three times a second: faster than that can set off a seizure.
const ALARM_LOOP := 6.9


func _alarm_frame(delta: float) -> void:
	if not _alarm_on or alarm_car == null:
		return
	_alarm_t += delta
	var pos := fmod(_alarm_t, ALARM_LOOP)
	var hazard := fmod(_alarm_t, 0.5) < 0.26
	var horn := true
	var left := true
	var right := true
	if pos < 2.0:                        # whoops
		left = fmod(pos, 0.5) < 0.25
		right = not left
	elif pos < 3.8:                      # warble: all together
		horn = fmod(pos - 2.0, 0.36) < 0.18
		left = horn
		right = horn
	elif pos < 5.0:                      # wail: slow wig-wag
		left = fmod(pos - 3.8, 0.6) < 0.3
		right = not left
	else:                                # honks
		horn = fmod(pos - 5.0, 0.38) < 0.22
		left = horn
		right = horn
	(_alarm_lights[0] as Light3D).light_energy = 6.0 if hazard else 0.0
	(_alarm_lights[1] as Light3D).light_energy = 6.0 if hazard else 0.0
	var heads := _alarm_lights.size() - 4   # the headlamp spots sit between the hazards and the spill
	for k in heads:
		var on := left if k % 2 == 0 else right
		(_alarm_lights[2 + k] as Light3D).light_energy = 16.0 if on else 0.0
	(_alarm_lights[-2] as Light3D).light_energy = (2.6 if left and right else 1.4) if horn else 0.0
	(_alarm_lights[-1] as Light3D).light_energy = 3.0 if horn else 0.0
	(_alarm_glow[0][0] as StandardMaterial3D).emission_energy_multiplier = 12.0 if hazard else 0.1
	(_alarm_glow[1][0] as StandardMaterial3D).emission_energy_multiplier = 9.0 if (left or right) and horn else 0.0
	(_alarm_glow[2][0] as StandardMaterial3D).emission_energy_multiplier = 6.0 if horn else 0.4


func _alarm_stop() -> void:
	if not _alarm_on:
		return
	_alarm_on = false
	if is_instance_valid(_alarm_snd):
		_alarm_snd.queue_free()
	for l in _alarm_lights:
		if is_instance_valid(l):
			l.queue_free()
	_alarm_lights.clear()
	for g in _alarm_glow:
		(g[0] as StandardMaterial3D).emission_energy_multiplier = g[1]
	if story.flags.get("dealer_note", false):   # you've read it already: there's nothing left to find out
		hud.complete_objective("t_note")
	_drop_note()


func _on_check_car() -> void:
	if story.roam == null or not story.roam.outside:
		hud.notify("You'd have to go outside for that.", 3.0)
		return
	var it := alarm_car.get_node_or_null("AlarmCheck")
	if it:
		it.queue_free()
	if story.guest:
		Net.request("n3_check_car")
	else:
		_check_car()
	hud.say("", "(Nothing wrong with it. No broken glass, nobody about. Just a cheap alarm.)", 4.0)


func _check_car() -> void:
	_alarm_stop()
	Net.send("n3_alarm_off")
	if _note:
		hud.notify("There's a folded note on the ground by the driver's door.", 5.0)


## The note, on the wet tarmac by the driver's door (until someone picks it up).
func _drop_note() -> void:
	if _note or alarm_car == null or story.flags.get("dealer_note", false):
		return
	_note = Node3D.new()
	alarm_car.add_child(_note)
	_note.position = Vector3(-alarm_car.S.w - 0.45, 0.012, alarm_car.S.f * 0.2)
	_note.rotation_degrees.y = 23.0
	var paper := MK.emissive(Color(0.92, 0.9, 0.82), 0.25, Color(0.9, 0.88, 0.8))
	MK.box(_note, Vector3(0.15, 0.006, 0.1), Vector3.ZERO, paper)
	var it := Interactable.new()
	it.outdoor = true   # used from the car park
	it.prompt = "Pick up the note"
	it.add_box(Vector3(0.6, 0.4, 0.6), Vector3(0, 0.15, 0))
	_note.add_child(it)
	it.activated.connect(_read_note)


func _read_note() -> void:
	if story.inspect.is_open:
		return
	world.ambience.play_ui("paper", -12.0)
	story.inspect.show_print("A FOLDED NOTE", "[b]DEALER[/b]\n\nBAXTER. Medical Records.\n\nBack of the lot, by the fence. Most nights.\nCash only. No names. Don't ring the ward.", "(Damp, written in biro. Somebody dropped it in a hurry.)")
	if story.guest:
		Net.request("n3_note")
	else:
		found_note(story.local_player_id)


## Host: the dealer note is found (by `who`, who writes it down).
func found_note(who: int) -> void:
	if story.flags.get("dealer_note", false):
		return
	story.flags["dealer_note"] = true
	SaveGame.set_story("dealer_note")
	story.note_for(who, "Note by the alarm car: 'DEALER - BAXTER, Medical Records. Back of the lot, by the fence.'")
	if is_instance_valid(_note):
		_note.queue_free()
	Net.send("n3_note_gone")
	hud.complete_objective("t_note")
	hud.tip("dealer_note", "Baxter's on tonight's list. If he turns up, you could bring the note up at the window.")


# ------------------------------------------------------------------ Baxter at the back fence
var baxter: Node3D
var _baxter_busy := false
var _baxter_sells := false
var haggle: RefCounted            ## host: tonight's Baxter: his mood, what he's after, and how he's taking it
var _mood := "steady"             ## everyone: how he stands and smokes
var _baxter_go := false           ## he's had enough, and he's off
var _baxter_visit := 0
var test_mood := ""               ## testing: --mood=greedy (and the testing menu)
var test_want := ""


## Host: how he is tonight. If somebody's sold his file, or written to him about it, he's in a state for a night.
func _tonights_baxter() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	var first_time: bool = not SaveGame.story("baxter_deal")
	var mood: String = Haggle.tonight(r, first_time, SaveGame.story("baxter_mood", ""))
	var hello: String = Haggle.FIRST if first_time else ""
	var mark: String = story.back_room._marks.get("baxter", "") if story.back_room else ""
	if mark in ["sold", "paid"] and SaveGame.story("baxter_mark", "") != mark:
		SaveGame.set_story("baxter_mark", mark)
		mood = "jumpy"
		hello = Haggle.SOLD_HELLO if mark == "sold" else Haggle.PAID_HELLO
	if test_mood != "":
		mood = test_mood
		hello = ""
	haggle = Haggle.new()
	var want: String = SaveGame.story("baxter_want", "")
	var asked: bool = want != ""            # (he told you last time)
	if want == "" and not first_time:
		want = haggle.next_want()
	if test_want != "":
		want = test_want
	haggle.setup(mood, want, int(SaveGame.story("baxter_trust", 0)), hello)
	if want != "":
		haggle.say += "  " + ("Did you find %s?" if asked else "You've not come across %s, have you? Somebody's asking.") % BootItems.info(want)[0]
	SaveGame.set_story("baxter_mood", mood)
	_told_want = false


var _told_want := false


## Host: what he'd like you to look out for by next time.
func _baxter_next(who: int) -> void:
	if _told_want or haggle.stage != "done":
		return
	_told_want = true
	var w: String = haggle.next_want()
	SaveGame.set_story("baxter_want", w)
	var name: String = BootItems.info(w)[0]
	await hud.say("Baxter", "Oh, and I've somebody asking for %s. If you come across one. I'll see you right." % name, 4.0)
	story.note_for(who, "Baxter: he's after %s. He'll pay well over the odds for it" % name)
	story._tell(who, "Baxter wants %s next time." % name, 5.0)


## Host: is there a policeman close enough to see who he's talking to?
func copper_near() -> bool:
	return is_instance_valid(police) and Vector2(police.global_position.x - BAXTER_SPOT.x, police.global_position.z - BAXTER_SPOT.z).length() < 12.0


## Host: Baxter waits at the back fence. `deal` = he already knows you (later nights): straight to selling.
func baxter_outside(deal: bool, stay := 170.0) -> void:
	if is_instance_valid(baxter):
		return
	_tonights_baxter()
	_baxter_go = false
	_baxter_visit += 1
	var visit_no := _baxter_visit
	_spawn_baxter(deal, haggle.mood)
	Net.send("n3_baxter", [deal, haggle.mood])   # everyone sees him, and any guard can walk up and sell
	var left := stay
	while left > 0.0 and not _baxter_go and not story.ending:
		await story._wait(1.0)
		left -= 1.0
	while _baxter_busy:   # not while someone's mid-deal
		await story._wait(1.0)
	if visit_no == _baxter_visit:
		_baxter_gone()


func _baxter_gone() -> void:
	if is_instance_valid(baxter):
		baxter.queue_free()
		baxter = null
		Net.send("n3_baxter_gone")


## Everyone: Baxter by the payphone (just the figure; the host runs the talking).
func _spawn_baxter(deal: bool, mood := "steady") -> void:
	if is_instance_valid(baxter):
		return
	_mood = mood
	var bd: Dictionary = NightThree.baxter(story.ARRIVALS)
	# A records clerk, not a porter: shabby mac over a cardigan, no cap, grey and unwell.
	baxter = PersonModel.build({"coat": "mid", "top": Color(0.42, 0.38, 0.3), "cardigan": Color(0.3, 0.26, 0.22),
		"trousers": Color(0.22, 0.22, 0.24), "shoes": Color(0.12, 0.09, 0.07), "skin": bd.get("skin", Color(0.86, 0.8, 0.72)),
		"hair": bd.get("hair", Color(0.45, 0.42, 0.4)), "hair_style": "short", "scarf": Color(0.35, 0.3, 0.32), "smoking": true}, "")
	baxter.name = "Baxter"
	world.add_child(baxter)
	baxter.global_position = BAXTER_SPOT   # the back of the lot, by the fence, in the dark
	baxter.rotation.y = 0.35               # facing out over the lot
	# The cigarette's in his hand (person_model's smoking arm): a glowing tip that flares when he
	# draws on it, a faint orange light so you can spot him from the booth, and smoke.
	var cig: Node3D = baxter.find_child("Cig", true, false)
	_ember_mat = MK.emissive(Color(1.0, 0.4, 0.1), 3.0)
	MK.box(cig, Vector3(0.016, 0.016, 0.014), Vector3(0, 0, 0.076), _ember_mat)
	_ember = OmniLight3D.new()
	_ember.light_color = Color(1.0, 0.45, 0.15)
	_ember.omni_range = 1.5
	_ember.light_energy = 0.3
	_ember.position = Vector3(0, 0, 0.1)
	cig.add_child(_ember)
	_wisp = _smoke(0.6, 6, 0.012)   # a thin wisp off the tip, all the time
	_wisp.position = Vector3(0, 0.01, 0.08)
	cig.add_child(_wisp)
	_puff = _smoke(1.0, 14, 0.035)   # the breath he blows out
	_puff.emitting = false
	_puff.one_shot = true
	_puff.explosiveness = 0.6
	_puff.position = Vector3(0, 1.6, 0.16)
	_puff.direction = Vector3(0.3, 0.4, 1.0)
	_puff.initial_velocity_min = 0.25
	_puff.initial_velocity_max = 0.45
	baxter.add_child(_puff)
	_smoke_t = 0.0
	_baxter_sells = deal
	var it := Interactable.new()
	it.outdoor = true   # used from the car park
	it.prompt = "Talk to Baxter"
	it.add_box(Vector3(0.8, 1.9, 0.8), Vector3(0, 0.95, 0))
	baxter.add_child(it)
	it.activated.connect(_on_baxter)
	it.key_used.connect(_baxter_id)
	it.prompt = "Talk to Baxter   (E: ask for his ID)"
	hud.notify("Someone's smoking in the dark at the back of the lot, by the fence. Baxter.", 6.0)


var _ember_mat: StandardMaterial3D
var _ember: OmniLight3D
var _wisp: CPUParticles3D
var _puff: CPUParticles3D
var _smoke_t := 0.0


## Soft grey smoke that drifts up and fades.
func _smoke(life: float, amount: int, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life * 2.5
	var q := QuadMesh.new()
	q.size = Vector2(size, size) * 4.0
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.75, 0.75, 0.78, 0.35)
	q.material = m
	p.mesh = q
	p.direction = Vector3(0, 1, 0)
	p.spread = 18.0
	p.gravity = Vector3(0.05, 0.12, 0)
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.08
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.2))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.5))
	g.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	p.local_coords = false
	return p


## Baxter smokes: every few seconds he lifts it to his lips, the tip flares, he lowers it and
## blows the smoke out.
func _smoke_frame(delta: float) -> void:
	if not is_instance_valid(baxter) or _ember_mat == null:
		return
	_smoke_t += delta
	# You can see what sort of night he's having from across the lot: how often he drags on it, and whether
	# he can keep still.
	var m: Dictionary = Haggle.MOODS[_mood]
	var c := fmod(_smoke_t, float(m.smoke))
	var shake: float = m.shake
	baxter.position.x = BAXTER_SPOT.x + sin(_smoke_t * 31.0) * 0.004 * shake
	baxter.rotation.z = sin(_smoke_t * 1.1) * 0.03 * shake
	if _mood == "jumpy":                # looking over both shoulders
		baxter.rotation.y = 0.35 + 0.9 * signf(sin(_smoke_t * 0.9)) * smoothstep(0.55, 0.8, absf(sin(_smoke_t * 0.9)))
	elif _mood == "desperate":          # up and down
		baxter.position.z = BAXTER_SPOT.z + sin(_smoke_t * 0.8) * 0.35
	var t := 0.0
	if c < 0.7:
		t = c / 0.7                    # up to his mouth
	elif c < 2.0:
		t = 1.0                        # drawing on it
	elif c < 2.7:
		t = 1.0 - (c - 2.0) / 0.7      # down again
	PersonModel.pose_smoke(baxter, t)
	var draw := 1.0 if c >= 0.8 and c < 2.0 else 0.0
	var flicker := 0.85 + 0.15 * sin(_smoke_t * 23.0) * sin(_smoke_t * 7.0)
	_ember_mat.emission_energy_multiplier = lerpf(2.5, 9.0, draw) * flicker
	_ember.light_energy = lerpf(0.25, 0.8, draw) * flicker
	if c >= 2.8 and c - delta < 2.8:
		_puff.restart()                # blows it out


## E on Baxter: his ID card, the same check as at the window.
func _baxter_id() -> void:
	if story.roam == null or not story.roam.outside or not is_instance_valid(baxter) or story.inspect.is_open:
		return
	var bd: Dictionary = NightThree.baxter(story.ARRIVALS)
	hud.say("Baxter", "My ID? ...Fine. Here. Don't wave it about.", 2.5)
	story.inspect.show_id(bd, story.list_now, story.date_text, bd.reg, story.notes)
	await story.inspect.closed


func _on_baxter() -> void:
	if story.roam == null or not story.roam.outside or not is_instance_valid(baxter):
		return
	if story.guest:
		Net.request("n3_baxter_talk")
	else:
		baxter_talk(story.local_player_id)


## Host: guard `who` talks to Baxter (and maybe sells him things from the shared crate).
func baxter_talk(who: int) -> void:
	if _baxter_busy or not is_instance_valid(baxter):
		return
	_baxter_busy = true
	if story.journal:
		story.journal.met(NightThree.baxter(story.ARRIVALS))
	var me: bool = who == story.local_player_id
	if me:
		story.camera.blocked = true
	await _baxter_cb(who)
	if copper_near():
		await hud.say("Baxter", Haggle.COPPER, 2.5)
	elif _baxter_sells:
		await _haggle_with(who)
	else:
		var sellable := SaveGame.stash().filter(func(id): return not BootItems.is_story(id))
		await story.talk(NightThree.baxter_payphone(not sellable.is_empty()), who)
		if story.flags.get("baxter_sell", false) or story.flags.get("baxter_deal", false):
			SaveGame.set_story("baxter_deal")
		if story.flags.get("baxter_sell", false):
			await _haggle_with(who)
		_baxter_sells = SaveGame.story("baxter_deal")
	if me:
		story.camera.blocked = false
	_baxter_busy = false


func _haggle_with(who: int) -> void:
	await story.sell_from_crate("Baxter", who)
	await _baxter_next(who)
	if haggle.mood == "jumpy" and haggle.stage == "gone":   # he meant it
		_baxter_go = true
		hud.notify("Baxter's gone.", 4.0)


var _cb_offered := false          ## he only brings the CB set up once a night


## Host: he's got a CB set, if the huts still need one (co-op, night four on). Cheaper than the shop's.
func _baxter_cb(who: int) -> void:
	if not Net.active() or _cb_offered or story.night < RADIO_SHOP_NIGHT or kits_needed() == 0:
		return
	_cb_offered = true
	story.flags["cb_deal"] = false
	await story.talk(NightThree.baxter_cb(RADIO_BAXTER_COST), who)
	if not story.flags.get("cb_deal", false):
		return
	if story.money < RADIO_BAXTER_COST:
		_cb_offered = false
		await hud.say("Baxter", "Come back when you've got the money, then.", 2.5)
		return
	story.money -= RADIO_BAXTER_COST
	story.spent_tonight += RADIO_BAXTER_COST
	hud.set_money(story.money)
	story.add_risk(RADIO_BAXTER_RISK)
	give(who, "radio_kit")
	story._tell(who, "A CB radio and aerial (-%d, +%d%% risk: it's stolen). One goes on the back of the booth, one on the side of the old hut." % [RADIO_BAXTER_COST, RADIO_BAXTER_RISK], 6.0)


const Nerves := preload("res://scripts/story/nerves.gd")
var nerves: Node          ## your heart, when somebody's about to see (each machine its own)

const Fox := preload("res://scripts/world/fox.gd")
var fox: Node3D

## Some nights, once it's gone midnight and it isn't tipping down, a fox comes through. (Host.)
func run_fox() -> void:
	if randf() < 0.35:
		return
	await story._wait(randf_range(90.0, 420.0))
	while not story.ending and not story._shift_done:
		var h := NightClock.hours_f()
		if h < 5.5 and Weather.rain < 0.6 and _quiet():
			send_fox(randi() % Fox.WAYS.size(), randf() < 0.5)
			return
		await story._wait(8.0)


## Nobody driving in or out.
func _quiet() -> bool:
	for c in get_tree().get_nodes_in_group("splash_car"):
		if c.get("state") in ["approach", "entering", "leaving", "moving"]:
			return false
	return true


func send_fox(way: int, backwards: bool) -> void:
	if is_instance_valid(fox):
		return
	Net.send("fox", [way, backwards])
	_fox_here(way, backwards)


func _fox_here(way: int, backwards: bool) -> void:
	fox = Fox.new()
	world.add_child(fox)
	fox.setup(story, clampi(way, 0, Fox.WAYS.size() - 1), backwards)


const Owners := preload("res://scripts/story/owners.gd")
var owners: Node          ## people coming back to their cars (night four on)


# ------------------------------------------------------------------ the police walk-round
var police: Node3D
var _path: Array = []
var _police_wait := false
var _diverted := false
var _police_torch: SpotLight3D


## Everyone: an officer walks the lot with a torch, then leaves the way he came.
func police_walk(quiet := false) -> void:
	if is_instance_valid(police):
		return
	police = PersonModel.build({"coat": "long", "top": Color(0.06, 0.07, 0.12), "trousers": Color(0.06, 0.07, 0.1),
		"shoes": Color(0.03, 0.03, 0.03), "skin": Color(0.86, 0.7, 0.6), "hair": Color(0.2, 0.15, 0.1),
		"hair_style": "cap", "cap": Color(0.04, 0.05, 0.1), "vest": Color(0.75, 0.8, 0.2)}, "")
	police.name = "Police"
	police.add_to_group("splashers")
	world.add_child(police)
	_path = POLICE_PATH.duplicate()
	police.global_position = _path.pop_front()
	_police_torch = SpotLight3D.new()
	_police_torch.light_color = Color(1.0, 0.93, 0.78)
	_police_torch.spot_range = 14.0
	_police_torch.spot_angle = 18.0
	_police_torch.light_energy = 3.0
	_police_torch.shadow_enabled = false
	_police_torch.position = Vector3(0.28, 1.25, 0.25)
	_police_torch.rotation_degrees = Vector3(-18, 180, 0)
	police.add_child(_police_torch)
	# The torch itself, and reflective bands on his coat, so he shows up in the dark.
	MK.box(police, Vector3(0.06, 0.06, 0.2), Vector3(0.28, 1.22, 0.2), MK.mat(Color(0.1, 0.1, 0.1), "", 0.4))
	MK.box(police, Vector3(0.05, 0.05, 0.01), Vector3(0.28, 1.22, 0.305), MK.emissive(Color(1.0, 0.95, 0.8), 6.0))
	var band := MK.emissive(Color(0.85, 0.9, 0.85), 0.5, Color(0.7, 0.75, 0.7))
	for y in [0.95, 1.3]:
		MK.box(police, Vector3(0.5, 0.05, 0.32), Vector3(0, y, 0), band)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.95, 0.85)
	glow.omni_range = 2.2
	glow.light_energy = 0.35
	glow.position = Vector3(0.2, 1.3, 0.45)
	police.add_child(glow)
	var it := Interactable.new()
	it.outdoor = true   # used from the car park
	it.prompt = "Talk to the officer"
	it.add_box(Vector3(0.9, 1.9, 0.9), Vector3(0, 0.95, 0))
	police.add_child(it)
	it.activated.connect(_on_police)
	_diverted = false
	_peer_t = 0.0
	_peered = false
	world.ambience.play_at("police_radio", police.global_position + Vector3(0, 1.3, 0), -4.0, "Outside", 5.0)
	if not story.guest:
		Net.send("n3_police")
		if quiet:
			return
		hud.notify("A police officer is walking through the lot with a torch.", 5.0)
		hud.tip("police", "The police walk the lot now and then. You can go out and talk to them. Don't let them see anything they shouldn't.")


func _police_frame(delta: float) -> void:
	if not is_instance_valid(police) or _police_wait:
		return
	if _path.is_empty():
		if _diverted:
			return
		police.queue_free()
		police = null
		return
	if _peer(delta):
		return
	var p := police.global_position
	var to: Vector3 = _path[0] - p
	to.y = 0.0
	if to.length() < 0.2:
		_police_next()
		return
	var dir := _steer(p, to.normalized())
	if dir == Vector3.ZERO:   # boxed in: wait a moment, then give up on this waypoint
		_stuck += delta
		if _stuck > 4.0:
			_stuck = 0.0
			_police_next()
		return
	_stuck = 0.0
	# Going round and round something without getting any nearer: give up on this waypoint too.
	if to.length() < _nearest - 0.05 or _aim != _path[0]:
		_nearest = to.length()
		_aim = _path[0]
		_no_nearer = 0.0
	else:
		_no_nearer += delta
		if _no_nearer > 9.0:
			_no_nearer = 0.0
			_police_next()
			return
	police.global_position += dir * 1.2 * delta
	police.basis = police.basis.slerp(Basis.looking_at(-dir, Vector3.UP), minf(1.0, delta * 6.0))
	var phase := Time.get_ticks_msec() * 0.007
	_police_phase += delta * 1.2 / 0.7 * PI
	Gait.walk(police, _police_phase, 0.85)
	# The torch sweeps from side to side.
	_police_torch.rotation_degrees.y = 180.0 + sin(phase * 0.23) * 25.0
	# Night four on: an open boot nearby brings him over to the hut.
	if not story.guest and not _diverted and story.night >= 4 and _open_boot_near(police.global_position, 6.0):
		_diverted = true
		Net.send("n3_police_divert")
		_divert()
	# The old hut, standing open (it's been picked): he goes and has a look.
	if not story.guest and not _diverted and not _hut_checked and SaveGame.story("hut_open") and not SaveGame.story("hut_shut") \
			and Vector2(p.x - HUT_POS.x, p.z - HUT_POS.z).length() < 9.0:
		_hut_checked = true
		_diverted = true
		_search_hut = true
		_path = [Vector3(15.65, G, -36.4), Vector3(15.65, G, -37.9)]
		Net.send("n3_police_hut")
		hud.notify("The officer's spotted the old hut's door standing open. He's going to look inside.", 6.0)


## On to the next bit of his round. At the end of a detour: in he goes for a look.
## On his way past, he stops and shines his torch in at the side window. (Every machine does it at the same
## place on the same path, so there's nothing to send.) True while he's doing it.
const PEER := 3.6            ## seconds
var _peer_t := 0.0
var _glare: MeshInstance3D
var _peered := false

func _peer(delta: float) -> bool:
	var p := police.global_position
	if not _peered and not _diverted and p.z < 0.6 and p.z > -1.4 and absf(p.x + 4.4) < 1.4:
		_peered = true
		for c in get_tree().get_nodes_in_group("splash_car"):
			if absf((c as Node3D).global_position.z) < 5.0 and absf((c as Node3D).global_position.x) < 6.5:
				return false          # (there's a car in the way)
		_peer_t = PEER
		world.ambience.play_at("police_radio", p + Vector3(0, 1.3, 0), -9.0, "Outside", 4.0)
	if _peer_t <= 0.0:
		return false
	_peer_t -= delta
	Gait.stand(police)
	var hut_at: Vector3 = world.booth.global_position
	var d := hut_at + Vector3(0, 0, 0.1) - p
	police.rotation.y = lerp_angle(police.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 6.0))
	# In at one end of the glass, along the back wall, and down over the desk.
	var k := smoothstep(0.0, 1.0, 1.0 - _peer_t / PEER)
	var spot := hut_at + Vector3(0.4, lerpf(1.75, 0.85, k * k), lerpf(1.3, -0.9, k))
	_police_torch.look_at(spot, Vector3.UP)
	_police_torch.light_energy = 11.0
	# The glare of it, worst as it goes across you.
	if _glare == null or not is_instance_valid(_glare):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/glow_sprite.gdshader")
		m.set_shader_parameter("color", Color(1.0, 0.94, 0.78))
		m.set_shader_parameter("intensity", 1.5)
		_glare = MK.quad(police, Vector2(1.5, 1.5), Vector3(0.28, 1.24, 0.42), m)
		_glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cam: Camera3D = get_viewport().get_camera_3d()
	var on_you := 0.0
	if cam:
		on_you = clampf(((-_police_torch.global_basis.z).dot((cam.global_position - _police_torch.global_position).normalized()) - 0.8) * 5.0, 0.0, 1.0)
	(_glare.material_override as ShaderMaterial).set_shader_parameter("flicker", 0.35 + 1.1 * on_you)
	_glare.visible = _peer_t > 0.0
	if _peer_t <= 0.0:
		_police_torch.rotation_degrees = Vector3(-18, 180, 0)
		_police_torch.light_energy = 3.0
	return true


func _police_next() -> void:
	_path.pop_front()
	if _path.is_empty() and _diverted and not story.guest:
		if _at_the_pc:
			_pc_search()
		elif _search_hut:
			_police_search_hut()
		else:
			_police_search()


var _stuck := 0.0
var _aim := Vector3.ZERO      ## the waypoint he's making for, how near he's got, and how long since he got nearer
var _nearest := 0.0
var _no_nearer := 0.0
var _police_phase := 0.0
const Gait := preload("res://scripts/world/gait.gd")
var _hut_checked := false   ## he only looks in the hut once a night
var _search_hut := false    ## where he's diverted to: the old hut (true) or the booth


## Walk round things instead of through them: try the straight line first, then fan out either side
## until a step that way is clear (cars, the booth, the payphone, the bin, the hut...).
func _steer(p: Vector3, want: Vector3) -> Vector3:
	for ang in [0.0, 25.0, -25.0, 50.0, -50.0, 80.0, -80.0, 115.0, -115.0]:
		var d := want.rotated(Vector3.UP, deg_to_rad(ang))
		var ok := true
		for step in [0.35, 0.8]:
			if not _walkable(p + d * step):
				ok = false
				break
		if ok:
			return d
	return Vector3.ZERO


func _walkable(p: Vector3) -> bool:
	var roam = story.roam
	if roam == null:
		return true
	var q := Vector2(p.x, p.z)
	for r in roam.LOT_BLOCKERS + roam.extra_blockers:
		if (r as Rect2).grow(0.3).has_point(q):
			return false
	for c in roam._cars():
		if roam._in_car(c, q, 0.3):
			return false
	return true   # (no edge-of-the-lot check: he walks in from the road)


## His way to the booth's back door: past the front window, then round the far side of the payphone (there's no
## room between the booth and the bin).
func _to_booth() -> Array:
	return [Vector3(police.global_position.x, G, -6.0), Vector3(5.6, G, -6.0), Vector3(5.6, G, 3.2), Vector3(0.9, G, 3.2)]


func _divert() -> void:
	_diverted = true
	_path = _to_booth()
	if not story.guest:
		hud.notify("The officer's stopped by a car with its boot open. He's looking over at the hut.", 6.0)


# ------------------------------------------------------------------ somebody comes to look at the computer
const VISIT_WAIT := 45.0        ## seconds from the call being traced to him turning up at the gate
var visiting := ""              ## the PC they're coming to look at tonight ("booth" or "hut")
var _at_the_pc := false         ## that's what he's here for


## Host: the hospital's traced a call to here (or somebody's just sold a file to a policeman). Keith rings to
## say so, and a minute later an officer comes to look at the computer. That's how long there is to get rid of
## what's on it, bin and all.
func computer_found(in_hut: bool, sting := false) -> void:
	if visiting != "" or story.ending:
		return
	visiting = "hut" if in_hut else "booth"
	if story.journal:
		story.journal.mark("traced")
	if not sting:
		hud.notify("They've traced the call.", 5.0)
		story._phone_call(NightThree.keith_call(in_hut))   # (they come whether anybody answers it or not)
	hud.tip("pc_visit", "Somebody's coming to look at the %s. Delete any hospital files on it, then empty the Recycle Bin." % ("PC in the old hut" if in_hut else "computer"))
	await story._wait(VISIT_WAIT)
	while is_instance_valid(police) and (_police_wait or _diverted) and not story.ending:
		await story._wait(1.0)
	if story.ending:
		return
	if not is_instance_valid(police):
		police_walk(true)
	Net.send("n3_police_visit", [in_hut])
	visit(in_hut)
	hud.notify("A police officer is heading straight for the %s." % ("old hut" if in_hut else "booth"), 6.0)


## Everyone: he's not on his round tonight. He goes straight there.
func visit(in_hut: bool) -> void:
	if not is_instance_valid(police):
		return
	_diverted = true
	_search_hut = in_hut
	_at_the_pc = true
	var x: float = police.global_position.x
	if in_hut:
		_path = [Vector3(x, G, -16.8), Vector3(17.0, G, -16.8), Vector3(17.0, G, -34.0), Vector3(15.65, G, -36.4), Vector3(15.65, G, -37.9)]
	else:
		_path = _to_booth()


## Host: he's at the machine.
func _pc_search() -> void:
	_police_wait = true
	_at_the_pc = false
	var side := "hut" if _search_hut else "booth"
	world.ambience.play_at("shed_door" if _search_hut else "door_open_close", (HUT_POS + Vector3(0, 1, 1)) if _search_hut else world.booth.door.global_position, -6.0, "Outside" if _search_hut else "Interior", 3.0)
	if _search_hut:
		await hud.say("Officer", "Somebody's been ringing the hospital's computer from in here. Let's see what's on this, then.", 4.5)
	else:
		await hud.say("Officer", "Evening. The hospital says somebody on this line's been in their computer. Mind if I have a look at yours?", 5.0)
	await story._wait(2.5)
	var files: Dictionary = story.back_room.state.files[side].duplicate() if story.back_room else {}
	var hot := [] if _search_hut else _booth_hot()
	if files.is_empty() and hot.is_empty():
		if _search_hut:
			await hud.say("Officer", "Clean as a whistle. Who keeps a clean computer in a shed? ...I'll put a new lock on it.", 4.5)
		else:
			await hud.say("Officer", "...Nothing. Not so much as a crossword. Crossed line, I expect. Sorry to have bothered you.", 4.5)
			story.add_report("The hospital rang Dale about a call from the booth.")
		if story.hack:
			story.hack.heat = minf(story.hack.heat, 35.0)
	elif files.is_empty():
		await hud.say("Officer", "Nothing on the computer. But that's a %s off a car in this lot, isn't it? Right. You're coming with me." % story._bare(str(BootItems.info(hot[0])[0])), 4.5)
		story.lose_night("CAUGHT RED-HANDED", "He came about the computer, and found what was in the hut. The night starts again.")
		return
	else:
		var who: String = story.Records.plain_name(files.keys()[0])
		for f in files:
			if files[f] == "disk":
				who = story.Records.plain_name(f)
		if not "disk" in files.values():
			await hud.say("Officer", "Tidy. Now let's have a look in the bin. ...%s. First place anybody looks." % who, 4.5)
		elif who == "Bed 9":
			await hud.say("Officer", "\"Bed 9.\" That's a hospital record. What's that doing on here?", 4.5)
		else:
			await hud.say("Officer", "%s. That's a hospital record. What's that doing on here?" % who, 4.5)
		if not _search_hut:
			story.lose_night("CAUGHT WITH THE FILES", "There were hospital records on the booth's computer. The night starts again.")
			return
		await hud.say("Officer", "Nobody about, is there? Well, this lot's coming with me.", 3.5)
		story.back_room.wipe("hut")
		story.add_risk(12)
		hud.notify("He's taken every file off the old PC. (+12% risk)", 6.0)
	visiting = ""
	if _search_hut:
		_relock_hut()
		_search_hut = false
		_path = [Vector3(17.0, G, -34.0), Vector3(-6.0, G, -34.0), Vector3(-6.0, G, -16.8), Vector3(-4.4, G, -16.8), Vector3(-4.4, G, 6.0)]
		Net.send("n3_police_leave_hut")
	else:
		_path = [Vector3(-4.4, G, 3.2), Vector3(-4.4, G, 6.0)]
		Net.send("n3_police_leave")
	_diverted = false
	_police_wait = false


## Stolen things that show if somebody looks round the booth.
func _booth_hot() -> Array:
	var hot := []
	for id in SaveGame.stash():   # hidden under the desk, only the big things still show
		if not BootItems.is_story(id) and (not world.booth.crate_hidden or BootItems.is_big(id)):
			hot.append(id)
	if story.roam == null or not story.roam.outside:   # (what's in your hands only shows if you're in there with him)
		for id in story.carrying:
			if not BootItems.is_story(id):
				hot.append(id)
	return hot


func _open_boot_near(p: Vector3, r: float) -> bool:
	var cars: Array = world.lot.cars.duplicate()
	for c in story.net_cars.values():
		if is_instance_valid(c) and c._model:
			cars.append(c._model)
	for c in story._leavers:
		if is_instance_valid(c) and c._model:
			cars.append(c._model)
	for m in cars:
		if m is CarModel and is_instance_valid(m) and m.boot_open and m.global_position.distance_to(p) < r:
			return true
	return false


func _on_police() -> void:
	if story.roam == null or not story.roam.outside:
		return
	if story.guest:
		Net.request("n3_police_talk")
	else:
		police_talk(story.local_player_id)


## Host: someone walked up to the officer.
func police_talk(who: int) -> void:
	if _police_wait or not is_instance_valid(police):
		return
	_police_wait = true
	Net.send("n3_police_wait", [true])
	await story.talk(NightThree.police(), who)
	_police_wait = false
	Net.send("n3_police_wait", [false])


## Host: the officer looks inside the hut. A hidden crate and no download running is fine.
func _police_search() -> void:
	_police_wait = true
	world.ambience.play_at("door_open_close", world.booth.door.global_position, -6.0, "Interior", 3.0)
	await hud.say("Officer", "Somebody's had a boot open out there. Mind if I have a look in your hut?", 4.0)
	var hot := _booth_hot()
	# (A transfer that's running on the old hut's PC isn't on this screen.)
	var downloading: bool = story.back_room != null and story.back_room.running("booth") != ""
	if hot.is_empty() and not downloading:
		await hud.say("Officer", "...Nothing here. Keep your eyes open. Night.", 3.0)
		_path = [Vector3(-4.4, G, 3.2), Vector3(-4.4, G, 6.0)]
		_diverted = false
		_police_wait = false
		Net.send("n3_police_leave")
		return
	if downloading:
		await hud.say("Officer", "What's that computer doing at this hour? ...Right. You're coming with me.", 4.0)
	else:
		await hud.say("Officer", "And what's all this? That's a %s off a car in this lot, isn't it? Right. You're coming with me." % story._bare(str(BootItems.info(hot[0])[0])), 4.5)
	story.lose_night("CAUGHT RED-HANDED", "The police found it in the hut. The night starts again.")


## Host: the officer looks inside the old hut (its door was open). Stolen things in the box: caught.
## An empty box: he puts a new padlock on it, and someone's going to ask who broke in.
func _police_search_hut() -> void:
	_police_wait = true
	world.ambience.play_at("shed_door", HUT_POS + Vector3(0, 1, 1), -6.0, "Outside", 3.0)
	await hud.say("Officer", "Padlock's been done on this. Let's have a look...", 3.5)
	var hot := SaveGame.hut_stash().filter(func(id): return not BootItems.is_story(id))
	if not hot.is_empty():
		await hud.say("Officer", "Well, well. A %s, in a hut nobody's opened in years. Whose is this, then? ...Right. The gatehouse first." % story._bare(str(BootItems.info(hot[0])[0])), 5.0)
		story.lose_night("CAUGHT RED-HANDED", "The police found stolen things in the old hut, and it all came back to the gatehouse. The night starts again.")
		return
	await hud.say("Officer", "Nothing. Kids, probably. I'll put one of ours on it.", 3.5)
	_relock_hut()
	story.add_risk(8)
	hud.notify("He's put a new padlock on the old hut. You'll need the pick lock again. (+8% risk: somebody's asking who broke in.)", 7.0)
	_search_hut = false
	_path = [Vector3(17.0, G, -34.0), Vector3(-6.0, G, -34.0), Vector3(-6.0, G, -16.8), Vector3(-4.4, G, -16.8), Vector3(-4.4, G, 6.0)]
	_diverted = false
	_police_wait = false
	Net.send("n3_police_leave_hut")


# ------------------------------------------------------------------ the Nite Stop
var _shop_it: Interactable


func _build_shop() -> void:
	_shop_it = Interactable.new()
	_shop_it.outdoor = true   # used from the car park
	_shop_it.name = "NiteStopCounter"
	_shop_it.prompt = "Nite Stop  (shop)"
	_shop_it.add_box(Vector3(1.0, 2.2, 2.0), Vector3(-0.5, 1.1, 0.0))
	world.lot.store.add_child(_shop_it)
	_shop_it.activated.connect(_on_shop)


const SCANNER_COST := 3
var _shopping := false


## The Nite Stop's counter: a pick lock, and the BootScan gadget (shows what a boot's things are worth).
func _on_shop() -> void:
	if story.roam == null or not story.roam.outside or _shopping:
		return
	if story.journal:
		story.journal.mark("nitestop")
	var items := []
	if not SaveGame.has_upgrade("pick_lock"):
		items.append(["lock", "Pick lock  -  %d coins  (opens padlocks; it can snap)" % PICK_LOCK_COST])
	if not SaveGame.has_upgrade("boot_scanner"):
		items.append(["scanner", "BootScan  -  %d coins  (shows what things in a boot are worth)" % SCANNER_COST])
	if Net.active() and story.night >= RADIO_SHOP_NIGHT and kits_needed() > 0:
		items.append(["radio", "Second-hand CB radio and aerial  -  %d coins  (from the card in the window)" % RADIO_COST])
	world.ambience.play_at("shop_bell", world.lot.store.global_position, -8.0, "Outside", 4.0)
	if items.is_empty():
		hud.notify_local("\"That's all we've got, love. Come back when we've had a delivery.\"", 4.0)
		return
	_shopping = true
	story.camera.blocked = true
	var labels := []
	for it in items:
		labels.append(it[1])
	labels.append("Nothing, thanks")
	var pick: int = await hud.choose("NITE STOP", "\"Anything else?\"   (you've got %d coins)" % story.money, labels)
	story.camera.blocked = false
	_shopping = false
	if pick < 0 or pick >= items.size():
		return
	var what: String = items[pick][0]
	if what == "radio" and story.CARRY_SLOTS - story._slots(story.carrying) < 2:
		hud.notify_local("Your hands are full. A CB set's a two-handed job: put something down first.", 4.5)
		return
	if story.guest:
		Net.request("n3_buy", [what])
	elif what == "lock":
		buy_lock()
	elif what == "radio":
		buy_radio(story.local_player_id)
	else:
		buy_scanner()


## Host: the BootScan (the team's, like everything bought).
func buy_scanner() -> void:
	if SaveGame.has_upgrade("boot_scanner"):
		return
	if story.money < SCANNER_COST:
		hud.notify("BootScan is %d coins. You haven't got enough." % SCANNER_COST, 4.0)
		return
	story.money -= SCANNER_COST
	story.spent_tonight += SCANNER_COST
	hud.set_money(story.money)
	SaveGame.add_upgrade("boot_scanner")
	story.send_upgrades()
	world.ambience.play_at("shop_till", world.lot.store.global_position, -8.0, "Outside", 4.0)
	hud.notify("You bought a BootScan (-%d). Boots you open from now on show what everything's worth." % SCANNER_COST, 5.5)


## Host: the pick lock (one is enough for the whole team).
func buy_lock() -> void:
	if SaveGame.has_upgrade("pick_lock"):
		return
	if story.money < PICK_LOCK_COST:
		hud.notify("A pick lock is %d coins. You haven't got enough." % PICK_LOCK_COST, 4.0)
		return
	story.money -= PICK_LOCK_COST
	story.spent_tonight += PICK_LOCK_COST
	hud.set_money(story.money)
	SaveGame.add_upgrade("pick_lock")
	SaveGame.set_story("pick_lock_night", story.night)
	world.ambience.play_at("shop_till", world.lot.store.global_position, -8.0, "Outside", 4.0)
	hud.notify("You bought a pick lock (-%d). Cheap thing. It might snap." % PICK_LOCK_COST, 5.0)
	got_lock()


## Host: the team's got a pick lock.
func got_lock() -> void:
	_have_lock()
	Net.send("n3_lock")
	task_done("t_lock")


func _have_lock() -> void:
	_hut_prompt()


## The hut door says what you can do with it.
func _hut_prompt() -> void:
	if _hut_it == null:
		return
	_hut_it.prompt = "Pick the lock" if SaveGame.has_upgrade("pick_lock") else "Old hut door (padlocked)"


# ------------------------------------------------------------------ the second hut (co-op)
var hut: Node3D
var hut_pc: Node3D               ## pc_station.gd
var hut_pc_owner := 0            ## who's using the hut's PC (co-op: one at a time, like the booth's)
var _hut_lamp: OmniLight3D


func _hut_pc_use(on: bool) -> void:
	if story.guest:
		Net.request("n3_hutpc", [on])
	else:
		set_hut_pc_owner(story.local_player_id if on else 0, story.local_player_id)


## Host: whoever sat down at the hut's PC first has it until they sit back.
func set_hut_pc_owner(id: int, who: int) -> void:
	var before := hut_pc_owner
	if id == 0:
		if hut_pc_owner == who:
			hut_pc_owner = 0
	elif hut_pc_owner == 0:
		hut_pc_owner = id
	if hut_pc_owner != before:
		Net.send("n3_hutpc_owner", [hut_pc_owner])


## Testing (and the testing menu): the hut is unlocked straight away, with a pick lock in hand.
func debug_unlock_hut() -> void:
	if hut == null:
		_build_hut()
		Net.send("n3_hut_build")
	SaveGame.add_upgrade("pick_lock")
	got_lock()
	if not SaveGame.story("hut_open"):
		SaveGame.set_story("hut_open")
		_open_hut(true)
		Net.send("n3_hut_open")
	hud.notify("TEST: the second hut is open (back right of the lot). Its PC works on its own.", 6.0)


## Testing: both masts go up now (watch them), and with `linked` the link's made as soon as they're done.
func debug_link(linked: bool, who: int) -> void:
	debug_unlock_hut()
	for which in ["booth", "hut"]:
		if not radio[which]:
			put_up_mast(which, who if which == "booth" else 0)
	if linked:
		await get_tree().create_timer(RadioMast.SECONDS + 0.5).timeout
		start_link()
		radio.progress = maxf(radio.progress, 0.985)


var _hut_door: Node3D
var _hut_it: Interactable


func _build_hut() -> void:
	hut = Node3D.new()
	hut.name = "SecondHut"
	world.add_child(hut)
	hut.global_position = HUT_POS
	var wall := MK.mat(Color(0.24, 0.3, 0.24), "metal", 0.7, 1.5, 0.3)
	var roof := MK.mat(Color(0.2, 0.2, 0.2), "metal", 0.6, 1.5, 0.4)
	var wood := MK.mat(Color(0.32, 0.24, 0.16), "wood_desk", 0.85)
	# Shell (door in the front, +Z, facing the lot), with a gap for the door.
	MK.box_from(hut, Vector3(-1.2, 0, -1.1), Vector3(1.2, 2.3, -1.0), wall)
	MK.box_from(hut, Vector3(-1.2, 0, -1.1), Vector3(-1.1, 2.3, 1.1), wall)
	MK.box_from(hut, Vector3(1.1, 0, -1.1), Vector3(1.2, 2.3, 1.1), wall)
	MK.box_from(hut, Vector3(-1.2, 0, 1.0), Vector3(-0.4, 2.3, 1.1), wall)
	MK.box_from(hut, Vector3(0.45, 0, 1.0), Vector3(1.2, 2.3, 1.1), wall)
	MK.box_from(hut, Vector3(-0.4, 2.0, 1.0), Vector3(0.45, 2.3, 1.1), wall)
	MK.box(hut, Vector3(2.7, 0.08, 2.6), Vector3(0, 2.36, 0), roof, Vector3(-6, 0, 0))
	MK.box(hut, Vector3(2.2, 0.05, 2.0), Vector3(0, 0.02, 0), wood)
	# A dusty desk and the old PC: a second NightWin 95 machine that works on its own.
	MK.box(hut, Vector3(1.2, 0.05, 0.6), Vector3(0, 0.75, -0.65), wood)
	MK.box(hut, Vector3(0.05, 0.73, 0.55), Vector3(-0.55, 0.37, -0.65), wood)
	MK.box(hut, Vector3(0.05, 0.73, 0.55), Vector3(0.55, 0.37, -0.65), wood)
	if Net.active():   # the old PC (co-op): two guards, two computers
		hut_pc = PCStation.new()
		hut_pc.name = "HutPC"
		hut_pc.shared_web = world.props.desktop.web
		hut.add_child(hut_pc)
		hut_pc.position = Vector3(0, 0.775, -0.82)
		hut_pc.desktop.away_changed.connect(func(away: bool): _hut_pc_use(not away))
		hut_pc.desktop.state_changed.connect(func(on: bool):
			if not on:
				_hut_pc_use(false))
	else:   # solo: an empty desk, a dead kettle and a calendar from 1986
		MK.box(hut, Vector3(0.16, 0.2, 0.16), Vector3(0.35, 0.875, -0.7), MK.mat(Color(0.78, 0.78, 0.74), "metal", 0.4, 1.0, 0.5))
		MK.box(hut, Vector3(0.3, 0.42, 0.01), Vector3(-0.3, 1.5, -1.04), MK.mat(Color(0.85, 0.82, 0.72), "", 0.9))
	_build_hut_box()
	_hut_lamp = OmniLight3D.new()
	_hut_lamp.light_color = Color(1.0, 0.85, 0.6)
	_hut_lamp.omni_range = 3.2
	_hut_lamp.light_energy = 0.0
	_hut_lamp.position = Vector3(0, 2.1, 0)
	hut.add_child(_hut_lamp)
	MK.box(hut, Vector3(0.08, 0.1, 0.08), Vector3(0, 2.22, 0), MK.emissive(Color(1.0, 0.85, 0.6), 1.5))
	if hut_pc:
		story.pc_added.emit(hut_pc)
	# The door, hinged on its left, with a padlock.
	_hut_door = Node3D.new()
	hut.add_child(_hut_door)
	_hut_door.position = Vector3(-0.4, 0, 1.05)
	MK.box(_hut_door, Vector3(0.85, 2.0, 0.05), Vector3(0.425, 1.0, 0), MK.mat(Color(0.3, 0.36, 0.3), "metal", 0.7, 1.0, 0.3))
	MK.box(_hut_door, Vector3(0.07, 0.1, 0.04), Vector3(0.78, 1.05, 0.05), MK.mat(Color(0.7, 0.62, 0.3), "metal", 0.3, 1.0, 0.8))
	_hut_it = Interactable.new()
	_hut_it.outdoor = true   # used from the car park
	_hut_it.prompt = "Old hut door (locked)"
	_hut_it.add_box(Vector3(1.0, 2.1, 0.5), Vector3(0.45, 1.0, 0.1))
	hut.add_child(_hut_it)
	_hut_it.position = Vector3(-0.45, 0, 1.0)
	_hut_it.activated.connect(_on_hut_door)
	_hut_prompt()
	if story.roam:
		story.roam.extra_blockers.append(HUT_BLOCK)
	if story.share and hut_pc:
		story.share.add_pc(hut_pc, func(): return hut_pc_owner)
	if SaveGame.story("hut_open"):
		_open_hut(false)
		if SaveGame.story("hut_shut"):
			_set_hut_door(true, false)


func _on_hut_door() -> void:
	if story.roam == null or not story.roam.outside:
		return
	if story.guest:
		Net.request("n3_hut_door")
	else:
		hut_door(story.local_player_id)


## Host: someone tries the hut door. Once it's been picked, it just opens and shuts.
func hut_door(who: int) -> void:
	if SaveGame.story("hut_open"):
		var shut := not bool(SaveGame.story("hut_shut"))
		SaveGame.set_story("hut_shut", shut)
		_set_hut_door(shut, true)
		Net.send("n3_hut_shut", [shut])
		return
	if not SaveGame.has_upgrade("pick_lock"):
		story._tell(who, "Padlocked. You'd need a pick lock (the Nite Stop has them, %d coins)." % PICK_LOCK_COST, 4.5)
		return
	if int(SaveGame.story("pick_lock_night", 0)) >= story.night:
		story._tell(who, "You've got the pick lock, but not tonight: too many eyes about. Come back tomorrow night.", 5.0)
		return
	hud.say("", "(Working the pick lock...)", 2.5)
	_lock_sound("pick")
	await story._wait(2.5)
	if randf() < PICK_BREAK_CHANCE:
		_lock_sound("snap")
		SaveGame.remove_upgrade("pick_lock")
		_shop_it.enabled = true
		_hut_prompt()
		Net.send("n3_lock_broke")
		hud.notify("Snap. The pick lock broke in the padlock. Another one's %d coins at the Nite Stop." % PICK_LOCK_COST, 6.0)
		return
	SaveGame.set_story("hut_open")
	_open_hut(true)
	Net.send("n3_hut_open")
	SaveGame.set_story("hut_shut", false)
	if hut_pc:
		hud.notify("You're in. One dusty desk, an old PC and a metal box. No network, no phone line. Yet.", 6.0)
	else:
		hud.notify("You're in. One dusty desk and a big metal box. Nobody's been back here for years: somewhere to keep things.", 6.0)
	hud.tip("hut_door", "Shut the hut's door behind you (click it). If the police see it standing open on their walk-round, they'll come and look inside.")


## Everyone near enough hears someone at the padlock (and how it went).
func _lock_sound(what: String) -> void:
	world.ambience.play_at("pick_snap" if what == "snap" else "padlock_pick", HUT_POS + Vector3(0, 1, 1), -6.0, "Outside", 2.5)
	if not story.guest:
		Net.send("n3_lock_sound", [what])


func _open_hut(animate: bool) -> void:
	_hut_it.enabled = true
	_hut_it.prompt = "Shut the hut door"
	_hut_lamp.light_energy = 0.8
	if story.roam:   # walk in: only the walls and the desk are in the way now
		story.roam.extra_blockers.erase(HUT_BLOCK)
		for r in HUT_WALLS + [HUT_BOX_BLOCK]:
			if not story.roam.extra_blockers.has(r):
				story.roam.extra_blockers.append(r)
	if animate:
		create_tween().tween_property(_hut_door, "rotation_degrees:y", -100.0, 1.2).set_trans(Tween.TRANS_SINE)
		world.ambience.play_at("shed_door", HUT_POS + Vector3(0, 1, 1), -6.0, "Outside", 3.0)
	else:
		_hut_door.rotation_degrees.y = -100.0


## Everyone: the (unlocked) hut door swings shut or open. Shut, it's in the way like a wall.
func _set_hut_door(shut: bool, animate: bool) -> void:
	if _hut_door == null:
		return
	var to := 0.0 if shut else -100.0
	if animate:
		create_tween().tween_property(_hut_door, "rotation_degrees:y", to, 0.8).set_trans(Tween.TRANS_SINE)
		world.ambience.play_at("shed_door", hut.global_position + Vector3(0, 1, 1), -7.0, "Outside", 3.0)
	else:
		_hut_door.rotation_degrees.y = to
	_hut_it.prompt = "Open the hut door" if shut else "Shut the hut door"
	if story.roam:
		if shut and not story.roam.extra_blockers.has(HUT_DOORWAY):
			story.roam.extra_blockers.append(HUT_DOORWAY)
		elif not shut:
			story.roam.extra_blockers.erase(HUT_DOORWAY)


## Host: the police have found the hut standing open with nothing in it. New padlock: locked again.
func _relock_hut() -> void:
	SaveGame.set_story("hut_open", false)
	SaveGame.set_story("hut_shut", false)
	_relock_local()
	Net.send("n3_hut_relock")


func _relock_local() -> void:
	_hut_door.rotation_degrees.y = 0.0
	_hut_lamp.light_energy = 0.0
	if story.roam:
		story.roam.extra_blockers.erase(HUT_DOORWAY)
		for r in HUT_WALLS:
			story.roam.extra_blockers.erase(r)
		story.roam.extra_blockers.erase(HUT_BOX_BLOCK)
		if not story.roam.extra_blockers.has(HUT_BLOCK):
			story.roam.extra_blockers.append(HUT_BLOCK)
	_hut_prompt()


# ------------------------------------------------------------------ the hut's box
var _hut_box: Node3D


func _build_hut_box() -> void:
	_hut_box = Node3D.new()
	_hut_box.name = "HutBox"
	hut.add_child(_hut_box)
	_hut_box.position = Vector3(0.7, 0, 0.3)
	_hut_box.rotation_degrees.y = -90.0
	var green := MK.mat(Color(0.2, 0.26, 0.2), "metal", 0.55, 1.0, 0.45)
	var edge := MK.mat(Color(0.12, 0.14, 0.12), "metal", 0.5, 1.0, 0.6)
	MK.box(_hut_box, Vector3(0.6, 0.36, 0.42), Vector3(0, 0.2, 0), green)       # an old army footlocker
	MK.box(_hut_box, Vector3(0.62, 0.05, 0.44), Vector3(0, 0.4, 0), edge)
	for x in [-0.22, 0.22]:
		MK.box(_hut_box, Vector3(0.05, 0.38, 0.44), Vector3(x, 0.2, 0), edge)
	MK.box(_hut_box, Vector3(0.07, 0.06, 0.02), Vector3(0, 0.33, 0.215), MK.mat(Color(0.6, 0.55, 0.3), "metal", 0.3, 1.0, 0.8))
	var it := Interactable.new()
	it.outdoor = true
	it.prompt = "The old hut's box"
	it.add_box(Vector3(0.66, 0.5, 0.5), Vector3(0, 0.22, 0))
	_hut_box.add_child(it)
	it.activated.connect(func(): story.open_hut_box())
	show_hut_box(SaveGame.hut_stash())


## Show what's in the box (lid's open a crack: a few things on top).
func show_hut_box(ids: Array) -> void:
	if _hut_box == null:
		return
	for c in _hut_box.get_children():
		if c.name.begins_with("Item_"):
			c.queue_free()
	for i in mini(ids.size(), 6):
		var m := BootItems.make(ids[i])
		m.name = "Item_%d" % i
		m.scale = Vector3.ONE * 0.4
		_hut_box.add_child(m)
		m.position = Vector3(-0.18 + (i % 3) * 0.18, 0.43, -0.08 + (i / 3) * 0.14)
		m.rotation_degrees.y = (i * 53) % 360


# ------------------------------------------------------------------ the radio link (co-op)
## The old hut's PC has no network: just games. Put a radio mast up on the booth and another on the old
## hut (radio_mast.gd: you fit it bracket by bracket, and everybody sees it go up), then set the link up
## from the old PC (link_setup.gd: a long transfer you can leave running). After that both PCs have HutNet
## (radio_link.gd): the old PC shares the booth's phone line, more slowly, they can send each other files,
## and NightLink from the old PC adds about half the risk.
##
## The radio sets: one parked car a night has one in its boot from night six (it has a CB aerial on its
## roof), the Nite Stop has a second-hand one (from the card in its window) from night four, and so has
## Baxter, for less money but with questions asked.
const RADIO_COST := 5
const RADIO_SHOP_NIGHT := 4
const RADIO_BOOT_NIGHT := 6
const RADIO_BAXTER_COST := 3
const RADIO_BAXTER_RISK := 6
const LINK_SECONDS := 150.0          ## the first set-up transfer (real seconds at full signal; it carries on with nobody watching)
## Where the masts go: [where, turned which way, how far off the wall]. On the booth's back wall (booth
## space) and the old hut's left side (hut space), each held far enough out to clear the roof's edge.
const MAST_BOOTH := [Vector3(-1.45, G, 2.18), 0.0, 0.48]   # (the outside of the wall: it used to come through to the inside)
const MAST_HUT := [Vector3(-1.4, 0, 0.5), -90.0, 0.2]

var radio := {"booth": false, "hut": false, "progress": 0.0, "linked": false, "started": false}
var _mast_its := {}                  ## "booth"/"hut" -> Interactable
var _masts := {}                     ## "booth"/"hut" -> radio_mast.gd
var fitting := {}                    ## player id -> the mast they're putting up right now
var link: Node                       ## HutNet (radio_link.gd): the signal, sharing the line, files, the log
var _radio_send_t := 0.0
var _link_win: Control               ## the set-up window on the old PC's screen
var radio_car: CarModel              ## tonight's car with a CB set in its boot (night six on)


func radio_linked() -> bool:
	return bool(radio.linked)


## How many radio sets the team still needs (one for each mast not up, less any being carried or stored).
func kits_needed() -> int:
	var need: int = (0 if radio.booth else 1) + (0 if radio.hut else 1)
	var have := 0
	for list in [story.carrying, SaveGame.stash(), SaveGame.hut_stash()]:
		for id in list:
			if id == "radio_kit":
				have += 1
	return maxi(0, need - have)


func _setup_radio() -> void:
	if not Net.active():
		return
	if not story.guest:
		radio.booth = bool(SaveGame.story("mast_booth"))
		radio.hut = bool(SaveGame.story("mast_hut"))
		radio.linked = bool(SaveGame.story("radio_link"))
		radio.progress = float(SaveGame.story("link_progress", 0.0))
		radio.started = radio.progress > 0.0 or radio.linked
	link = RadioLink.new()
	link.name = "HutNet"
	add_child(link)
	link.setup(self)
	# The log says when the old PC's switched on and off, and where it goes.
	hut_pc.desktop.visited.connect(func(host: String): link.note("WEB %s" % host))
	hut_pc.desktop.state_changed.connect(func(on: bool): link.note("OLD-PC SWITCHED %s" % ("ON" if on else "OFF")))
	# The masts' spots (only clickable while you carry a radio set).
	for which in ["booth", "hut"]:
		var it := Interactable.new()
		it.outdoor = true
		it.prompt = "Put the radio mast up"
		it.add_box(Vector3(0.6, 2.2, 0.6), Vector3(0, 1.1, 0))
		var parent: Node3D = world.booth if which == "booth" else hut
		parent.add_child(it)
		it.position = _mast_spot(which)[0]
		it.activated.connect(_on_mast.bind(which))
		_mast_its[which] = it
	_pick_radio_car()
	_radio_apply()


## Night six on, while a set's still needed: one parked car (the same on every machine) has a CB aerial.
func _pick_radio_car() -> void:
	if story.night < RADIO_BOOT_NIGHT or (radio.booth and radio.hut):
		return
	var cars := []
	for c in world.lot.cars:
		if c is CarModel and not c.is_van():
			cars.append(c)
	if cars.is_empty():
		return
	radio_car = cars[(story.night * 7919) % cars.size()]
	var z: float = radio_car.S.g0 + 0.15
	var roof_y: float = radio_car._roof(z)
	var chrome := MK.mat(Color(0.75, 0.76, 0.78), "metal", 0.25, 1.0, 0.9)
	MK.cyl(radio_car, 0.03, 0.035, 0.03, Vector3(-0.35, roof_y + 0.015, z), MK.mat(Color(0.05, 0.05, 0.05), "", 0.5), 8)
	var whip := MK.cyl(radio_car, 0.004, 0.006, 1.3, Vector3(-0.35, roof_y + 0.65, z - 0.08), chrome, 5)
	whip.rotation_degrees.x = -8.0


## Shift: what's in this car's boot gets a CB set added if it's tonight's radio car.
func boot_extra(model: CarModel) -> Array:
	if model == radio_car and kits_needed() > 0:
		return ["radio_kit"]
	return []


## Host: the Nite Stop's second-hand CB set, straight into the buyer's hands.
func buy_radio(who: int) -> void:
	if story.money < RADIO_COST:
		story._tell(who, "The CB set's %d coins. You haven't got enough." % RADIO_COST, 4.0)
		return
	story.money -= RADIO_COST
	story.spent_tonight += RADIO_COST
	hud.set_money(story.money)
	world.ambience.play_at("shop_till", world.lot.store.global_position, -8.0, "Outside", 4.0)
	give(who, "radio_kit")
	story._tell(who, "\"Bloke brought it in last week. Works, he says. No refunds.\" (-%d) A CB radio and aerial: one for each hut." % RADIO_COST, 6.0)


func _mast_spot(which: String) -> Array:
	return MAST_BOOTH if which == "booth" else MAST_HUT


func _on_mast(which: String) -> void:
	if story.roam == null or not story.roam.outside or radio[which]:
		return
	if not story.carrying.has("radio_kit"):
		hud.notify_local("You'd need a radio set and an aerial for up here.", 3.5)
		return
	story.carrying.erase("radio_kit")
	story._update_carry()
	if story.guest:
		Net.request("n3_mast", [which])
	else:
		put_up_mast(which, story.local_player_id)


## Host: somebody's putting a mast up. Everyone sees them do it.
func put_up_mast(which: String, who: int) -> void:
	if radio[which]:   # (another guard got there first: they keep their set)
		give(who, "radio_kit")
		return
	radio[which] = true
	SaveGame.set_story("mast_" + which)
	Net.send("n3_mast_up", [which, who])
	_mast_up(which, who)
	_radio_send()
	await get_tree().create_timer(RadioMast.SECONDS).timeout
	if radio.booth and radio.hut:
		story._tell(who, "Both masts are up. Now turn on the old PC in the hut.", 6.0)
	else:
		story._tell(who, "The mast's up. One more to do: the %s." % ("old hut" if which == "booth" else "booth"), 6.0)


## Host: something straight into a guard's hands, wherever they're playing from.
func give(who: int, id: String) -> void:
	if who == story.local_player_id:
		story.carrying.append(id)
		story._update_carry()
	else:
		Net.send_to(who, "n3_give", [id])


## Everyone: the mast goes up piece by piece. The guard who's fitting it sees it from their own eyes,
## with their own hands on it.
func _mast_up(which: String, who: int) -> void:
	if _masts.has(which):
		return
	var m := _add_mast(which)
	fitting[who] = m
	m.cue.connect(_mast_sound.bind(m))
	if who == story.local_player_id:
		_fit(m)
	await m.put_up()
	fitting.erase(who)


func _add_mast(which: String) -> Node3D:
	var m := RadioMast.new()
	var spot := _mast_spot(which)
	m.reach = spot[2]
	(world.booth if which == "booth" else hut).add_child(m)
	m.position = spot[0]
	m.rotation_degrees.y = spot[1]
	_masts[which] = m
	if _mast_its.has(which):
		_mast_its[which].enabled = false
	if story.roam:   # the pole's in the way
		var p := m.global_position
		story.roam.extra_blockers.append(Rect2(p.x - 0.05, p.z - 0.05, 0.1, 0.1))
	return m


const MAST_SOUNDS := {
	"fix": ["mast_fix", -6.0], "clank": ["car_door", -17.0], "slide": ["window_open", -12.0], "hook": ["handset_down", -9.0],
	"switch": ["radio_click", -3.0], "static": ["radio_static", -9.0],
}


func _mast_sound(what: String, m: Node3D) -> void:
	var s: Array = MAST_SOUNDS.get(what, [])
	if not s.is_empty() and is_instance_valid(m):
		world.ambience.play_at(s[0], m.global_position + Vector3(0, 1.4, 0), s[1], "Outside", 2.5)


## This player's fitting it: the camera moves in to each part of the job and their hands do the work.
func _fit(m: Node3D) -> void:
	var cam = story.camera
	if cam.state != cam.State.WALK:
		return
	var from: Transform3D = cam.global_transform
	cam.hold()
	hud.set_crosshair(false)
	var arms := WorkHands.new()
	world.add_child(arms)
	arms.setup(Net.guard_of(story.local_player_id))
	var k := 0.0
	while is_instance_valid(m) and not m.on:
		await get_tree().process_frame
		if not is_instance_valid(m) or not m.is_inside_tree():
			break
		k = minf(1.0, k + get_process_delta_time() / 0.9)
		var eye: Vector3 = m.view_point(m.t)
		var want := Transform3D(Basis.looking_at(m.look_point(m.t) - eye, Vector3.UP), eye)
		cam.global_transform = from.interpolate_with(want, k * k * (3.0 - 2.0 * k))
		var h: Array = m.hands(m.t) if k > 0.4 else [null, null]
		arms.reach_for(cam, h[0], h[1])
	arms.queue_free()
	cam.let_go()
	story.roam._refresh()


## Host (or anyone, through the host): the old PC starts the link set-up.
func start_link() -> void:
	if story.guest:
		Net.request("n3_link_start")
		return
	if radio.started or not (radio.booth and radio.hut):
		return
	radio.started = true
	_radio_send()


func _radio_frame(delta: float) -> void:
	if not Net.active() or link == null:
		return
	if not story.guest and radio.started and not radio.linked:
		radio.progress = minf(1.0, float(radio.progress) + delta * link.rate() / LINK_SECONDS)
		if radio.progress >= 1.0:
			radio.linked = true
			SaveGame.set_story("radio_link")
			link.add_log("LINK UP: BOOTH2-PC AND OLD-PC")
			hud.notify("The radio link's up. The old PC can reach everything now (slowly), and both PCs have HutNet.", 6.0)
			if story.journal:
				story.journal.mark("radio_link")
			_radio_send()
			_radio_apply()
		_radio_send_t -= delta
		if _radio_send_t <= 0.0:
			_radio_send_t = 2.0
			SaveGame.set_story("link_progress", radio.progress)
			_radio_send()
	_link_ui()


func _radio_send() -> void:
	if not story.guest:
		Net.send("n3_radio", [radio])


func _radio_in(r: Dictionary) -> void:
	radio = r
	_radio_apply()


func _link_answer(who: int, why: String) -> void:
	if why != "":
		story._tell(who, why, 3.5)


## Everyone: masts (already up, unless one's going up right now), the spots you can click, and HutNet.
func _radio_apply() -> void:
	for which in ["booth", "hut"]:
		if radio[which] and not _masts.has(which):
			_add_mast(which).finished()
		if _mast_its.has(which):
			_mast_its[which].enabled = not radio[which]
	if radio.linked and link != null:
		for which in ["booth", "hut"]:
			link.pc(which).refresh_link_icon()


## Both masts are up and nobody's still fitting one.
func masts_ready() -> bool:
	for which in ["booth", "hut"]:
		if not radio[which] or not _masts.has(which) or not _masts[which].on:
			return false
	return true


## The set-up window on the old PC (each machine's own copy of its screen): it finds the radio, and shows
## the link being made. When it's through, HutNet opens.
func _link_ui() -> void:
	if hut_pc == null:
		return
	var os = hut_pc.desktop
	var want: bool = not radio.linked and masts_ready() and os.state == "running"
	if not want:
		if is_instance_valid(_link_win):
			os.close_dialog(_link_win)
			if radio.linked and os.state == "running":
				os.open_app("hutnet")
		_link_win = null
		return
	if not is_instance_valid(_link_win):
		_link_win = LinkSetup.open(os, self)


## Co-op: a guest joining mid-night gets the radio state.
func send_to(id: int) -> void:
	if Net.active() and not story.guest:
		Net.send_to(id, "n3_radio", [radio])
		if link:
			link._send_state()


# ------------------------------------------------------------------ co-op
## On a guest: what the host sent. Returns true if it was one of these.
func guest_event(what: String, a: Array) -> bool:
	if owners.guest_event(what, a):
		return true
	match what:
		"fox":
			_fox_here(int(a[0]), bool(a[1]))
		"n3_alarm":
			_alarm_go(int(a[0]))
		"n3_alarm_off":
			_alarm_stop()
		"n3_note_gone":
			story.flags["dealer_note"] = true
			if is_instance_valid(_note):
				_note.queue_free()
		"n3_police":
			police_walk()
		"n3_police_visit":
			visit(bool(a[0]))
		"n3_police_wait":
			_police_wait = bool(a[0])
		"n3_police_divert":
			if is_instance_valid(police):
				_divert()
		"n3_police_hut":
			_diverted = true
			_path = [Vector3(15.65, G, -36.4), Vector3(15.65, G, -37.9)]
		"n3_police_leave_hut":
			_diverted = false
			_path = [Vector3(17.0, G, -34.0), Vector3(-6.0, G, -34.0), Vector3(-6.0, G, -16.8), Vector3(-4.4, G, -16.8), Vector3(-4.4, G, 6.0)]
		"n3_police_leave":
			_path = [Vector3(-4.4, G, 3.2), Vector3(-4.4, G, 6.0)]
			_diverted = false
			_police_wait = false
		"n3_lock":
			SaveGame.add_upgrade("pick_lock")
			_have_lock()
		"n3_lock_sound":
			_lock_sound(str(a[0]))
		"n3_lock_broke":
			SaveGame.remove_upgrade("pick_lock")
			_shop_it.enabled = true
			_hut_prompt()
		"n3_hut_build":
			if hut == null:
				_build_hut()
		"n3_hut_open":
			if hut:
				_open_hut(true)
		"n3_hut_shut":
			if hut:
				_set_hut_door(bool(a[0]), true)
		"n3_radio":
			_radio_in(a[0])
		"n3_mast_up":
			radio[str(a[0])] = true
			_mast_up(str(a[0]), int(a[1]))
		"n3_link":
			if link:
				link.state_in(a[0])
		"n3_link_file":
			if link:
				link.receive(str(a[0]), a[1])
		"n3_give":
			story.carrying.append(str(a[0]))
			story._update_carry()
		"n3_hut_relock":
			if hut:
				_relock_local()
		"n3_hutpc_owner":
			hut_pc_owner = int(a[0])
			if hut_pc_owner != 0 and hut_pc_owner != story.local_player_id and story.camera.focus == hut_pc.crt_interact:
				story.camera.unzoom()
				hud.notify_local("%s is using the old PC." % Net.label(hut_pc_owner), 4.0)
		"n3_baxter":
			_spawn_baxter(bool(a[0]), str(a[1]) if a.size() > 1 else "steady")
		"n3_baxter_gone":
			if is_instance_valid(baxter):
				baxter.queue_free()
			baxter = null
		_:
			return false
	return true


## On the host: what a guest asked for. Returns true if it was one of these.
func remote_action(from: int, what: String, _args: Array) -> bool:
	match what:
		"n3_check_car":
			_check_car()
		"n3_note":
			found_note(from)
		"n3_police_talk":
			police_talk(from)
		"n3_buy_lock":
			buy_lock()
		"n3_buy":
			if str(_args[0]) == "lock":
				buy_lock()
			elif str(_args[0]) == "radio":
				buy_radio(from)
			else:
				buy_scanner()
		"n3_mast":
			put_up_mast(str(_args[0]), from)
		"n3_link_start":
			start_link()
		"link_share":
			_link_answer(from, link.set_share(bool(_args[0]), from, str(_args[1])))
		"link_send":
			_link_answer(from, link.send_file(str(_args[0]), _args[1], from))
		"link_cancel":
			link.cancel_send(str(_args[0]), from)
		"link_note":
			if from == hut_pc_owner or hut_pc_owner == 0:
				link.note(str(_args[0]).left(44))
		"n3_hut_door":
			hut_door(from)
		"hut_seen":
			task_done("t_hut")
		"n3_baxter_talk":
			baxter_talk(from)
		"n3_hutpc":
			set_hut_pc_owner(from if bool(_args[0]) else 0, from)
		"n3_haggle_do":
			if _args.size() > 1:
				story.haggle_reply.emit(from, str(_args[0]), _args[1])
		_:
			return false
	return true
