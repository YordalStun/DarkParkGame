extends SceneTree
## Checks the heartbeat (when it beats, and when it doesn't) and the officer's torch at the side window.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/nerves_test.gd
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var ev
var nerves
var sg


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func until(f: Callable, sec := 60.0) -> bool:      # (seconds in the game)
	var left := sec
	while not f.call():
		if left <= 0.0:
			return false
		await process_frame
		left -= root.get_process_delta_time()
	return true


func pause(sec: float) -> void:
	await until(func(): return false, sec)


func stand(p: Vector3) -> void:
	cam.position = Vector3(p.x, cam.floor_y + 1.5, p.z)


func load_night(n: int) -> void:
	sg.set_progress(8, n)
	sg.skip_title = true
	if current_scene:
		current_scene.queue_free()
		await process_frame
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	world = main.world
	cam = world.camera
	ev = story.events
	nerves = ev.nerves
	story._to_end = "test"     # (nobody else turns up)
	await story.roam.get_up()


## The worst it gets in the next `sec` seconds.
func worst(sec: float) -> float:
	var w := [0.0]
	await until(func():
		w[0] = maxf(w[0], nerves.danger())
		return false, sec)
	return w[0]


func officer(at: Vector3) -> void:
	if is_instance_valid(ev.police):
		ev.police.free()
	ev.police_walk(true)
	ev._peered = true
	ev._path = [at]
	ev.police.global_position = at
	ev._police_wait = true       # (stays there)


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 200
	Engine.time_scale = 6.0
	sg.new_game(1)
	await load_night(3)
	var car = world.lot.cars[1]
	var by: Vector3 = car.global_transform * Vector3(0, 0, car.rear_plate_z - 0.8)
	var near := by + Vector3(-5.0, 0, 0)
	story.roam._set_outside(true)

	print("---- nothing to worry about")
	stand(by)
	check("out for a walk: calm", nerves.danger() == 0.0)
	officer(near)
	check("the police nearby, and you've done nothing: still calm", nerves.danger() == 0.0, nerves.danger())

	print("---- something to worry about")
	story.carrying = ["camera"]
	check("...with a camera under your arm: not calm", nerves.danger() > 0.8, nerves.danger())
	officer(by + Vector3(-13.0, 0, 0))
	check("not so bad when they're further off", nerves.danger() > 0.1 and nerves.danger() < 0.45, nerves.danger())
	officer(by + Vector3(-30.0, 0, 0))
	check("and nothing at all across the lot", nerves.danger() == 0.0, nerves.danger())
	story.carrying = ["newsletter"]
	officer(near)
	check("a newsletter's nobody's business", nerves.danger() == 0.0, nerves.danger())
	story.carrying.clear()
	car.open_boot_lid()
	check("stood at an open boot: that's as bad", nerves.danger() > 0.8, nerves.danger())
	var n: int = nerves.beats
	await pause(6.0)
	var fast: int = nerves.beats - n
	check("you can hear it", fast >= 10 and nerves._edge.modulate.a > 0.4, [fast, nerves._edge.modulate.a])
	officer(by + Vector3(-12.0, 0, 0))
	await pause(4.0)
	n = nerves.beats
	await pause(6.0)
	check("slower when they're further away", nerves.beats - n < fast and nerves.beats - n >= 5, [nerves.beats - n, fast])
	stand(Vector3(17.0, 0, 4.0))
	officer(near)
	check("walk off, and you still know he's about to find it", nerves.danger() > 0.4 and nerves.danger() < 0.75, nerves.danger())
	car.close_boot_lid()
	await pause(1.0)
	check("shut it, and that's that", nerves.danger() == 0.0, nerves.danger())
	await pause(5.0)
	n = nerves.beats
	await pause(4.0)
	check("...it goes quiet again", nerves.beats == n and nerves._edge.modulate.a < 0.02, [nerves.beats - n, nerves._edge.modulate.a])

	print("---- somebody pulls in")
	ev.police.free()
	stand(by)
	car.open_boot_lid()
	await pause(0.5)
	var v = load("res://scripts/world/visitor_car.gd").new()
	v.setup(world, story.arrivals[0], Vector3(-4.55, -0.15, -11.9))
	world.add_child(v)
	await pause(0.6)
	check("headlights, and you're at a boot: that makes you jump", nerves.worry > 0.3, nerves.worry)
	await pause(9.0)
	check("...it wears off", nerves.worry < 0.05, nerves.worry)
	v.queue_free()
	car.close_boot_lid()

	print("---- in the hut")
	story.roam._set_outside(false)
	cam.position = world.booth.to_global(Vector3(0.4, 1.5, 0.4))
	sg.set_stash(["radio"])
	world.booth.set_crate_hidden(false, false)
	officer(Vector3(-4.4, -0.15, 3.0))
	check("he's only passing: calm", nerves.danger() == 0.0, nerves.danger())
	ev._diverted = true
	check("he's coming over, and the crate's out", nerves.danger() > 0.6, nerves.danger())
	world.booth.set_crate_hidden(true, false)
	check("the crate's under the desk: fine", nerves.danger() == 0.0, nerves.danger())
	sg.set_stash([])
	ev.police.free()

	print("---- his torch")
	ev._police_wait = false
	ev.police_walk(true)
	var lit := [0.0, INF, -INF, 0.0]
	await until(func():
		if ev._peer_t > 0.0:
			lit[0] = maxf(lit[0], ev._police_torch.light_energy)
			# Where the middle of the beam comes in, across the line of the side window (x = the hut's left wall).
			var from: Vector3 = ev._police_torch.global_position
			var dir: Vector3 = -ev._police_torch.global_basis.z
			var k: float = (world.booth.global_position.x - 1.3 - from.x) / dir.x
			lit[1] = minf(lit[1], (from + dir * k).z)
			lit[2] = maxf(lit[2], (from + dir * k).z)
			lit[3] = ev.police.global_position.z
		return ev.police.global_position.z < -3.0, 40.0)
	check("he stops and shines it in at the window", lit[0] > 5.0, lit)
	check("...from one end to the other", lit[2] - lit[1] > 1.0, lit)
	check("...then gets on with his walk, the torch as it was", ev._police_torch.light_energy == 3.0 and absf(ev._police_torch.rotation_degrees.x + 18.0) < 0.1, ev._police_torch.rotation_degrees)
	check("only the once", ev._peered and ev._peer_t <= 0.0)
	story.ending = true
	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
