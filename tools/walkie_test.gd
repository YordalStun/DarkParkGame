extends SceneTree
## Checks the walkie-talkies on one machine (the co-op bots check them between two).
##   HOME=$(mktemp -d) godot --headless --path . -s tools/walkie_test.gd
var _bad := 0
var _n := 0
var main
var story
var world
var cam
var ev
var wk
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
	wk = story.walkie
	story._to_end = "test"     # (nobody else turns up)
	await story.roam.get_up()


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e)
	await pause(0.3)


func shown() -> Array:
	return wk._rows.filter(func(r): return r.visible).map(func(r): return r.text)


func _initialize() -> void:
	await process_frame
	sg = root.get_node("/root/SaveGame")
	var st = root.get_node("/root/Settings")
	var weather = root.get_node("/root/Weather")
	Engine.max_fps = 200
	Engine.time_scale = 6.0

	print("---- the key")
	check("it has a key of its own", st.keys.radio == KEY_R, st.keys)
	var cfg := ConfigFile.new()      # somebody who gave R to the journal before there were radios
	for k in st.keys:
		if k != "radio":
			cfg.set_value("keys", k, st.keys[k])
	cfg.set_value("keys", "journal", KEY_R)
	cfg.save(st.PATH)
	var other = load("res://scripts/autoload/settings.gd").new()
	root.add_child(other)
	check("R's already the journal's: that's kept, and the radio gets the next one", other.keys.journal == KEY_R and other.keys.radio == KEY_T, other.keys)
	other.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(st.PATH))

	sg.new_game(1)
	await load_night(3)
	check("on the Controls page with the rest", story.hud._key_btns.has("radio"))
	weather.rain = 0.0

	print("---- on your own")
	await key(KEY_R)
	check("nobody on the other end", not wk.is_open and not wk._box.visible)

	print("---- somebody there")
	wk.test_on = true
	await key(KEY_R)
	check("in the hut: four things to say", wk.is_open and shown().size() == 4 and "Car coming in" in shown()[1], shown())
	check("the others see the handset up", wk.talking())
	await key(KEY_R)
	check("the key again puts it away", not wk.is_open and not wk._box.visible)
	story.roam._set_outside(true)
	cam.position = Vector3(6.0, 1.35, 4.0)
	await key(KEY_R)
	check("out on the lot: different ones", "Owner coming back" in shown()[1], shown())
	await key(KEY_3)
	check("3 says it", wk.heard == [[1, "All clear out here."]] and wk._msg.text == "All clear out here.", wk.heard)
	wk.call_in(1, "lot", 0)
	check("one at a time: not straight away again", wk.heard.size() == 1, wk.heard)
	await pause(20.0)
	check("it goes from the screen after a bit", not wk._box.visible)
	wk.call_in(1, "lot", 9)
	wk.call_in(1, "roof", 0)
	check("nonsense is ignored", wk.heard.size() == 1, wk.heard)

	print("---- the lookout")
	story.hud.add_objective("t_lookout", "Keep a lookout")
	await pause(3.0)
	wk.call_in(1, "lot", 0)
	check("police, when there aren't any: doesn't count", ev.task_open("t_lookout"))
	await pause(3.0)
	ev.police_walk(true)
	ev.police.global_position = Vector3(-4.4, -0.15, 5.0)
	wk.call_in(1, "hut", 0)
	check("from the hut: that's not keeping a lookout", ev.task_open("t_lookout"))
	await pause(3.0)
	wk.call_in(1, "lot", 0)
	check("out there, and there they are: it does", not ev.task_open("t_lookout"))

	print("---- somebody else's")
	wk.hear(2, "Owner coming back. Shut it.", 0.3)
	check("you can read it", wk._box.visible and wk._msg.text.begins_with("Owner") and "P" in wk._head.text, wk._head.text)
	check("...and hear it", await until(func(): return wk._voice.playing and wk._voice.bus == "Phone", 20.0))

	print("---- the weather")
	var all := "Police. Keep your head down."
	check("dry: every word", wk.garble(all, 0.0) == all)
	var gone := 0
	var worst := 99
	for i in 300:
		var n: int = Array(wk.garble(all, 1.0).split(" ")).filter(func(w): return w != "...").size()
		worst = mini(worst, n)
		gone += 5 - n
	check("pouring: words go missing, never all of them", gone > 200 and worst >= 3, [gone, worst])
	story.ending = true
	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
