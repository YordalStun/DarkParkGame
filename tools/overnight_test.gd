extends SceneTree
## Plays the end of a shift with a file still being sent: the PC can be left on (a second click on the logbook),
## and the next night it's gone and you've been paid. Or it's shut down, and carries on when it's next on.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/overnight_test.gd [-- --part=on|off|get]
var _bad := 0
var main: Node
var story
var world
var hud
var sg: Node
var clock: Node
var bot


func check(what: String, cond: bool, info = "") -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  -> " + str(info.call() if info is Callable else info)))
	if not cond:
		_bad += 1


func until(cond: Callable, seconds := 60.0) -> bool:
	var left := seconds
	while left > 0.0:
		if cond.call():
			return true
		await process_frame
		left -= root.get_process_delta_time()
	return bool(cond.call())


func pause(seconds: float) -> void:
	await until(func(): return false, seconds)


## The game on night `n`, started the way a player starts it. `with`: things already in the save.
func load_night(n: int, with := {}, keep_save := false) -> void:
	if main:
		main.queue_free()
		await process_frame
		await process_frame
	if not keep_save:
		sg.new_game(1)
		for k in with:
			sg.data[k] = with[k]
		sg.set_progress(8, n)
	sg.skip_title = true
	clock.reset()
	paused = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _ready_to_go()


## Waits for the scene (loaded by us, or by the game restarting the night).
func _ready_to_go() -> void:
	bot = null
	while true:
		main = current_scene
		if is_instance_valid(main) and not main.is_queued_for_deletion() and main.get("story") != null and main._loaded and main.story.started:
			break
		await process_frame
	story = main.story
	world = main.world
	hud = main.hud


## The game's restarting the night: waits for the new scene.
func _new_scene() -> void:
	var old: int = main.get_instance_id()
	await until(func(): return current_scene != null and current_scene.get_instance_id() != old, 5.0)
	await _ready_to_go()


func _arg(k: String, or_else := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=", true, 1)[1]
	return or_else


## The booth's PC on, with somebody's file on its way to whoever asked. Returns that job's id.
func start_sending() -> String:
	var os = world.props.desktop
	os.power_on(true)
	await until(func(): return os.state == "running", 40.0)
	var br = story.back_room
	await until(func(): return bool(br.state.power.booth) and br.state.jobs.any(func(j): return j.id != "plant"), 40.0)
	var j: Dictionary = br.state.jobs.filter(func(x): return x.id != "plant")[0]
	os.vfs.make_dir("C:\\DOWNLOADS")
	os.vfs.write("C:\\DOWNLOADS\\" + story.Records.file_name(j.who), story.Records.text(j.who))
	br._scan()
	check("it's on its way", br.act("send", [j.id, j.who], story.local_player_id, "booth").ok and j.sending == "booth", j)
	return j.id


func to_seven() -> void:
	story.hurry_to_end("clockout")
	check("07:00", await until(func(): return story._shift_done, 120.0))
	await pause(1.0)


## Up, light off, out, and on to the next night.
func go_home() -> bool:
	story._auto_leave()
	var es := [null]
	if not await until(func():
			for c in story.get_children():
				if c.has_method("_on_next"):
					es[0] = c
			return es[0] != null, 120.0):
		return false
	await pause(25.0)
	var old: int = main.get_instance_id()
	es[0]._on_next()
	await until(func(): return current_scene != null and current_scene.get_instance_id() != old, 5.0)
	await _ready_to_go()
	return true


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	clock = root.get_node("/root/NightClock")
	Engine.time_scale = 12.0
	Engine.max_fps = 120
	var part := _arg("part")
	var os
	var br
	if part in ["", "on"]:
		print("---- left on")
		await load_night(4)
		var id := await start_sending()
		br = story.back_room
		br.state.uploads.booth.p = 0.0
		await to_seven()
		check("the objective says it can be left on", hud._objectives.any(func(o): return o.id == "pc" and "leave it on" in o.text), hud._objectives)
		br.state.uploads.booth.p = 0.3
		story._on_logbook()
		await pause(1.0)
		check("one click on the logbook only asks", not story._left_on and not story._pc_off)
		story._on_logbook()
		await pause(1.0)
		check("two: you're going home with it on", story._left_on and world.props.desktop.is_on())
		var price: int = br.job(id).offer
		check("home, and back the next night", await go_home() and story.night == 5, story.night)
		br = story.back_room
		os = world.props.desktop
		check("the PC's still on", os.is_on())
		check("it finished while you were off, and you've been paid", await until(func(): return br.job(id).get("status", "") == "sold", 40.0) and story.files_tonight == price, [br.job(id), story.files_tonight, price])
		check("the file's still on there, for anybody to find", br.state.files.booth.size() == 1, br.state.files)
	if part in ["", "off"]:
		print("---- switched off")
		await load_night(4)
		var id2 := await start_sending()
		await to_seven()
		story.back_room.state.uploads.booth.p = 0.3
		check("home the usual way", await go_home() and story.night == 5, story.night)
		br = story.back_room
		os = world.props.desktop
		check("the PC's off", not os.is_on())
		await pause(12.0)
		var at: float = br.state.uploads.booth.get("p", 0.0)
		check("it's as far as it was", at >= 0.3 and at < 0.5 and br.job(id2).get("sending", "") == "booth" and story.files_tonight == 0, [at, br.job(id2)])
		os.power_on(true)
		check("switch it on: it carries on, in its window", await until(func(): return float(br.state.uploads.booth.get("p", 0.0)) > at + 0.02, 60.0) and os.windows.any(func(w): return w.app.name == "upload"), br.state.uploads)
	if part in ["", "get"]:
		print("---- a download left on")
		await load_night(4)
		os = world.props.desktop
		os.power_on(true)
		await until(func(): return os.state == "running" and bool(story.back_room.state.power.booth), 40.0)
		var h = story.hack
		h.install(1)
		h.connect_to(h.GATEWAY_IP, 1)
		h.login(h.USER_ID, h.PASSWORD, 1)
		h.search("lowe", 1)
		h.open_record("lowe", 1)
		check("it's coming down", h.start_download("lowe", 1).ok)
		story.hurry_to_end("clockout")
		await until(func():
			h.state.progress = minf(h.state.progress, 0.4)
			return story._shift_done, 120.0)
		story._on_logbook()
		await pause(0.5)
		story._on_logbook()
		await pause(0.5)
		h.state.progress = 0.4
		check("left on", story._left_on)
		h.set_process(false)
		check("home, and back the next night", await go_home() and story.night == 5, story.night)
		await pause(3.0)
		check("the file's on the PC", world.props.desktop.vfs.read("C:\\DOWNLOADS\\LOWE_J.TXT") != "" and story.back_room.state.files.booth.get("lowe", "") == "disk", story.back_room.state.files)
	print("RESULT ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(1 if _bad else 0)
