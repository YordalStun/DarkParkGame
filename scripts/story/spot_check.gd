extends Node
## Night four on (single player): the area supervisor's spot check. His van pulls up behind the hut, he walks
## round to the back door, and he knocks. What you say decides how long you've got and how hard he looks:
##
##   "Come in."                  he comes in and has a quick look. A crate under the desk is fine.
##   "Give me a minute."         he'll wait outside, once: long enough to push the crate under the desk.
##   "There's a car waiting."    if there is, he'll let you get on with it. If there isn't, he knows you're
##                               up to something, and he looks under the desk as well.
##
## Out in the car park you can walk up and talk to him: send him off to look at something, once.
## Don't do it with somebody's video recorder under your arm.

const PersonModel := preload("res://scripts/world/person_model.gd")
const Gait := preload("res://scripts/world/gait.gd")

const WorksVan := preload("res://scripts/world/works_van.gd")

const G := -0.15
const DOOR := Vector3(0.9, G, 2.55)         ## outside the back door
const WALK_IN := [Vector3(0.6, G, 6.6), Vector3(-1.5, G, 6.7), Vector3(-2.3, G, 6.3), Vector3(-2.3, G, 4.7), Vector3(0.9, G, 4.2), DOOR]   ## (round the front of the van and through the gap in the rail)
const ROW_C := [Vector3(-2.3, G, 4.2), Vector3(-6.3, G, 0.0), Vector3(-6.3, G, -6.6), Vector3(-6.3, G, -14.0)]
const PATIENCE := 16.0                      ## seconds he'll stand in the rain for you
const FOR_A_CAR := 45.0                     ## or for somebody at the window

var story
var world
var hud
var man: Node3D
var van: Node3D
var state := ""             ## "" | "van" | "walking" | "door" | "waiting" | "inside" | "away" | "leaving"
var thorough := false       ## he smells a rat: under the desk as well
var stalled := false        ## (once is enough)
var _body: Node3D
var _path: Array = []
var _phase := 0.0
var _talking := false
var _sent := false


func setup(p_story) -> void:
	story = p_story
	world = p_story.world
	hud = p_story.hud


func busy() -> bool:
	return state != ""


# ------------------------------------------------------------------ the visit
func visit(now := false) -> void:
	if busy() or story.ending:
		return
	state = "van"
	thorough = false
	stalled = false
	_sent = false
	hud.notify("Headlights behind the hut: the area supervisor's van. He'll be at the door in a minute.", 7.0)
	van = WorksVan.new()
	world.add_child(van)
	van.setup(world)
	van.arrive()
	hud.tip("inspection", "The area supervisor checks the hut now and then. If the storage crate's out in the open with stolen things in it, he'll find them. Hide it under the desk (open the crate). He'll knock first: you can keep him waiting, once.")
	await story._wait(8.0 if now else 12.0)
	if story.ending:
		return
	_appear()
	state = "walking"
	await _walk(WALK_IN)
	if story.ending:
		return
	state = "door"
	if in_hut():
		await _knock()
	if story.ending:
		return
	await _inside()
	if story.ending:
		return
	state = "leaving"
	man.visible = true
	man.global_position = DOOR
	var back: Array = WALK_IN.slice(0, -1)
	back.reverse()
	await _walk(back + [van.door()])
	man.queue_free()
	man = null
	world.ambience.play_at("car_door", van.door(), -6.0, "Outside", 6.0)
	await van.leave()
	van = null
	state = ""


func in_hut() -> bool:
	return story.roam == null or not story.roam.outside


## At the door. You're in the hut.
func _knock() -> void:
	while true:
		world.ambience.play_at("knock", world.booth.door.global_position + Vector3(0, 1.2, 0), -5.0, "Interior", 3.0)
		await story._wait(1.0)
		var car := _somebody_waiting()
		story.flags.erase("sup")
		await story.talk(door_tree(stalled, car), story.local_player_id)
		if story.ending:
			return
		match str(story.flags.get("sup", "")):
			"wait":
				stalled = true
				state = "waiting"
				hud.notify("He's waiting outside. You've got a quarter of a minute, if that.", 4.0)
				await story._wait(PATIENCE)
				state = "door"
				if story.ending:
					return
				await hud.say("Supervisor", "That's long enough. I'm getting wet.", 2.5)
				return
			"car":
				if not car:
					thorough = true
					return
				stalled = true
				state = "waiting"
				var left := FOR_A_CAR
				while left > 0.0 and _somebody_waiting() and not story.ending:
					await story._wait(0.5)
					left -= 0.5
				state = "door"
				if left <= 0.0:
					await hud.say("Supervisor", "Are they moving in? Right, I'm coming in.", 2.5)
				return
			_:
				return


func _somebody_waiting() -> bool:
	return story.current != null and is_instance_valid(story.current) and story.current.state in ["approach", "waiting"]


## He has his look.
func _inside() -> void:
	state = "inside"
	if story.roam:
		story.roam.swing_door()
	world.ambience.play_at("door_open_close", world.booth.door.global_position, -6.0, "Interior", 3.0)
	var home: bool = in_hut()
	man.global_position = world.booth.global_position + Vector3(0.9, 0.0, 1.2)
	man.rotation.y = PI
	Gait.stand(_body)
	if home:
		await hud.say("Supervisor", "Funny. I didn't see a car. Budge up, I'll have a proper look." if thorough else "Just a spot check, don't mind me.", 3.0)
	else:
		hud.notify("The area supervisor's let himself into the hut while you're out here.", 5.0)
		await story._wait(8.0)
	if story.ending:
		return
	var hidden: bool = world.booth.crate_hidden and not thorough
	var hot := []
	for id in SaveGame.stash():   # hidden under the desk, only the big things still show
		if not BootItems.is_story(id) and (not hidden or BootItems.is_big(id)):
			hot.append(id)
	if home:
		for id in story.carrying:
			if not BootItems.is_story(id):
				hot.append(id)
	if hot.is_empty():
		if home:
			await hud.say("Supervisor", ["All in order. Carry on.", "Hm. Fair enough. Get that heater looked at.", "Right. You want to get some sleep, son."][randi() % 3], 2.5)
		else:
			hud.notify("He's had a look round, left the light on and gone.", 5.0)
	else:
		if home:
			if thorough and world.booth.crate_hidden:
				await hud.say("Supervisor", "And what's this doing under here?", 2.5)
			await hud.say("Supervisor", "...Hang on. What's all this? A %s? That's been reported stolen." % story._bare(str(BootItems.info(hot[0])[0])), 4.5)
			await hud.say("Supervisor", "I'm taking it. And Dale's hearing about this first thing.", 3.5)
		else:
			hud.notify("He's come out with a %s under his arm. He'll be ringing Dale." % story._bare(str(BootItems.info(hot[0])[0])), 6.0)
		var keep := []
		for id in SaveGame.stash():
			if BootItems.is_story(id) or (hidden and not BootItems.is_big(id)):
				keep.append(id)
		SaveGame.set_stash(keep)
		world.booth.show_crate(keep)
		if home:
			_empty_hands()
		_told_on("The area supervisor found stolen goods in the hut.")
	if story.roam:
		story.roam.swing_door()
	world.ambience.play_at("door_open_close", world.booth.door.global_position, -6.0, "Interior", 3.0)


func _empty_hands() -> void:
	story.carrying = story.carrying.filter(func(id): return BootItems.is_story(id))
	story._update_carry()


func _told_on(why: String) -> void:
	story.add_risk(60)
	story.add_report(why)
	story.add_report("He's told Dale.")


# ------------------------------------------------------------------ out in the car park
func _on_man() -> void:
	if _talking or story.roam == null or not story.roam.outside or not state in ["walking", "away", "leaving"]:
		return
	_talking = true
	_face(story.camera.global_position)
	story.camera.turn_to(man.global_position, -0.1)
	var hot: Array = story.carrying.filter(func(id): return not BootItems.is_story(id))
	if not hot.is_empty():
		await hud.say("Supervisor", "Evening. What's that you've got there? A %s?" % story._bare(str(BootItems.info(hot[0])[0])), 3.5)
		await hud.say("Supervisor", "...I had a phone call about one of them. Give it here.", 3.5)
		_empty_hands()
		_told_on("The area supervisor caught you with it in your hands.")
	elif state != "walking" or _sent:
		await hud.say("Supervisor", ["I'll not keep you. Mind how you go.", "Shouldn't you be in your hut?"][randi() % 2], 2.5)
	else:
		story.flags.erase("sup")
		await story.talk(outside_tree(), story.local_player_id)
		if story.flags.get("sup", "") == "away" and is_instance_valid(man) and not story.ending:
			_sent = true
			state = "away"
			var back: Array = ROW_C.duplicate()
			back.reverse()
			_path = ROW_C + [Vector3.INF] + back + WALK_IN.slice(-2)      # (INF: he stands and looks at it)
			hud.notify("He's gone to have a look at Row C. You've got about a minute.", 5.0)
	_talking = false


# ------------------------------------------------------------------ what's said
static func door_tree(stalled: bool, car: bool) -> Dictionary:
	var opts := [{"text": "It's open. Come in.", "next": "in", "safe": true, "effects": [{"flag": "sup", "value": "in"}]}]
	if not stalled:
		opts.append({"text": "Give us a minute, I've just mopped.", "next": "wait", "effects": [{"flag": "sup", "value": "wait"}]})
	opts.append({"text": "Can't stop, there's a car at the window.", "next": "car" if car else "nocar", "effects": [{"flag": "sup", "value": "car"}]})
	return {"id": "sup_door", "start": "a", "nodes": {
		"a": {"speaker": "Supervisor", "text": "Evening. Area supervisor. Spot check.", "options": opts},
		"in": {"speaker": "Supervisor", "text": "Ta.", "next": ""},
		"wait": {"speaker": "Supervisor", "text": "Mopped? In this weather? ...One minute. I'm stood in a puddle.", "next": ""},
		"car": {"speaker": "Supervisor", "text": "So there is. Go on, see to them. I'll wait.", "next": ""},
		"nocar": {"speaker": "Supervisor", "text": "What car?", "next": ""}}}


static func outside_tree() -> Dictionary:
	return {"id": "sup_out", "start": "a", "nodes": {
		"a": {"speaker": "Supervisor", "text": "Evening. Area supervisor. What are you doing out here?", "options": [
			{"text": "Just on my way back in.", "next": "b", "safe": true, "effects": [{"flag": "sup", "value": "in"}]},
			{"text": "There's something up with Row C. You ought to look.", "next": "c", "effects": [{"flag": "sup", "value": "away"}]},
			{"text": "Fresh air.", "next": "d", "effects": [{"flag": "sup", "value": "in"}]}]},
		"b": {"speaker": "Supervisor", "text": "After you, then.", "next": ""},
		"c": {"speaker": "Supervisor", "text": "Row C. It's always Row C. ...You stay here. I'll have a look.", "next": ""},
		"d": {"speaker": "Supervisor", "text": "You're paid for the air in there.", "next": ""}}}


# ------------------------------------------------------------------ the man himself
func _appear() -> void:
	man = Node3D.new()
	man.name = "Supervisor"
	man.add_to_group("splashers")
	man.add_to_group("on_foot")
	world.add_child(man)
	_body = PersonModel.build({"coat": "long", "top": Color(0.12, 0.13, 0.18), "trousers": Color(0.1, 0.1, 0.12),
		"skin": Color(0.88, 0.72, 0.62), "hair": Color(0.25, 0.22, 0.2), "hair_style": "cap", "cap": Color(0.08, 0.09, 0.12)}, "")
	man.add_child(_body)
	man.global_position = van.door()
	var it := Interactable.new()
	it.outdoor = true
	it.prompt = "Talk to the supervisor"
	it.add_box(Vector3(0.9, 1.9, 0.9), Vector3(0, 0.95, 0))
	man.add_child(it)
	it.activated.connect(_on_man)


## Walks him along `path`. Sending him off somewhere (see _on_man) swaps it for a longer one.
func _walk(path: Array) -> void:
	_path = path.duplicate()
	while not _path.is_empty() and is_instance_valid(man) and not story.ending:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		if _talking:
			Gait.stand(_body)
			continue
		if _path[0] == Vector3.INF:
			_path.pop_front()
			Gait.stand(_body)
			await story._wait(9.0)
			if not story.ending and in_hut() == false:
				hud.say("Supervisor", "(He's stood looking at Row C. He's not going any nearer.)", 3.5)
			continue
		var p := man.global_position
		var to: Vector3 = _path[0] - p
		to.y = 0.0
		if to.length() < 0.15:
			_path.pop_front()
			continue
		var dir := to.normalized()
		if to.length() > 1.5 and story.events:
			dir = story.events._steer(p, dir)
			if dir == Vector3.ZERO:
				dir = to.normalized()
		if _in_the_way(p + dir * 0.6):      # (you're stood in front of him)
			Gait.stand(_body)
			continue
		man.global_position += dir * minf(1.25 * delta, to.length())
		man.rotation.y = lerp_angle(man.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 7.0))
		_phase += delta * 1.25 / 0.7 * PI
		_body.position.y = Gait.walk(_body, _phase, 0.85)
	if is_instance_valid(man):
		Gait.stand(_body)
		_face(world.booth.door.global_position)


func _in_the_way(p: Vector3) -> bool:
	if story.roam == null or not story.roam.outside:
		return false
	var c: Vector3 = story.camera.global_position
	return Vector2(c.x - p.x, c.z - p.z).length() < 0.55


func _face(at: Vector3) -> void:
	man.rotation.y = atan2(at.x - man.global_position.x, at.z - man.global_position.z)
