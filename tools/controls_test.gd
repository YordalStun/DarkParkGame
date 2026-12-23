extends SceneTree
## Checks the CONTROLS page: changing keys, swapping, the mouse, and that every hint names the player's own keys.
##   HOME=$(mktemp -d) godot --headless --path . -s tools/controls_test.gd
var _bad := 0
var _n := 0
var main
var hud
var cam


func check(label: String, cond: bool, info = "") -> void:
	_n += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if cond else "  " + str(info)))
	if not cond:
		_bad += 1


func key(code: int, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame


func tap(code: int) -> void:
	await key(code)
	await key(code, false)


func bind(id: String, code: int) -> void:
	hud._key_btns[id].pressed.emit()
	await tap(code)


func until(f: Callable, sec := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not f.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _initialize() -> void:
	await process_frame
	var st = root.get_node("/root/Settings")
	var sg = root.get_node("/root/SaveGame")
	Engine.max_fps = 120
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
	hud = main.hud
	cam = main.world.camera
	var story = main.story
	var walk: int = cam.State.WALK

	print("---- how it comes")
	check("the usual keys", st.keyed("{move} {use} {chair} {journal} {notes}") == "WASD E G J N", st.keyed("{move} {use} {chair} {journal} {notes}"))
	hud.set_paused(true)
	hud.show_tab("CONTROLS")
	check("the page is there, with a button for each", hud._pages["CONTROLS"].visible and hud._key_btns.size() == st.KEY_ROWS.size() and hud._key_btns.use.text == "E")

	print("---- changing one")
	hud._key_btns.use.pressed.emit()
	check("it waits for a key", hud._key_btns.use.text == "PRESS A KEY")
	await tap(KEY_ESCAPE)
	check("Esc leaves it alone, and the page stays up", hud._key_btns.use.text == "E" and hud.paused)
	await bind("use", KEY_F)
	check("E becomes F", st.keys.use == KEY_F and hud._key_btns.use.text == "F")
	await bind("use", KEY_F5)
	check("F5 is refused, and it still waits", st.keys.use == KEY_F and hud._key_btns.use.text == "PRESS A KEY" and "same job" in hud._key_note.text, hud._key_note.text)
	await tap(KEY_1)
	check("so is 1", st.keys.use == KEY_F)
	await tap(KEY_F)
	check("its own key: nothing changes", st.keys.use == KEY_F and hud._key_btns.use.text == "F")
	await bind("journal", KEY_N)
	check("a key that's in use: they swap", st.keys.journal == KEY_N and st.keys.notes == KEY_J and "Swapped" in hud._key_note.text, hud._key_note.text)
	hud._key_btns.chair.pressed.emit()
	hud.show_tab("SOUND")
	await tap(KEY_K)
	check("turning the page forgets about it", st.keys.chair == KEY_G and hud._key_btns.chair.text == "G")
	await bind("forward", KEY_I)
	await bind("back", KEY_K)
	await bind("left", KEY_Q)
	hud.set_paused(false)
	check("Q can be used (it only quits while paused)", st.keys.left == KEY_Q)

	print("---- using them")
	await tap(KEY_J)
	check("J opens the notepad now", main.inspect.is_open)
	main.inspect.close("done")
	await process_frame
	await tap(KEY_N)
	check("N opens the journal", story.journal_ui.is_open)
	await create_timer(0.8).timeout   # (it has to finish opening)
	await tap(KEY_N)
	check("...and shuts it", await until(func(): return not story.journal_ui.is_open and not cam.blocked))
	await create_timer(0.6).timeout
	hud.set_look_left(true)
	await tap(KEY_G)
	for i in 600:
		if cam.state == walk:
			break
		await process_frame
	check("G still gets you up", cam.state == walk)
	check("the button names the key", hud._roam_btn.text == "SIT DOWN  [G]", hud._roam_btn.text)
	st.set_key("chair", KEY_T)
	check("...and keeps up when it's changed", hud._roam_btn.text == "SIT DOWN  [T]", hud._roam_btn.text)
	var at: Vector3 = cam.position
	await key(KEY_W)
	for i in 20:
		await process_frame
	await key(KEY_W, false)
	var still: float = Vector2(cam.position.x - at.x, cam.position.z - at.z).length()
	at = cam.position
	var yaw: float = cam._wyaw
	await key(KEY_K)
	for i in 40:
		await process_frame
	await key(KEY_K, false)
	check("W does nothing, K walks back", still < 0.02 and Vector2(cam.position.x - at.x, cam.position.z - at.z).length() > 0.05, [still, cam.position - at])
	var used := [0]
	main.world.booth.door_interact.key_used.connect(func(): used[0] += 1)
	cam.hovered = main.world.booth.light_switch
	var on: bool = main.world.booth.light_on
	await tap(KEY_E)
	cam.hovered = main.world.booth.light_switch
	check("E does nothing", main.world.booth.light_on == on)
	await tap(KEY_F)
	check("F uses what you're looking at", main.world.booth.light_on != on)

	print("---- the words")
	hud.set_prompt("Light switch  [E]")
	check("what's under the crosshair", hud._prompt.text == "LIGHT SWITCH  [F]", hud._prompt.text)
	hud.notify("{move} to walk. {use} to leave.", 2.0)
	check("messages", hud._note.text == "I, Q, K, D to walk. F to leave." or hud._note.text == "IQKD to walk. F to leave.", hud._note.text)
	var pages: Array = story.journal.mechanics()
	var texts := " ".join(pages.map(func(p): return p.text))
	check("the journal", "N opens it, any time" in texts and "J opens the notepad" in texts and not "{" in texts, texts.left(200))
	st.set_key("forward", KEY_PAGEUP)
	check("a key with a long name", st.keyed("{move}") == "PAGEUP, Q, K, D", st.keyed("{move}"))

	print("---- the mouse")
	cam._wyaw = 0.0
	cam._wpitch = 0.0
	cam.look(Vector2(100, 100))
	var one := Vector2(cam._wyaw, cam._wpitch)
	hud._look_row.slider.value = 2.0
	hud._look_tick.button_pressed = true
	cam._wyaw = 0.0
	cam._wpitch = 0.0
	cam.look(Vector2(100, 100))
	check("twice the speed, and upside down", is_equal_approx(cam._wyaw, one.x * 2.0) and is_equal_approx(cam._wpitch, -one.y * 2.0) and hud._look_row.pct.text == "200%", [one, cam._wyaw, cam._wpitch, hud._look_row.pct.text])

	print("---- next time you play")
	var fresh = load("res://scripts/autoload/settings.gd").new()
	fresh._ready()
	check("it's all remembered", fresh.keys == st.keys and fresh.look_speed == 2.0 and fresh.look_invert, fresh.keys)
	fresh.free()
	var cfg := ConfigFile.new()
	cfg.load(st.PATH)
	cfg.set_value("keys", "use", KEY_ESCAPE)
	cfg.set_value("keys", "chair", KEY_D)
	cfg.save(st.PATH)
	fresh = load("res://scripts/autoload/settings.gd").new()
	fresh._ready()
	var vals: Array = fresh.keys.values()
	check("a settings file somebody's messed up: still a different key for everything", fresh.keys.use != KEY_ESCAPE and vals.all(func(v): return vals.count(v) == 1), fresh.keys)
	fresh.free()
	st.reset_controls()
	check("put them all back", st.keys == st.KEY_DEFAULTS and st.look_speed == 1.0 and not st.look_invert and hud._key_btns.use.text == "E" and hud._look_row.pct.text == "100%")

	print("RESULT ", "PASS" if _bad == 0 else "FAIL", "  (%d checks, %d failed)" % [_n, _bad])
	quit(0 if _bad == 0 else 1)
