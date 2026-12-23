extends SceneTree
## Checks people coming back to their cars: they find their way, what they see, what you can say.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/owners_test.gd [-- --part=walk|caught]
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var own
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


## By the back of the car.
func at_boot(car) -> void:
	stand(car.global_transform * Vector3(0, 0, car.rear_plate_z - 0.8))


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
	own = story.events.owners
	story._to_end = "test"     # (nobody else turns up)
	sg.add_upgrade("boot_wedge")
	await story.roam.get_up()
	story.roam._set_outside(true)


## Open a boot, with what's in it known, and take some of it.
func open_up(car, ids: Array, take: int) -> void:
	for m in ["opened", "resolved", "pending", "taken", "gone", "items"]:
		if car.has_meta(m):
			car.remove_meta(m)
	story.carrying.clear()
	at_boot(car)
	car.set_meta("opened", true)
	car.set_meta("pending", 0)
	car.set_meta("taken", 0)
	story._show_boot_open(car, ids, true)
	story._watch_boot(car)
	for i in take:
		story._host_take(car, i, story.local_player_id)
	await pause(1.0)


## Waits for the question and gives answer `i`.
func answer(i: int) -> bool:
	var asked: bool = await until(func(): return story.dialog._awaiting)
	if asked:
		story.dialog.submit_choice(i, story.local_player_id)
		await until(func(): return not story.dialog.active)
		await pause(0.5)
	return asked


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 200
	Engine.time_scale = 12.0
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
	sg.new_game(1)
	for t in ["", "thing"]:
		check("the conversation's sound (%s)" % ("nothing gone" if t == "" else "something gone"), load("res://scripts/story/dialog.gd").validate(own_tree(t)).is_empty())
	await load_night(5)
	if part != "caught":
		await _walking()
	if part != "walk":
		await _seeing()
	story.ending = true
	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)


const FAR := Vector3(8.0, 1.4, 4.0)


func _walking() -> void:
	print("---- they only want their glasses")
	stand(FAR)
	var lost := []
	for c in own._cars():
		own.come(c)
		var key: String = story._boot_key(c)
		if not await until(func(): return own.state == "at", 90.0):
			lost.append([key, own.state, own.figure.global_position if own.figure else null])
			own._clear()
			continue
		var side: Vector3 = own.figure.global_position - c.global_position
		if Vector2(side.x, side.z).length() > 2.2:
			lost.append([key, "stood", side])
		if not await until(func(): return own.state == "", 90.0):
			lost.append([key, "never left", own.figure.global_position])
			own._clear()
	check("they find their way to every car on the lot, and home again", lost.is_empty(), lost)
	check("...and it costs you nothing", story.risk == 0 and sg.reports() == 0, [story.risk, sg.reports()])

	print("---- getting in the way of things")
	var l = story._leavers[0]
	own.come(l._model)
	story._leaver_go(l)
	await until(func(): return own.state == "at", 90.0)
	check("nobody drives off while they're in it", l.state == "parked")
	check("...they go when they've finished", await until(func(): return l.state == "leaving", 90.0))
	await until(func(): return own.state == "", 90.0)
	check("there's only ever one at a time", own.come() and not own.come())
	own._clear()


func _seeing() -> void:
	print("---- a boot left open")
	var car = world.lot.cars[1]
	await open_up(car, ["radio", "vcr"], 0)
	var picks := {}
	for i in 60:
		var got = own._pick()
		picks[got] = picks.get(got, 0) + 1
	check("it's most likely to be somebody whose boot's up", picks.get(car, 0) > 15, picks.values())
	own.come(car)
	await until(func(): return own.figure.global_position.x > car.global_position.x - 14.0, 60.0)
	stand(car.global_position + Vector3(2.0, 0, 7.5))      # (near enough that nobody's rung in yet, too far to be you)
	await until(func(): return car.get_meta("resolved", false), 60.0)
	check("they come back to an open boot: that's risk, and a report", story.risk == 20 and sg.reports() == 1, [story.risk, sg.reports()])
	await until(func(): return own.state == "", 90.0)
	check("...they shut it themselves", not car.boot_open)
	await pause(4.0)
	check("...and it only counts once", story.risk == 20 and sg.reports() == 1, [story.risk, sg.reports()])

	await open_up(car, [], 0)
	stand(FAR)
	await until(func(): return car.get_meta("resolved", false), 10.0)
	own.come(car)
	await until(func(): return own.state == "going", 60.0)
	check("walk off and leave one open, and they come back as well: that's still only one", story.risk == 40 and sg.reports() == 2 and not car.boot_open, [story.risk, sg.reports()])
	await until(func(): return own.state == "", 90.0)
	sg.data.reports = 1

	print("---- shut it in time")
	car = world.lot.cars[0]
	await open_up(car, ["camera"], 1)
	own.come(car)
	await until(func(): return own.figure.global_position.x > car.global_position.x - 16.0, 60.0)
	story._close_boot(car)
	var before: int = story.risk
	await until(func(): return own.state == "at", 60.0)
	check("shut before they're near: they haven't a clue", own._seen == 0 and not story.dialog.active)
	await until(func(): return own.state == "", 90.0)
	check("...even with their camera in your hand", story.risk == before and story.carrying == ["camera"], [story.risk, story.carrying])

	stand(FAR)
	check("...though it may be missed later on", await until(func(): return car.get_meta("resolved", false), 10.0))
	sg.data.reports = 1                      # (whether it was is down to luck)
	story.risk = 0

	print("---- caught at it")
	car = world.lot.cars[1]
	await open_up(car, ["toolbox"], 0)
	own.come(car)
	check("they see you from a way off, and hurry", await until(func(): return own._hurry, 60.0) and own._seen == story.local_player_id)
	before = story.risk
	check("...and they want a word", await answer(0))
	check("nothing's gone, you were only shutting it: thank you", story.risk == before and sg.reports() == 1 and not car.boot_open and car.get_meta("resolved", false), [story.risk - before, sg.reports()])
	await until(func(): return own.state == "", 90.0)

	await open_up(car, ["golf"], 1)
	own.come(car)
	await answer(0)
	check("giving it back: a little risk, and it's out of your hands", story.risk == before + 5 and story.carrying.is_empty() and sg.reports() == 1, [story.risk - before, story.carrying, sg.reports()])
	await until(func(): return own.state == "", 90.0)

	before = story.risk
	await open_up(car, ["golf", "vcr"], 2)
	story.carrying.erase("vcr")                    # (it's already in the crate)
	own.come(car)
	await answer(0)
	await until(func(): return own.state == "going", 30.0)
	check("you can't give back what you haven't got", story.risk == before + 40 and sg.reports() == 2, [story.risk - before, sg.reports()])
	await until(func(): return own.state == "", 90.0)

	sg.data.risk = 0
	story.risk = 0
	await open_up(car, ["tv"], 1)
	own.come(car)
	await answer(1)
	await until(func(): return own.state == "going", 30.0)
	check("'it was like this': they believe you, but it's gone", story.risk == 20 and sg.reports() == 2 and story.carrying == ["tv"], [story.risk, sg.reports()])
	await until(func(): return own.state == "", 90.0)
	var paper: Array = sg.story("gazette", {}).get(5, [])
	check("tomorrow's paper knows about the ones they noticed", paper.map(func(i): return i.ids).filter(func(i): return i != ["camera"]) == [[], [], ["golf", "vcr"], ["tv"]], paper)   # (the camera's down to luck)

	before = story.risk
	var reports: int = sg.reports()
	await open_up(car, ["cigs"], 1)
	own.come(car)
	await answer(2)
	await until(func(): return own.state == "going", 40.0)
	check("'a man ran off': half the risk, or worse than before", story.risk == before + 7 or (story.risk == before + 25 and sg.reports() == reports + 1), [story.risk - before, sg.reports() - reports])
	await until(func(): return own.state == "", 90.0)

	print("---- legging it")
	story.risk = 0
	reports = sg.reports()
	await open_up(car, ["beer"], 1)
	own.come(car)
	await until(func(): return own._seen != 0, 60.0)
	story._close_boot(car)
	stand(Vector3(18.0, 1.4, 4.0))
	await until(func(): return own.state == "going", 40.0)
	check("they saw you, and you ran: worst of all", story.risk == 30 and sg.reports() == reports + 1, [story.risk, sg.reports() - reports])
	await until(func(): return own.state == "", 90.0)


func own_tree(t: String) -> Dictionary:
	return load("res://scripts/story/owners.gd").caught_tree("Somebody", t)
