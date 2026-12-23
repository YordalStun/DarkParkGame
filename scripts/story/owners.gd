extends Node
## Night four on: now and then somebody walks back from A&E to their car for something they've forgotten.
##
## You get a warning (a line on the screen, footsteps, and you can see them coming along the aisle). Shut the
## boot and step away and they'll never know. If it's open when they get there they've been robbed. If you're
## stood at it, you've some explaining to do.
##
## CO-OP: the host picks who and when and does the thinking; every machine walks the same figure along the
## same path ("own_come", "own_go", "own_wait"). The conversation is story.talk(), so whichever guard got
## caught has it and everybody hears it.

const PersonModel := preload("res://scripts/world/person_model.gd")
const Gait := preload("res://scripts/world/gait.gd")

const G := -0.15
const SPEED := 1.35
const FROM := Vector3(-34.0, G, -7.4)      ## out of the dark, on the path from A&E
const AISLE := -7.4                        ## in front of the first row
const AISLE_2 := -18.85                    ## between the rows (this side of the lamp's island)
const FIRST := [150.0, 380.0]              ## seconds into the cars arriving
const AGAIN := [200.0, 360.0]              ## and from night six, somebody else
const SEES := 8.0                          ## how near they are before they can see what you're doing
const AT_IT := 4.0                         ## how near the car you are for it to look like you

## Somebody visiting, rather than one of tonight's arrivals: what they look like and what they're after.
const LOOKS := [
	{"coat": "mid", "top": Color(0.4, 0.33, 0.22), "trousers": Color(0.2, 0.2, 0.24), "skin": Color(0.9, 0.74, 0.62), "hair": Color(0.5, 0.48, 0.45), "hair_style": "short"},
	{"coat": "long", "top": Color(0.42, 0.12, 0.14), "trousers": Color(0.14, 0.14, 0.16), "skin": Color(0.93, 0.78, 0.68), "hair": Color(0.3, 0.17, 0.08), "hair_style": "long", "scarf": Color(0.7, 0.66, 0.5)},
	{"coat": "jacket", "top": Color(0.2, 0.26, 0.4), "trousers": Color(0.24, 0.26, 0.34), "skin": Color(0.5, 0.34, 0.24), "hair": Color(0.06, 0.05, 0.05), "hair_style": "short", "glasses": true},
	{"coat": "jacket", "top": Color(0.5, 0.46, 0.2), "trousers": Color(0.2, 0.17, 0.14), "skin": Color(0.88, 0.68, 0.56), "hair": Color(0.2, 0.16, 0.12), "hair_style": "beanie", "beanie": Color(0.2, 0.3, 0.24)},
]
const FORGOT := ["their glasses", "a flask", "an overnight bag", "their cigarettes", "a clean shirt", "a bunch of garage flowers", "change for the phone"]

var story
var world
var hud
var figure: Node3D            ## whoever's out there
var car: CarModel             ## theirs
var state := ""               ## "" | "coming" | "at" | "going"
var who := ""                 ## "Janet Lowe", or "" for a visitor
var waiting := false          ## stood still (talking)
var _path: Array = []
var _body: Node3D
var _phase := 0.0
var _steps := 0.0
var _stuck := 0.0
var _hurry := false
var _seen := 0                ## the guard they saw at the boot (a player id), 0 = nobody


func setup(p_story, p_world, p_hud) -> void:
	story = p_story
	world = p_world
	hud = p_hud


# ------------------------------------------------------------------ the host: who and when
func run() -> void:
	if story.night < 4:
		return
	await story._wait(randf_range(FIRST[0], FIRST[1]))
	come()
	if story.night >= 6:
		await story._wait(randf_range(AGAIN[0], AGAIN[1]))
		come()


## Somebody's on their way. Returns false if there's nobody to come (or somebody's out there already).
func come(model: CarModel = null) -> bool:
	if story.ending or story._shift_done or is_instance_valid(figure):
		return false
	if model == null:
		model = _pick()
	if model == null:
		return false
	var key: String = story._boot_key(model)
	var look := randi() % LOOKS.size()
	Net.send("own_come", [key, look])
	_start(key, look)
	hud.notify("Somebody's walking back from A&E. They must have left something in their car.", 5.5)
	hud.tip("owners", "People come back to their cars now and then. If a boot's open when they get there, you've been rumbled. Shut it and step away before they're close enough to see.")
	return true


## Any car on the lot, but most likely one you've been in. (Not one that's about to go home, the car with the
## alarm going, or whatever that is in Row C.)
func _pick() -> CarModel:
	var pool := []
	for m in _cars():
		var n := 1
		if m.boot_open:
			n = 8
		elif m.has_meta("opened") and not m.get_meta("resolved", false):
			n = 5
		for k in n:
			pool.append(m)
	return null if pool.is_empty() else pool[randi() % pool.size()]


func _cars() -> Array:
	var out := []
	for m in world.lot.cars:
		if m is CarModel and is_instance_valid(m) and not (story.events._alarm_on and story.events.alarm_car == m):
			out.append(m)
	for c in story._leavers:
		if is_instance_valid(c) and c.state == "parked" and not c.has_meta("going"):
			out.append(c._model)
	for nm in story.net_cars:
		var c = story.net_cars[nm]
		if is_instance_valid(c) and c.state == "parked" and not is_instance_valid(c._walker) and not c.person.get("ghost", false):
			out.append(c._model)
	return out.filter(func(m): return m.boot_interact != null)


# ------------------------------------------------------------------ everyone: the figure
func _start(key: String, look: int) -> void:
	_clear()
	car = story._boot_model(key)
	if car == null:
		return
	who = story._boot_owner(car)
	var raining: bool = Weather.rain > 0.1
	var spec: Dictionary = LOOKS[look]
	var person := {}
	if key.begins_with("car:"):
		person = story.net_cars[key.substr(4)].person
	_body = PersonModel.from_arrival(person, raining) if who != "" else PersonModel.build(spec, "classic" if raining else "")
	figure = Node3D.new()
	figure.name = "Owner"
	figure.add_to_group("splashers")
	figure.add_to_group("on_foot")       # (cars stop for them, the same as for you)
	world.add_child(figure)
	figure.add_child(_body)
	if raining:
		PersonModel.open_umbrella(_body, 0.0)
	figure.global_position = FROM
	figure.rotation.y = PI / 2.0
	_path = _way_there()
	state = "coming"
	waiting = false
	_hurry = false
	_seen = 0
	_stuck = 0.0


## Along the front of the lot (or up between the rows), then in beside the car. If they can see the boot's up
## they'll go round the back.
func _way_there() -> Array:
	var spot := _by_car(car.boot_open)
	var aisle := _aisle()
	var out := [] if aisle == AISLE else [Vector3(-18.6, G, AISLE), Vector3(-18.6, G, AISLE_2)]
	if absf(spot.z - aisle) > absf(car.global_position.z - aisle) + 1.0:      # the far end of it: down the side first
		out.append_array([Vector3(_gap(), G, aisle), Vector3(_gap(), G, spot.z)])
	else:
		out.append(Vector3(spot.x, G, aisle))
	return out + [spot]


func _aisle() -> float:
	return AISLE if car.global_position.z > -16.0 else AISLE_2


## The driver's door, or the back of the car.
func _by_car(back: bool) -> Vector3:
	var p: Vector3 = car.global_transform * (Vector3(0, 0, car.rear_plate_z - 0.75) if back else Vector3(-car.half_width - 0.45, 0, 0.35))
	return Vector3(p.x, G, p.z)


## Down the driver's side to get round the back.
func _gap() -> float:
	return (car.global_transform * Vector3(-car.half_width - 0.45, 0, 0)).x


func _clear() -> void:
	if is_instance_valid(figure):
		figure.queue_free()
	figure = null
	car = null
	state = ""
	waiting = false


func _process(delta: float) -> void:
	if state == "" or not is_instance_valid(figure):
		return
	if not is_instance_valid(car) and state != "going":     # (it's been driven off: they were too late)
		_leave()
	if state == "at" or waiting:
		Gait.stand(_body)
		return
	if not story.guest and state == "coming" and _seen == 0:
		_look()
	if _path.is_empty():
		_there()
		return
	var p := figure.global_position
	if state == "coming" and _flat(p, car.global_position) < 5.5 and _someone(p) != Vector3.INF:   # (that's as near as they get to you)
		_there()
		return
	var to: Vector3 = _path[0] - p
	to.y = 0.0
	var last := _path.size() == 1
	if to.length() < (0.12 if last else 0.3):
		_path.pop_front()
		return
	# (The last step's right up against the car, which _steer won't have.)
	var dir := to.normalized()
	if to.length() > 1.6:
		dir = story.events._steer(p, dir)
	if dir == Vector3.ZERO:
		_stuck += delta
		if _stuck > 3.0:
			_stuck = 0.0
			figure.global_position = Vector3(_path[0].x, G, _path[0].z)   # (nobody's ever boxed in for good)
		return
	_stuck = 0.0
	var v := SPEED * (1.7 if _hurry else 1.0)
	figure.global_position += dir * minf(v * delta, to.length())
	figure.rotation.y = lerp_angle(figure.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 7.0))
	_phase += delta * v / 0.7 * PI
	_body.position.y = Gait.walk(_body, _phase, 0.9)
	_steps -= delta * v
	if _steps <= 0.0:
		_steps = 0.75
		world.ambience.play_at("step_wet", figure.global_position, -9.0, "Outside", 5.0)


func _there() -> void:
	if state == "going":
		_clear()
		return
	state = "at"
	if is_instance_valid(car):
		var you := _someone(figure.global_position)
		var to: Vector3 = (you if you != Vector3.INF else car.global_position) - figure.global_position
		create_tween().tween_property(figure, "rotation:y", figure.rotation.y + wrapf(atan2(to.x, to.z) - figure.rotation.y, -PI, PI), 0.25)
	if not story.guest:
		_at_car()


## Back the way they came.
func _leave() -> void:
	var p := figure.global_position
	state = "going"
	_hurry = false
	waiting = false
	var aisle := AISLE if p.z > -16.0 else AISLE_2
	var out := Vector3(p.x, G, aisle)
	_path = []
	if is_instance_valid(car):
		aisle = _aisle()
		out.z = aisle
		if absf(p.z - aisle) > absf(car.global_position.z - aisle) + 1.0:   # (round from the far end)
			out.x = _gap()
			_path.append(Vector3(_gap(), G, p.z))
	_path.append(out)
	if aisle == AISLE_2:
		_path.append_array([Vector3(-18.6, G, AISLE_2), Vector3(-18.6, G, AISLE)])
	_path.append(FROM)


# ------------------------------------------------------------------ the host: what they see
## On their way: somebody's got their head in the boot.
func _look() -> void:
	if not car.boot_open or _flat(figure.global_position, car.global_position) > SEES:
		return
	_seen = _nearest(AT_IT)
	if _seen == 0:
		return
	_hurry = true
	Net.send("own_hurry")
	hud.say(_name(), "Oi! That's my car!", 2.5)


func _at_car() -> void:
	var model := car
	var open: bool = model.boot_open
	var at_it := _nearest(AT_IT)
	if at_it == 0 and _seen != 0 and _nearest(9.0) == _seen:      # (stepping back a few yards won't do it now)
		at_it = _seen
	if at_it != 0 and (open or _seen != 0):
		await _caught(model, at_it)
	elif open or _seen != 0:
		await _robbed(model, open)
	else:
		if at_it != 0:
			hud.say(_name(), ["Evening. Quiet one, is it?", "Only me. Left something in the car.", "You lot never go home, do you?"][randi() % 3], 3.0)
		world.ambience.play_at("car_door_open", figure.global_position, -9.0, "Outside", 4.0)
		await story._wait(3.6)
		world.ambience.play_at("car_door", figure.global_position, -9.0, "Outside", 5.0)
		hud.notify("They only wanted %s. They're off back to the ward." % FORGOT[randi() % FORGOT.size()], 4.0)
	if is_instance_valid(figure) and state == "at":
		Net.send("own_go")
		_leave()


## The boot's up and there's nobody about (or there was, and they've legged it).
func _robbed(model: CarModel, open: bool) -> void:
	var gone: Array = model.get_meta("gone", [])
	await hud.say(_name(), "Who's been in my boot? %s" % ("Where's my %s?" % _thing(gone) if not gone.is_empty() else "It's soaked in there!"), 4.0)
	if open:
		story._close_boot(model)
	if model.get_meta("resolved", false):      # (you'd walked off and left it: that's been rung in already)
		return
	var risk: int = int(model.get_meta("pending", 0)) + story.LEFT_OPEN_RISK
	_settle(model, risk, true, open)
	hud.notify("They're ringing it in. (+%d%% risk)" % risk, 4.5)
	if _seen != 0:
		story.add_report("%s saw one of the guards at their boot." % _name())
	else:
		story.add_report("%s came back and found their boot open." % _name())


## You, at their boot. What you say decides how bad it is.
func _caught(model: CarModel, guard: int) -> void:
	waiting = true
	Net.send("own_wait", [true])
	if guard == story.local_player_id:
		_face()
	else:
		Net.send_to(guard, "own_face")
	var gone: Array = model.get_meta("gone", []).duplicate()
	story.flags.erase("own_out")
	await story.talk(caught_tree(_name(), _thing(gone)), guard)
	if not is_instance_valid(model) or story.ending:
		return
	waiting = false
	Net.send("own_wait", [false])
	if model.boot_open:
		story._close_boot(model)
	var pending: int = int(model.get_meta("pending", 0))
	match str(story.flags.get("own_out", "")):
		"thanks":          # nothing's gone, and you were only shutting it
			_settle(model, 0, false, false)
		"rude":
			_settle(model, pending + 10, not gone.is_empty(), false)
			story.add_report("%s didn't like your manner." % _name())
		"back":
			var had := _hand_over(guard, gone)
			if had.size() == gone.size():
				_settle(model, 5, false, false)
				hud.notify("You gave it back. They'll be keeping an eye on you. (+5% risk)", 5.0)
			else:
				await hud.say(_name(), "Where is it, then? ...You haven't got it. Right. I'm having a word with your boss.", 4.5)
				_settle(model, pending, true, false)
				story.add_report("%s knows you took something from their boot." % _name())
		"found":           # they believe you: but it's gone, and they'll tell everybody
			_settle(model, pending, true, true)
			hud.notify("They believed you. They'll still be ringing the police about it. (+%d%% risk)" % pending, 5.0)
		"blame":
			if randf() < 0.5:
				await hud.say(_name(), "Which way? Right. If I get hold of him...", 3.5)
				_settle(model, int(pending * 0.5), true, false)
				hud.notify("They've gone for it. (+%d%% risk)" % int(pending * 0.5), 4.5)
			else:
				await hud.say(_name(), "I've just come from over there. There's nobody. ...What's your name?", 4.0)
				_settle(model, pending + 10, true, false)
				story.add_report("%s doesn't believe a word of it." % _name())


## You look round at them.
func _face() -> void:
	if story.camera.focus:
		story.camera.unzoom()
		await story._wait(0.45)
	if is_instance_valid(figure):
		story.camera.turn_to(figure.global_position, -0.12)


## It's dealt with: whoever's watching the boot (shift.gd _watch_boot) needn't.
func _settle(model: CarModel, risk: int, paper: bool, open: bool) -> void:
	model.set_meta("resolved", true)
	model.set_meta("pending", 0)
	if risk > 0:
		story.add_risk(risk)
	if paper:
		story._in_the_paper(model, open)


## Host: guard `id` hands back what they took, if it's still in their hands. Returns what they had.
func _hand_over(id: int, ids: Array) -> Array:
	var had := []
	if id == story.local_player_id:
		for i in ids:
			if story.carrying.has(i):
				had.append(i)
		drop(had)
	else:      # (a guest's hands are their own business: if it isn't in a box, they've got it)
		for i in ids:
			if not SaveGame.stash().has(i) and not SaveGame.hut_stash().has(i):
				had.append(i)
		Net.send_to(id, "own_back", [had])
	return had


func drop(ids: Array) -> void:
	for i in ids:
		story.carrying.erase(i)
	story._update_carry()


## The conversation. `thing`: the best of what's missing ("" = nothing is).
static func caught_tree(owner: String, thing: String) -> Dictionary:
	if thing == "":
		return {"id": "own_caught", "start": "a", "nodes": {
			"a": {"speaker": owner, "text": "What are you doing in my boot?", "options": [
				{"text": "It was open. I was shutting it for you.", "next": "b", "safe": true, "effects": [{"flag": "own_out", "value": "thanks"}]},
				{"text": "Your light was on. You'd have had a flat battery.", "next": "c", "effects": [{"flag": "own_out", "value": "thanks"}]},
				{"text": "Checking. It's a car park. I check cars.", "next": "d", "effects": [{"flag": "own_out", "value": "rude"}]}]},
			"b": {"speaker": owner, "text": "...Was it? I'd forget my own head. Thanks.", "next": ""},
			"c": {"speaker": owner, "text": "There's a light in there? Well. Ta very much.", "next": ""},
			"d": {"speaker": owner, "text": "Do you now. I'll see what your boss says about that.", "next": ""}}}
	return {"id": "own_caught_gone", "start": "a", "nodes": {
		"a": {"speaker": owner, "text": "What are you doing in my boot? ...Hang on. Where's my %s?" % thing, "options": [
			{"text": "Here. I was keeping hold of it for you. Your boot was open.", "next": "b", "safe": true, "effects": [{"flag": "own_out", "value": "back"}]},
			{"text": "It was like this when I got here. I'm sorry.", "next": "c", "effects": [{"flag": "own_out", "value": "found"}]},
			{"text": "There was a man. He ran off that way, just now.", "next": "", "effects": [{"flag": "own_out", "value": "blame"}]}]},
		"b": {"speaker": owner, "text": "Were you. ...Go on, then. Give it here.", "next": ""},
		"c": {"speaker": owner, "text": "I don't believe it. In a hospital car park. What's wrong with people?", "next": ""}}}


# ------------------------------------------------------------------ odds and ends
func _name() -> String:
	return who if who != "" else "Car owner"


## "guitar": the best of what's gone.
func _thing(ids: Array) -> String:
	var best := ""
	for id in ids:
		if best == "" or int(BootItems.info(id)[1]) > int(BootItems.info(best)[1]):
			best = id
	return "" if best == "" else story._bare(str(BootItems.info(best)[0])).get_slice(" in a ", 0)


## Where the guard is who's stood in their way (within a step and a half), or INF.
func _someone(p: Vector3) -> Vector3:
	for n in get_tree().get_nodes_in_group("on_foot"):
		if n != figure and _flat(p, (n as Node3D).global_position) < 1.45:
			return (n as Node3D).global_position
	return Vector3.INF


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The guard nearest the car, if there's one within r metres (a player id, 0 = nobody).
func _nearest(r: float) -> int:
	var best := 0
	var d := r
	if story.roam and story.roam.outside and _flat(story.camera.global_position, car.global_position) < d:
		d = _flat(story.camera.global_position, car.global_position)
		best = story.local_player_id
	var coop = get_tree().root.find_child("Coop", true, false)
	if coop:
		for id in coop._guards:
			var g: Dictionary = coop._guards[id]
			var o: float = _flat((g.xf as Transform3D).origin, car.global_position)
			if int(g.state) == 2 and o < d:
				d = o
				best = id
	return best


# ------------------------------------------------------------------ guests
func guest_event(what: String, a: Array) -> bool:
	match what:
		"own_come":
			_start(str(a[0]), int(a[1]))
		"own_hurry":
			_hurry = true
		"own_wait":
			waiting = bool(a[0])
		"own_face":
			_face()
		"own_go":
			if is_instance_valid(figure):
				_leave()
		"own_back":
			drop(a[0])
		_:
			return false
	return true
