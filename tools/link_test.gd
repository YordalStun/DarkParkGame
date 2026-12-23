extends SceneTree
## Checks the radio link between the two huts (co-op): the masts, the set-up, the signal, sharing the
## line, files and the log.
##   godot --headless --path . -s tools/link_test.gd
var _bad := 0
var _n := 0
var main
var story
var ev
var link


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func until(f: Callable, sec := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not f.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func pause(sec: float) -> void:
	await create_timer(sec).timeout


func _initialize() -> void:
	await process_frame
	var sg = root.get_node("/root/SaveGame")
	var net = root.get_node("/root/Net")
	var weather = root.get_node("/root/Weather")
	Engine.max_fps = 120
	sg.new_game(1)
	sg.set_progress(8, 4)
	sg.skip_title = true
	net.host()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.story == null:
		await process_frame
	main.story.started = true
	while not main._loaded:
		await process_frame
	story = main.story
	ev = story.events
	link = ev.link
	check("a co-op night has the old PC and the link", ev.hut_pc != null and link != null)
	if link == null:
		quit(1)
		return
	var Mast = load("res://scripts/world/radio_mast.gd")

	print("---- the job, moment by moment")
	var m = Mast.new()
	m.reach = 0.58
	main.world.add_child(m)
	var odd := []
	for i in 131:
		m.t = i / 10.0
		m.pose(m.t)
		for v in [m.view_point(m.t), m.look_point(m.t)] + m.hands(m.t).filter(func(h): return h != null):
			if not (v as Vector3).is_finite() or (v as Vector3).length() > 60.0:
				odd.append([m.t, v])
		if m.view_point(m.t).distance_to(m.look_point(m.t)) < 0.2:
			odd.append([m.t, "eyes on top of it"])
	check("every moment of the job has a sensible pose", odd.is_empty(), odd)
	m.queue_free()

	print("---- putting them up")
	var cam = main.world.camera
	story.roam._set_outside(true)
	cam.state = cam.State.WALK
	cam.global_position = Vector3(-1.2, 1.35, 4.2)
	ev._on_mast("booth")
	check("no radio set, no mast", not ev.radio.booth)
	story.carrying.append("radio_kit")
	check("one more needed with one in your hands", ev.kits_needed() == 1, ev.kits_needed())
	ev._on_mast("booth")
	await process_frame
	check("it's out of your hands and going up", not story.carrying.has("radio_kit") and ev._masts.has("booth") and not ev._masts.booth.on)
	check("your hands are busy (you can't walk off)", cam.state == cam.State.MOVING)
	check("the old PC doesn't find the radio yet", not ev.masts_ready())
	ev.put_up_mast("booth", 1)
	check("a second set for the same wall is handed back", story.carrying == ["radio_kit"], story.carrying)
	await until(func(): return ev._masts.booth.on, 40.0)
	await pause(0.1)
	check("it's up, and you're back on your feet", ev._masts.booth.on and cam.state == cam.State.WALK, cam.state)
	check("...standing somewhere you can walk from", story.roam._lot_free(Vector2(cam.global_position.x, cam.global_position.z)), cam.global_position)
	ev.debug_unlock_hut()
	cam.global_position = Vector3(12.0, 1.35, -38.9)
	ev._on_mast("hut")
	await until(func(): return ev.masts_ready(), 40.0)
	await pause(0.1)
	check("the hut's is up too", ev.masts_ready())
	check("...and you can walk away from it", story.roam._lot_free(Vector2(cam.global_position.x, cam.global_position.z)), cam.global_position)

	print("---- the set-up")
	var old = ev.hut_pc.desktop
	var booth = main.world.props.desktop
	check("the old PC's on no network yet", old.offline and old.open_app("hutnet") == null)
	old.power_on(true)
	booth.power_on(true)
	await until(func(): return old.is_running() and booth.is_running())
	await pause(0.2)
	check("it finds the new hardware by itself", is_instance_valid(ev._link_win))
	weather.force(0.0, 0.0, 0.0, 0.01)
	await until(func(): return link.rate() > 0.9, 10.0)
	ev.start_link()
	for p in [0.05, 0.12, 0.3, 0.6, 0.84, 0.92, 0.99]:
		ev.radio.progress = p
		await pause(0.12)
	check("the set-up's still open near the end", is_instance_valid(ev._link_win) or ev.radio.linked)
	ev.radio.progress = 0.9999
	await until(func(): return ev.radio.linked, 5.0)
	await pause(0.3)
	check("linked: both PCs have HutNet", booth._icons.any(func(i): return i.caption == "HutNet") and old._icons.any(func(i): return i.caption == "HutNet"))
	check("...it opens on the old PC", old.windows.any(func(w): return w.app and w.app.name == "hutnet"), old.windows.size())
	check("...and the old PC can get online", not old.offline and old.over_radio)
	check("the log says so", str(link.state.log).contains("LINK UP"), link.state.log)
	booth.open_app("hutnet")

	print("---- signal")
	check("clear night: full signal", link.signal_for(0.0, 0.0) == 1.0)
	check("rain weakens it", link.signal_for(0.6, 0.4) < 0.85, link.signal_for(0.6, 0.4))
	check("a storm leaves about a third", link.signal_for(1.0, 1.0) < 0.42 and link.signal_for(1.0, 1.0) >= 0.2, link.signal_for(1.0, 1.0))
	var clear_slow: float = old.link_slow
	link._on_lightning(1.0, 0.1)
	await pause(0.1)
	check("close lightning knocks it out", link.lost() and link.rate() == 0.0 and str(link.state.log).contains("LIGHTNING"))
	link.state.drop = 0.05
	await pause(0.3)
	check("...for a few seconds", not link.lost() and str(link.state.log).contains("CARRIER BACK"))
	link._on_lightning(1.0, 0.95)
	check("a strike miles off does nothing", not link.lost())

	print("---- sending a file")
	booth.vfs.make_dir("C:\\DOWNLOADS")
	booth.vfs.write("C:\\DOWNLOADS\\ROTA.TXT", "PIKE, S  Ward 7")
	var f: Array = link.files_on(booth).filter(func(x): return x.name == "ROTA.TXT")
	check("HutNet sees what's in DOWNLOADS", f.size() == 1, link.files_on(booth))
	check("it starts", link.send_file("booth", f[0], 1) == "")
	check("one at a time", link.send_file("booth", f[0], 1) != "")
	link.cancel_send("booth", 1)
	check("it can be called off", link.state.send.is_empty())
	link.send_file("booth", f[0], 1)
	await pause(0.5)
	check("it isn't instant", not link.state.send.is_empty() and link.state.send.progress < 0.5, link.state.send)
	await until(func(): return link.state.send.is_empty(), 15.0)
	check("it arrives on the old PC, word for word", old.vfs.get_node("C:\\RECEIVED\\ROTA.TXT") != null and old.vfs.get_node("C:\\RECEIVED\\ROTA.TXT").text == "PIKE, S  Ward 7")
	check("a big file takes longer", link.seconds_for({"text": "", "bytes": 900 * 1024}) > link.seconds_for({"text": "abc"}) * 3.0)
	check("a guard who isn't at that PC can't send from it", not (func():
		ev.hut_pc_owner = 2
		var why: String = link.send_file("hut", f[0], 1)
		ev.hut_pc_owner = 0
		return why == "").call())

	print("---- the phone line")
	check("only the booth's PC can cut it", link.set_share(false, 1, "hut") != "" and link.state.share)
	story.hack.connect_to(story.hack.GATEWAY_IP, 1, true)
	check("the old PC can call the hospital", story.hack.state.connected and story.hack.state.via_hut)
	link.set_share(false, 1, "booth")
	await pause(0.1)
	check("cut: the old PC's offline and the call drops", old.offline and not story.hack.state.connected)
	check("...and it can't ring back", not story.hack.connect_to(story.hack.GATEWAY_IP, 1, true).ok)
	check("...and it's in the log", str(link.state.log).contains("LINE CUT OFF"))
	link.set_share(true, 1, "booth")
	await pause(0.1)
	check("back on", not old.offline)
	ev.hut_pc_owner = 2
	story.hack.pc_owner = 1
	await pause(0.1)
	check("somebody at each PC: both are slower", booth.link_slow > 1.0 and old.link_slow > clear_slow, [booth.link_slow, old.link_slow, clear_slow])
	ev.hut_pc_owner = 0
	story.hack.pc_owner = 0
	old.visited.emit("www.nightnet.com")
	check("where the old PC goes is in the log", str(link.state.log).contains("WEB WWW.NIGHTNET.COM"), link.state.log)
	old.shut_down("shutdown")
	check("...and when it's switched off", str(link.state.log).contains("SWITCHED OFF") or await until(func(): return str(link.state.log).contains("SWITCHED OFF"), 8.0))
	print("%d checks, %d failed" % [_n, _bad])
	print("RESULT ", "PASS" if _bad == 0 else "FAIL")
	quit(1 if _bad else 0)
