extends SceneTree
## Checks the ambulance (it gets there, the traffic lets it through, it goes away again) and the fox.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/town_test.gd
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var city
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
	city = world.lot.city
	story._to_end = "test"     # (nobody else turns up)


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 200
	Engine.time_scale = 10.0
	sg.new_game(1)
	await load_night(5)
	await _ambulance()
	await _fox()
	story.ending = true
	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)


func _ambulance() -> void:
	print("---- an ambulance")
	if is_instance_valid(city._ambulance):
		city._ambulance.free()
	for c in city._cars.duplicate():
		if not c.near:
			c.node.free()
			city._cars.erase(c)
	city._spawn_t.far = 9999.0
	city._spawn(false, 60.0, -1.0)            # one going its way, one coming at it
	city._spawn(false, -20.0, 1.0)
	var with_it: Dictionary = city._cars[-2]
	var against: Dictionary = city._cars[-1]
	with_it.speed = 6.0
	city.send_ambulance(100.0)                # (105 m along the road)
	var amb = city._ambulance
	amb.wait = 40.0
	var nearest := [99.0]
	var over := [0.0, 0.0]
	await until(func():
		for c in [with_it, against]:
			if is_instance_valid(c.node) and absf(c.node.position.x - amb.position.x) < 4.6:
				nearest[0] = minf(nearest[0], absf(c.node.position.z - amb.position.z))
		over[0] = maxf(over[0], with_it.over)
		over[1] = maxf(over[1], against.over)
		return amb.state == "stopped", 60.0)
	check("it gets to A&E", amb.state == "stopped" and amb.position.distance_to(amb.STOP) < 0.3, [amb.state, amb.position])
	check("the traffic pulls over for it, both ways", over[0] > 0.9 and over[1] > 0.6, over)
	check("...and it gets past without touching them", nearest[0] > 1.95, nearest)
	check("...then they carry on", await until(func(): return with_it.over == 0.0, 20.0))
	check("blue lights going", amb.blues)
	await until(func(): return amb.state == "backing", 60.0)
	check("they're off once whoever it was is inside", not amb.blues)
	await until(func(): return amb.state == "leaving", 90.0)
	check("it backs out onto the road", absf(amb.position.z - amb.ROAD_Z) < 1.0, amb.position)
	check("...pointing the way it's going", absf(wrapf(amb.rotation.y + PI * 0.5, -PI, PI)) < 0.35, amb.rotation.y)
	check("and away", await until(func(): return not is_instance_valid(amb), 60.0))


func _fox() -> void:
	print("---- a fox")
	var Fox = load("res://scripts/world/fox.gd")
	var ev = story.events
	var hit := []
	stand(Vector3(17.0, 0, 5.0))
	story.roam._set_outside(false)
	for way in Fox.WAYS.size():
		for back in [false, true]:
			ev.send_fox(way, back)
			var seen := {}
			var done: bool = await until(func():
				if is_instance_valid(ev.fox) and not ev.fox.is_queued_for_deletion():
					seen[ev.fox.state] = true
					if not clear_at(ev.fox.position):
						hit.append([way, back, ev.fox.position])
				return not is_instance_valid(ev.fox), 90.0)
			check("way %d%s: it comes and goes, and stops for a look" % [way, " backwards" if back else ""], done and seen.has("look") and not seen.has("bolt"), seen.keys())
	check("it never walks through anything", hit.is_empty(), hit.slice(0, 4))

	story.roam._set_outside(true)
	stand(Vector3(3.5, 0, -6.0))
	ev.send_fox(0, false)
	await until(func(): return ev.fox.state == "bolt", 60.0)
	var gap: float = ev.fox._flat(cam.global_position)
	check("it runs when you're near", ev.fox.state == "bolt" and gap < Fox.SHY + 0.5, [ev.fox.state, gap])
	hit = []
	var away := [true]
	var last := [gap]
	await until(func():
		if is_instance_valid(ev.fox) and not ev.fox.is_queued_for_deletion():
			if not clear_at(ev.fox.position):
				hit.append(ev.fox.position)
			away[0] = away[0] and ev.fox._flat(cam.global_position) > last[0] - 1.0
			last[0] = maxf(last[0], ev.fox._flat(cam.global_position))
		return not is_instance_valid(ev.fox), 20.0)
	check("...away from you, and not through a car", away[0] and hit.is_empty() and not is_instance_valid(ev.fox), [last, hit.slice(0, 3)])
	ev.send_fox(1, false)
	check("there's only the one", ev.fox != null)
	var one = ev.fox
	ev.send_fox(2, false)
	check("...at a time", ev.fox == one)


## Nothing solid where the fox is? (Parked cars, the booth, posts.)
func clear_at(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for r in story.roam.LOT_BLOCKERS + story.roam.extra_blockers:
		if (r as Rect2).grow(0.05).has_point(q):
			return false
	for c in story.roam._cars():
		if story.roam._in_car(c, q, 0.05):
			return false
	return true
