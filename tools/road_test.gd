extends SceneTree
## Checks that cars stop for people in the car park: coming in, going home, and backing out.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/road_test.gd
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var said: Array = []
const FAR := Vector3(8.0, 1.3, 4.0)


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func until(f: Callable, sec := 30.0) -> bool:      # (seconds in the game)
	var left := sec
	while not f.call():
		if left <= 0.0:
			return false
		await process_frame
		left -= root.get_process_delta_time()
	return true


func pause(sec: float) -> void:
	await until(func(): return false, sec)


func stand(x: float, z: float) -> void:
	cam.position = Vector3(x, cam.floor_y + 1.5, z)


## Metres between the car's leading end and the person (negative: it's gone through them).
func gap(car, front := true) -> float:
	var p: Vector3 = car.global_transform.affine_inverse() * Vector3(cam.position.x, car.global_position.y, cam.position.z)
	return p.z - car._model.front_plate_z if front else car._model.rear_plate_z - p.z


func honking() -> int:
	return root.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(c): return c.stream and "car_horn" in str(c.stream.resource_path)).size()


## A car on its way up the lane.
func send(p: Dictionary) -> Node:
	var c = load("res://scripts/world/visitor_car.gd").new()    # (just the car: nobody's playing the story)
	c.setup(world, p, story._bay_pos(story._take_bay(c)))
	world.add_child(c)
	return c


func _initialize() -> void:
	await process_frame
	var sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 240
	Engine.time_scale = 4.0
	sg.new_game(1)
	sg.set_progress(8, 4)
	sg.skip_title = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	world = main.world
	cam = world.camera
	story._to_end = "test"          # (nobody else turns up)
	story.hud.notify_local("", 0.1)
	await story.roam.get_up()
	story.roam._set_outside(true)
	cam.shouted_at.connect(func(who, line): said.append([who, line]))
	var people: Array = story.arrivals.filter(func(p): return not p.get("ghost", false) and p.has("reg"))

	print("---- the end of the road")
	var roam = story.roam
	stand(-3.4, 5.0)
	cam.rotation = Vector3(0, PI, 0)
	check("you can't walk off down the access road", roam._lot_free(Vector2(-3.4, 5.1)) and not roam._lot_free(Vector2(-3.4, 5.4)))
	stand(-3.4, 5.15)
	await pause(1.0)
	check("Dave says why not", roam.ROAD_LINES[0] in story.hud._note.text, story.hud._note.text)
	story.hud._note.text = ""
	await pause(6.0)
	check("...once, not over and over", roam._road_said == 1)
	roam._road_t = 0.0
	roam._road_said = 2
	await pause(1.0)
	check("...and he knows how long he's got left", "hours yet" in story.hud._note.text and int(story.hud._note.text) in [0, 6, 7, 8], story.hud._note.text)
	cam.rotation = Vector3.ZERO

	print("---- coming in")
	stand(-3.4, 14.0)
	var c = send(people[0])
	check("a car's coming", c != null and c.state == "approach")
	check("it stops for you", await until(func(): return c.sense.held and c._speed < 0.05 and c.sense.waited > 0.1), [c._speed, gap(c)])
	check("...a sensible way off", gap(c) > 1.2 and gap(c) < 2.4, gap(c))
	check("...with its brake lights on", c._tail_mat.emission_energy_multiplier > 3.0)
	check("it's patient for a second", c.sense.honks == 0)
	await until(func(): return c.sense.honks == 1, 4.0)
	check("then a tap on the horn", c.sense.honks == 1 and honking() >= 1 and said.is_empty(), [c.sense.honks, honking(), said])
	await until(func(): return c.sense.honks == 3, 14.0)
	check("then it gets cross, and says so", c.sense.honks == 3 and said.size() == 2 and said[0][0] == people[0].name and said[0] != said[1], [c.sense.honks, said])
	var words: String = story.hud._note.text
	check("...on the screen", str(said[1][1]) in words, words)
	await until(func(): return c.sense.honks == 5, 40.0)
	check("it's run out of things to say, but not of horn", c.sense.honks == 5 and said.size() == 2, [c.sense.honks, said])
	var z0: float = c.position.z
	stand(FAR.x, FAR.z)
	await until(func(): return c.position.z < z0 - 0.3, 6.0)
	check("you step aside, and off it goes", c.position.z < z0 - 0.3)
	stand(-5.2, 6.0)
	var slow := [99.0]
	var bump := [0.0]
	check("somebody beside the lane doesn't slow it down", await until(func():
		if c.position.z < 9.5 and c.position.z > 5.0:
			slow[0] = minf(slow[0], c._speed)
			bump[0] = maxf(bump[0], absf(c._pitch))
		return c.state == "waiting", 20.0) and slow[0] > 3.0 and not c.sense.held, [c.state, slow])
	check("it rocks going over the hump", bump[0] > 0.004 and bump[0] < 0.08, bump)
	c.queue_free()
	await process_frame

	print("---- right in front of it")
	stand(FAR.x, FAR.z)
	said.clear()
	c = send(people[1])
	await until(func(): return c.position.z < 20.0)
	stand(-3.4, c.position.z - c._model.front_plate_z - 2.0)
	var least := [9.0]
	await until(func():
		least[0] = minf(least[0], gap(c))
		return c._speed < 0.05 and c.sense.waited > 0.3, 8.0)
	check("you jump out two metres off: it stops, and it's never on top of you", least[0] > 0.0 and gap(c) < 1.6, [least, gap(c)])
	check("...and you hear about it", said.size() == 1 and c.sense.honks >= 1, said)
	stand(FAR.x, FAR.z)
	await until(func(): return c.state == "waiting", 20.0)
	c.queue_free()
	await process_frame
	stand(-3.4, -3.6)
	c = send(people[2])
	check("stood past the window, by the barrier: it still pulls up at the window", await until(func(): return c.state == "waiting", 25.0), [c.state, gap(c)])

	print("---- backing out")
	stand(-3.4, 14.0)
	c.reverse_out()
	await until(func(): return c.sense.held and c.sense.waited > 0.2, 15.0)
	check("turned away and backing out: it stops for you behind it", c.sense.held and gap(c, false) > 1.2 and gap(c, false) < 2.4 and c.state == "leaving", [gap(c, false), c.state])
	stand(FAR.x, FAR.z)
	check("...and goes when you've gone", await until(func(): return not is_instance_valid(c) or c.state == "gone", 25.0))

	print("---- going home")
	var l = story._leavers.filter(func(x): return is_instance_valid(x))[0]
	said.clear()
	stand(l.position.x, -7.6)
	l.go()
	await until(func(): return l.sense.waited > 0.2, 12.0)
	check("a car pulling out of its bay stops for you", l.sense.held and l._speed < 0.05 and gap(l) > -0.1, [gap(l), l._speed])
	await until(func(): return l.sense.honks >= 2, 10.0)
	check("...and it's been a long shift", said.size() >= 1 and said[0][0] == "" and "The driver, out of the car window" in story.hud._note.text, said)
	stand(FAR.x, FAR.z)
	check("...it gets home", await until(func(): return not is_instance_valid(l) or l.state == "gone", 60.0))

	print("---- a friend, and the 3am one")
	var pal := Node3D.new()          # (another guard's figure, as coop.gd marks them)
	pal.add_to_group("on_foot")
	world.add_child(pal)
	pal.global_position = Vector3(-3.2, -0.15, 12.0)
	said.clear()
	c = send(people[0])
	await until(func(): return c.sense.waited > 6.0, 30.0)
	check("it stops for the other guard too, and doesn't shout at you about it", c.sense.held and c.sense.honks >= 2 and said.is_empty(), [c.sense.honks, said])
	pal.queue_free()
	await until(func(): return c.state == "waiting", 20.0)
	c.queue_free()
	await pause(3.0)
	var ghost: Array = story.arrivals.filter(func(p): return p.get("ghost", false))
	var before := honking()
	stand(-3.4, 14.0)
	c = send(ghost[0])
	await until(func(): return c.sense.waited > 20.0, 60.0)
	check("TKM 117 stops as well. It doesn't sound its horn", c.sense.held and c.sense.waited > 20.0 and c.sense.honks == 0 and honking() <= before and said.is_empty(), [c.sense.waited, c.sense.honks, said])
	story.roam._set_outside(false)
	check("go indoors, and it comes on", await until(func(): return c.state == "waiting", 20.0))

	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
