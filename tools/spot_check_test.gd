extends SceneTree
## Checks the area supervisor's spot check: the knock, what you can say, and what he finds.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/spot_check_test.gd [-- --part=door|lot]
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var sup          ## spot_check.gd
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
	story._to_end = "test"     # (nobody else turns up)
	await story.roam.get_up()


## Waits for the question and gives answer `i`.
func answer(i: int) -> bool:
	var asked: bool = await until(func(): return story.dialog._awaiting)
	if asked:
		story.dialog.submit_choice(i, story.local_player_id)
		await until(func(): return not story.dialog.active)
		await pause(0.5)
	return asked


## Somebody at the barrier, as far as he can see.
class Car extends Node3D:
	var state := "waiting"


const LOT := Vector3(8.0, 1.4, 4.0)


## A fresh visit: what's in the crate, whether it's under the desk, whether you're in.
func call_round(stash: Array, hidden: bool, inside := true) -> void:
	await until(func(): return sup == null or not sup.busy(), 120.0)
	sg.set_stash(stash)
	world.booth.show_crate(stash)
	world.booth.set_crate_hidden(hidden, false)
	story.carrying.clear()
	story.roam._set_outside(not inside)
	if inside:
		cam.position = world.booth.to_global(Vector3(0.4, 1.5, 0.4))
	else:
		stand(LOT)
	story.risk = 0
	sg.data.reports = 0
	story._run_inspection(true)
	sup = story.spot_check


func gone() -> bool:
	return await until(func(): return not sup.busy(), 120.0)


## "risk reports things left in the crate"
func cost() -> String:
	return "%d %d %s" % [story.risk, sg.reports(), ",".join(sg.stash())]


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
	var S = load("res://scripts/story/spot_check.gd")
	var D = load("res://scripts/story/dialog.gd")
	for t in [S.door_tree(false, false), S.door_tree(true, false), S.door_tree(false, true), S.outside_tree()]:
		check("the conversation's sound (%s)" % t.id, D.validate(t).is_empty(), D.validate(t))
	await load_night(5)
	if part != "lot":
		await _door()
	if part != "door":
		await _lot()
	story.ending = true
	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)


func _door() -> void:
	print("---- he knocks")
	await call_round([], false)
	check("nobody just appears: he walks round and knocks", await until(func(): return sup.state == "door", 60.0) and sup.man.global_position.distance_to(sup.DOOR) < 0.4)
	check("...and asks", await answer(0))
	check("he goes away again", await gone() and sup.man == null)
	check("nothing to find: it costs nothing", cost() == "0 0 ", cost())

	await call_round(["radio", "guitar"], false)
	await answer(0)
	await gone()
	check("the crate's out: he takes the lot, and Dale hears", cost() == "60 2 ", cost())

	await call_round(["radio"], true)
	await answer(0)
	await gone()
	check("a small thing under the desk: he doesn't see it", cost() == "0 0 radio", cost())

	await call_round(["radio", "guitar"], true)
	await answer(0)
	await gone()
	check("a big thing sticks out: that's gone, the small one isn't", cost() == "60 2 radio", cost())

	print("---- keep him waiting")
	await call_round(["radio"], false)
	await answer(1)
	check("he waits outside", sup.state == "waiting" and sup.stalled, sup.state)
	await pause(6.0)
	check("...long enough to do something about it", sup.state == "waiting", sup.state)
	world.booth.set_crate_hidden(true, false)
	await gone()
	check("so you hide it, and he finds nothing", cost() == "0 0 radio", cost())
	check("he'll only do that once", S_door(true).nodes.a.options.size() == 2)

	print("---- 'there's a car waiting'")
	await call_round(["radio"], true)
	await answer(2)
	await gone()
	check("there isn't: he looks under the desk as well", cost() == "60 2 ", cost())

	var car := Car.new()
	root.add_child(car)
	await call_round(["radio"], false)
	await until(func(): return sup.state == "door", 60.0)
	story.current = car
	await answer(2)
	await pause(25.0)
	check("there is: he waits while you see to them", sup.state == "waiting", sup.state)
	world.booth.set_crate_hidden(true, false)
	story.current = null
	car.queue_free()
	await until(func(): return sup.state != "waiting", 5.0)
	await gone()
	check("...and then he comes in", cost() == "0 0 radio", cost())


func S_door(stalled: bool) -> Dictionary:
	return load("res://scripts/story/spot_check.gd").door_tree(stalled, false)


func _lot() -> void:
	print("---- you're out in the car park")
	await call_round(["radio"], true, false)
	await gone()
	check("nobody in: he has his look all the same, and it's hidden", cost() == "0 0 radio", cost())
	await call_round(["radio"], false, false)
	await gone()
	check("...or it isn't", cost() == "60 2 ", cost())

	print("---- have a word with him")
	await call_round(["radio"], false, false)
	await until(func(): return sup.state == "walking", 60.0)
	sup._on_man()
	await answer(1)
	check("send him to look at Row C", sup.state == "away", sup.state)
	await until(func(): return sup.man.global_position.z < -13.0, 90.0)
	check("he walks all the way over there", sup.man.global_position.z < -13.0, sup.man.global_position)
	sup._on_man()
	await until(func(): return not sup._talking)
	check("he'll not fall for it twice", sup.state == "away" and not story.dialog.active, sup.state)
	story.roam._set_outside(false)
	cam.position = world.booth.to_global(Vector3(0.4, 1.5, 0.4))
	world.booth.set_crate_hidden(true, false)
	check("...he comes back and knocks", await until(func(): return sup.state == "door", 120.0), [sup.state, sup.man.global_position if sup.man else null])
	await answer(0)
	await gone()
	check("and by then it's hidden", cost() == "0 0 radio", cost())

	await call_round([], true, false)
	story.carrying = ["vcr"]
	await until(func(): return sup.state == "walking", 60.0)
	sup._on_man()
	await until(func(): return not sup._talking)
	check("don't go up to him with one in your hands", story.risk == 60 and sg.reports() == 2 and story.carrying.is_empty(), [cost(), story.carrying])
	story.roam._set_outside(false)
	await answer(0)
	await gone()
	check("...it's only the once", cost() == "60 2 ", cost())
