extends Node
## Entry point. Renders the 3D world at a low internal resolution (PS1 style)
## and scales it up with nearest filtering through a dither/grain post shader.
## Routes mouse input to the desk camera.
##
## Dev keys: F1 clear, F2 rain + mist, F3 storm, F4 fog, F5 lightning,
##           F6 toggle heavy rain, F7 booth light flicker, F8 barrier gate,
##           F9 weather readout, F11 fullscreen.
##
## Screenshot mode (for automated checks), after `--` on the command line:
##   --screenshot=out.png --frames=120 --pointer=0.0,0.0 --weather=storm --rain=0.9
##   --lightning   --zoom
##   --desktop[=browser,paint]   lean in, boot the desktop and open those programs
##   --url=http://...            address for the browser (with --desktop=browser)
##
## Co-op testing (two copies on one machine): --host[=2] waits for that many guards, then starts
## night three; --join=127.0.0.1 joins it. Add --port=N to both to use another port.

const World := preload("res://scripts/world/world.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const LoadingScreen := preload("res://scripts/ui/loading_screen.gd")
const Inspect := preload("res://scripts/ui/inspect.gd")
const Shift := preload("res://scripts/story/shift.gd")
const Coop := preload("res://scripts/net/coop.gd")
const TARGET_HEIGHT := 360.0   ## internal render height in pixels

var container: SubViewportContainer
var viewport: SubViewport
var world: Node3D
var hud: CanvasLayer
var inspect: CanvasLayer
var story: Node
var coop: Node              ## co-op sync (scripts/net/coop.gd), only in a co-op game
var post: ShaderMaterial

var _shot_path := ""
var _shot_frames := 0
var _frame := 0
var _args := {}
var _loaded := false
var _loading: CanvasLayer
var _hires := false          ## render at higher resolution while using the desktop so its text is legible
var _desk_drag := false
var _desk_last := Vector2.ZERO
var bot_pointer = null       ## the test agent's pointer (-1..1), used instead of the real mouse (scripts/bot/bot_link.gd)


func _ready() -> void:
	_parse_args()
	if _args.has("botlink"):   # the test agent (darkpark-testbot) watches and drives this copy
		var link = load("res://scripts/bot/bot_link.gd").new()
		add_child(link)
		link.setup(self, _args)
	if _args.has("hackstep") or _args.has("medicare"):   # testing: pretend MediCare Remote is installed
		SaveGame.ensure_slot()
		SaveGame.add_upgrade("medicare")
	if _args.has("speed"):   # testing: --speed=20 runs the whole game 20x faster
		Engine.time_scale = float(_args.speed)
	if _args.has("night") or _args.has("autoplay"):   # testing: --night=2 starts on that night (no title screen)
		_args["notitle"] = true
		SaveGame.ensure_slot()
		if _args.has("night") and not SaveGame.skip_title:   # (not again when the next night loads)
			SaveGame.set_progress(SaveGame.coins(), int(_args.night))

	if (_args.has("host") or _args.has("join")) and not Net.in_game:
		await _test_coop()
	# Title screen (save slots) first, unless going straight on to the next night or testing.
	elif not SaveGame.skip_title and _shot_path == "" and not _args.has("notitle") and not Net.in_game:
		var title = load("res://scripts/ui/title_screen.gd").new()
		add_child(title)
		await title.chosen
	SaveGame.skip_title = false

	# Show the loading screen before anything heavy happens.
	_loading = LoadingScreen.new()
	add_child(_loading)
	await get_tree().process_frame
	await get_tree().process_frame

	post = ShaderMaterial.new()
	post.shader = load("res://shaders/post_ps1.gdshader")
	post.set_shader_parameter("fade", 0.0)

	container = SubViewportContainer.new()
	container.name = "View"
	container.stretch = true
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.material = post
	container.process_mode = Node.PROCESS_MODE_PAUSABLE  # Main runs always (for input); the world pauses
	add_child(container)

	viewport = SubViewport.new()
	viewport.name = "World3D"
	viewport.audio_listener_enable_3d = true
	viewport.positional_shadow_atlas_size = 4096
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_debanding = false
	container.add_child(viewport)

	get_tree().root.size_changed.connect(_update_scale)
	_update_scale()

	# Back-of-booth dressing: lived-in on night one, emptier and stranger from night two.
	SaveGame.ensure_slot()
	load("res://scripts/world/booth.gd").decor = "a" if SaveGame.night() <= 1 else "b"
	if _args.has("booth"):   # testing: --booth=a | b
		load("res://scripts/world/booth.gd").decor = str(_args.booth)
	world = World.new()
	world.name = "World"
	world.progress.connect(_loading.set_progress)
	viewport.add_child(world)
	await world.build()

	hud = Hud.new()
	hud.name = "HUD"
	add_child(hud)
	inspect = Inspect.new()
	inspect.name = "Inspect"
	add_child(inspect)
	inspect.opened.connect(func():
		world.camera.blocked = true
		hud._hint.visible = false
		hud.set_look_back(false))
	inspect.closed.connect(func(_c):
		world.camera.blocked = false
		hud._hint.visible = true
		hud.set_look_back(world.camera.focus == world.booth.side_view))
	hud.overlay_changed.connect(func(o): world.camera.blocked = o)
	story = Shift.new()
	story.name = "Story"
	add_child(story)
	world.story = story
	story.setup(world, hud, inspect)
	if Net.in_game and Net.active():
		coop = Coop.new()
		coop.name = "Coop"
		add_child(coop)
		coop.setup(world, hud, story, inspect)
		if _args.has("look"):   # testing: turn a standing guest's head (degrees, + = left)
			world.camera._wyaw = deg_to_rad(float(_args.look))
	world.camera.hover_changed.connect(hud.set_prompt)
	world.camera.focus_changed.connect(func(f): hud.set_zoomed(f != null))
	world.camera.walk_blockers = world.booth.walk_blockers
	world.camera.chair_owner_booth = world.booth
	world.camera.zoom_changed.connect(func(_z):
		var f = world.camera.focus
		world.booth.chair_swivel = 0.0
		world.booth.chair_follow("window" if f == world.booth.side_view else ("screen" if f == world.props.crt_interact else "desk")))
	world.camera.footstep.connect(func():
		var wet: bool = world.camera.outside
		world.ambience.play_at("step_wet" if wet else "step_floor", world.camera.global_position - Vector3(0, 1.5, 0),
			-10.0 + randf_range(-2, 1), "Outside" if wet else "Interior", 1.5 if wet else 1.0))
	_register_pc(world.props)
	story.pc_added.connect(_register_pc)
	if story.events and story.events.hut_pc:   # built before we were listening (co-op: the hut is there from the start)
		_register_pc(story.events.hut_pc)
	world.camera.focus_changed.connect(func(f):
		hud.set_look_left(f == null and world.camera.state == world.camera.State.SEATED)
		hud.set_look_back(f == world.booth.side_view))
	world.camera.zoom_changed.connect(func(z): if z: hud.set_look_left(false))
	hud.look_back_btn.pressed.connect(func():
		if world.camera.state == world.camera.State.ZOOMED:
			hud.set_look_back(false)
			world.camera.unzoom())
	hud.look_left_btn.pressed.connect(func():
		if world.camera.state == world.camera.State.SEATED:
			world.camera.zoom_to(world.booth.side_view))
	hud.set_look_left(world.camera.state == world.camera.State.SEATED)   # a co-op guest starts on their feet

	_apply_args()
	_apply_graphics()
	Settings.graphics_changed.connect(_apply_graphics)
	hud.test_action.connect(_on_test)
	hud.title_pressed.connect(story.quit_to_title)
	story.test_requested.connect(_on_test)   # co-op: a guest pressed a testing-menu button
	await _warm_up()

	# Loading screen away, then the scene and its sound fade in from black.
	var quick := _shot_path != ""
	await _loading.finish(0.01 if quick else 0.6)
	_loaded = true
	world.ambience.fade_in(0.01 if quick else 4.0)
	if _args.has("jumptest") and SaveGame.night() != int(_args.jumptest):   # testing: --jumptest=3 presses "Night 3" 12 s into the shift
		get_tree().create_timer(12.0).timeout.connect(func(): _on_test("night_%s" % _args.jumptest))
	if _args.has("test"):   # testing: --test=id,id (testing-menu buttons, one a second)
		for id in str(_args.test).split(","):
			await get_tree().create_timer(1.0).timeout
			print("TEST ", id)
			_on_test(id)
	if _args.has("carstyle"):   # testing: --carstyle=sports (any CarModel.STYLES) at the window with its driver
		story.debug_car(str(_args.carstyle))
	elif _args.has("dialog"):
		story.debug_dialog(str(_args.dialog) if str(_args.dialog) != "true" else "window")
	elif _args.has("leave_booth"):
		story.debug_leave()
	elif _args.has("shiftend"):
		story.debug_shift_end()
	elif _args.has("report"):
		story.debug_report()
	elif coop != null:
		if Net.is_host():
			hud.notify_local("Waiting for the other guards to load...", 4.0)
			await coop.wait_for_everyone()
			for id in Net.ids():
				if id != 1:
					story.send_state_to(id)
			story.start()
		else:
			Net.request("ready")
			story.guest_start()
	elif not quick or _args.has("story"):
		story.start()
	if _args.has("autoplay") and story.guest:
		var gb = load("res://scripts/net/coop_bot.gd").new()
		gb.name = "CoopBot"
		add_child(gb)
		gb.setup(story, world, hud, inspect)
	elif _args.has("autoplay"):
		var bot = load("res://scripts/story/autoplay.gd").new()
		bot.name = "Autoplay"
		add_child(bot)
		bot.setup(story, world, hud, inspect, str(_args.autoplay))
	if _args.has("pause"):
		hud.set_paused(true)
	if _args.has("roam") and story.roam:   # testing: --roam=up | out[,x,z,yaw_degrees] (night three on)
		_test_roam(str(_args.roam).split(","))
	if _args.has("newsletter"):   # testing: night three's staff newsletter, open on screen
		world.props.show_newsletter()
		story._read_newsletter()
	if _args.has("walktest"):   # testing: get up and walk into the walls; print where we end up
		_walk_test()
	if _args.has("walker"):
		story.debug_walker(int(_args.walker) if str(_args.walker) != "true" else 0)
	if _args.has("cctv"):
		_cctv_grid()
	if _args.has("hospcam"):
		_hospital_cam()
	var tw := create_tween()
	tw.tween_interval(0.0 if quick else 0.3)
	tw.tween_method(func(v): post.set_shader_parameter("fade", v), 0.0, 1.0, 0.01 if quick else 3.5)


func _test_roam(a: PackedStringArray) -> void:
	await story.roam.get_up()
	if a[0] == "out":
		await story.roam._on_door()
		if a.size() >= 3:
			world.camera.position = Vector3(float(a[1]), world.camera.floor_y + world.camera.EYE, float(a[2]))
		if a.size() >= 4:
			world.camera._wyaw = deg_to_rad(float(a[3]))


## --host[=N] / --join=IP: set up a co-op game without the title screen (for testing).
func _test_coop() -> void:
	var port := int(_args.get("port", Net.DEFAULT_PORT))
	if _args.has("host"):
		SaveGame.ensure_slot()
		SaveGame.set_progress(SaveGame.coins(), maxi(SaveGame.night(), SaveGame.COOP_NIGHT))
		var why := Net.host(port)
		print("COOP host on %d %s" % [port, why])
		var want := int(_args.host) if str(_args.host).is_valid_int() else 2
		while Net.players.size() < want:
			await get_tree().process_frame
		print("COOP starting with ", Net.ids())
		Net.start_game(SaveGame.night(), SaveGame.coins())
	else:
		var why := Net.join(str(_args.join), port)
		print("COOP join %s:%d %s" % [_args.join, port, why])
		var r: Array = await Net.begin
		SaveGame.start_guest(int(r[0]), int(r[1]))
		print("COOP joined as ", Net.my_id(), " night ", r[0])


## Render the scene (hidden behind the loading screen) until frame times settle,
## so shader compilation happens here instead of stuttering after the fade-in.
func _warm_up() -> void:
	var max_frames := 6 if _shot_path != "" else 600
	var calm := 0
	var start := Time.get_ticks_msec()
	for i in max_frames:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		calm = calm + 1 if dt < 0.05 else 0
		var elapsed := (Time.get_ticks_msec() - start) / 1000.0
		_loading.set_progress(0.62 + 0.36 * minf(elapsed / 4.0, 1.0), "")
		if i > 20 and calm >= 15:
			break
		if elapsed > 15.0:
			break


func _update_scale() -> void:
	var h := float(get_tree().root.size.y)
	var target: float = Settings.PIXEL_HEIGHTS[Settings.graphics.pixels]
	if target <= 0.0:
		target = h   # full resolution
	# At the desktop the picture needs more pixels than the PS1 look allows, or its text is mush.
	container.stretch_shrink = maxi(1, int(round(h / (maxf(640.0, target) if _hires else target))))


# ------------------------------------------------------------------ graphics options
## Applies the GRAPHICS tab (all of it on start-up, or just the option that changed).
func _apply_graphics(key := "") -> void:
	var g: Dictionary = Settings.graphics
	if key in ["", "pixels"]:
		_update_scale()
	if key in ["", "fullscreen"] and _shot_path == "":
		var w := get_window()
		if g.fullscreen:
			w.mode = Window.MODE_FULLSCREEN
		elif w.mode == Window.MODE_FULLSCREEN:
			w.mode = Window.MODE_MAXIMIZED
	if key in ["", "vsync"]:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if g.vsync else DisplayServer.VSYNC_DISABLED)
	if key in ["", "fps_cap"]:
		Engine.max_fps = Settings.FPS_CAPS[g.fps_cap]
	var env: Environment = world.environment
	if key in ["", "mist"] and not _args.has("nofog"):
		env.volumetric_fog_enabled = g.mist
	if key in ["", "reflections"]:
		env.ssr_enabled = g.reflections
	if key in ["", "ao"]:
		env.ssao_enabled = g.ao
	if key in ["", "glow"]:
		env.glow_enabled = g.glow
	if key in ["", "retro_colour"]:
		post.set_shader_parameter("color_levels", 32.0 if g.retro_colour else 256.0)
		post.set_shader_parameter("dither_strength", 1.0 if g.retro_colour else 0.0)
	if key in ["", "grain"]:
		post.set_shader_parameter("grain", 0.035 if g.grain else 0.0)
	if key in ["", "show_fps"]:
		hud.show_fps(g.show_fps)
	# Shadows only change at start-up: switching shadow maps mid-game can upset some drivers.
	if key == "" and not g.shadows:
		for l in world.find_children("*", "Light3D", true, false):
			(l as Light3D).shadow_enabled = false


# ------------------------------------------------------------------ testing menu
## Testing-menu buttons that only change this machine (everything else runs on the host in co-op).
const LOCAL_TESTS := ["readout", "flicker", "booth_a", "booth_b"]


## `who`: the guard who pressed it (a guest's buttons are done on the host).
## The testing menu's back room buttons (host).
func _back_room_test(id: String) -> void:
	var h = story.hack
	if h == null:
		hud.notify("TEST: the hospital's computer is there from night three.", 4.0)
		return
	var pid: int = h.pc_owner if h.pc_owner != 0 else story.local_player_id
	if id != "br_file" and id != "br_police" or not h.installed:
		h.install(pid)
	if id in ["br_in", "br_keith", "br_trace"]:
		h.state.dead = false
		h.connect_to(h.GATEWAY_IP, pid)
		h.login(h.USER_ID, h.PASSWORD, pid)
	match id:
		"br_in":
			hud.notify("TEST: logged in as K.PLATT. Open NightLink on the PC. The buyers are at bbs.nightowls.net/backroom.", 6.0)
		"br_file":
			h.state.downloaded.append("lowe")
			h.download_finished.emit("lowe")
		"br_keith":
			h.add_heat(60.0)
			h._ask_keith()
			hud.notify("TEST: Keith's asking. Open NightLink on the PC.", 4.0)
		"br_trace":
			h.add_heat(80.0)
			h._suspect = true
			hud.notify("TEST: they're tracing the call. Open NightLink on the PC and hang up before the line's all noise.", 6.0)
		"br_police":
			story.events.computer_found(false)


func _on_test(id: String, who := 1) -> void:
	var resume := true
	if id in ["radio_kit", "masts", "link"] and not Net.active():
		hud.notify_local("The old PC and the radio link are co-op only: host a game first (you can start it on your own).", 5.0)
		return
	# Co-op: the host runs the night, so a guest's button is done there and everyone sees the result.
	if Net.active() and story.guest and not id in LOCAL_TESTS:
		Net.request("test", [id])
		hud.notify_local("TEST: asked the host to do that.", 2.5)
		if hud.paused:
			hud.set_paused(false)
		return
	if Net.active() and id in ["night_1", "night_2", "reset", "booth_a", "booth_b"]:
		hud.notify_local("Co-op nights start at night three.", 3.0)
		return
	if id.begins_with("bx_") and story.events == null or id in ["hut", "alarm", "police", "baxter", "crate", "picklock", "radio_kit", "masts", "link"] and story.events == null:
		hud.notify_local("That's from night three on. Jump to night 3 first.", 3.5)
		return
	match id:
		"scanner":
			SaveGame.add_upgrade("boot_scanner")
			story.send_upgrades()
			hud.notify("TEST: you've got a BootScan. Boots you open show what's worth what.", 4.0)
		"wedge":
			SaveGame.add_upgrade("boot_wedge")
			story.send_upgrades()
			hud.notify("TEST: you've got a boot wedge. Go out and click the back of a car to open its boot.", 5.0)
		"hut": story.events.debug_unlock_hut()
		"radio_kit":
			story.events.give(who, "radio_kit")
			story._tell(who, "TEST: a CB set and aerial. Go outside: one goes on the back wall of the booth (left end), one on the left side of the old hut.", 7.0)
		"masts", "link": story.events.debug_link(id == "link", who)
		"alarm":
			if story.events.alarm_car == null:
				story.events.start_alarm()
		"police": story.events.police_walk()
		"br_in", "br_file", "br_keith", "br_trace", "br_police":
			_back_room_test(id)
		"baxter": story.events.baxter_outside(true, 300.0)
		"bx_steady", "bx_greedy", "bx_jumpy", "bx_desperate", "bx_rough", "bx_want":
			if story.events._baxter_busy:
				return
			story.events._baxter_gone()
			if id == "bx_want":
				story.events.test_want = "boombox"
			else:
				story.events.test_mood = id.trim_prefix("bx_")
			if SaveGame.stash().filter(func(i): return not BootItems.is_story(i)).is_empty():
				SaveGame.set_stash(SaveGame.stash() + ["guitar", "boombox", "camera"])
				world.booth.show_crate(SaveGame.stash())
				story.crate_sync()
			await get_tree().process_frame
			story.events.baxter_outside(true, 300.0)
		"crate":
			SaveGame.set_stash(["guitar", "radio", "camera", "cigs", "newsletter"])
			world.booth.show_crate(SaveGame.stash())
			story.crate_sync()
			hud.notify("TEST: the crate has a guitar, a radio, a camera bag and cigarettes in it.", 4.0)
		"picklock":
			SaveGame.add_upgrade("pick_lock")
			SaveGame.set_story("pick_lock_night", 0)
			story.events._have_lock()
			Net.send("n3_lock")
			hud.notify("TEST: you've got a pick lock (usable tonight).", 4.0)
		"time_1": NightClock.set_time(1, 0)
		"time_455": NightClock.set_time(4, 55)
		"time_658": NightClock.set_time(6, 58)
		"next_car": story.skip_wait()
		"car_now":
			if story.current == null:
				story.debug_visitor(randi() % (story.arrivals.size() - 1))
			else:
				hud.notify("There's already a car at the window.", 3.0)
		"leaver": story.debug_send_leaver()
		"clockout":
			NightClock.set_time(6, 59)
			story.debug_shift_end_now()
		"leave": story.debug_leave()
		"report": story.debug_report()
		"w_clear": Weather.set_profile("clear", 4.0)
		"w_rain": Weather.set_profile("rain_mist", 4.0)
		"w_storm": Weather.set_profile("storm", 4.0)
		"w_fog": Weather.set_profile("fog", 4.0)
		"w_flash": Weather.strike_lightning(1.0)
		"night_1", "night_2", "night_3", "night_4":   # jump straight to that night (keeps your coins, restarts the shift)
			story._save_progress(story.money, int(id.substr(6)))
			if Net.active():   # everyone goes to that night
				Net.ready_ids = {1: true}
				Net.send("next_night", [story.money, int(id.substr(6))])
			story._restart()
		"booth_a", "booth_b":
			story._save_progress(story.money, 1 if id == "booth_a" else 2)
			story._restart()
		"flicker": world.booth.force_flicker()
		"gate":
			if world.lot.gate.is_open:
				world.lot.gate.close()
			else:
				world.lot.gate.open()
		"coins":
			story.money += 5
			hud.set_money(story.money)
			resume = false
		"reset":
			story._save_progress(story.START_MONEY, 1)
			story._restart()
		"readout":
			hud.toggle_debug()
	if resume and hud.paused:
		hud.set_paused(false)



func _process(_delta: float) -> void:
	if not _loaded:
		return
	var win := get_tree().root
	var size := Vector2(win.size)
	if world.camera.state == world.camera.State.WALK:
		world.camera.set_pointer(Vector2.ZERO)   # standing: you use what's in the middle of the view
	elif bot_pointer != null:
		world.camera.set_pointer(bot_pointer)
	elif _args.has("pointer"):
		world.camera.set_pointer(_args.pointer)
	elif size.x > 0.0:
		var m := win.get_mouse_position()
		world.camera.set_pointer(Vector2(m.x / size.x * 2.0 - 1.0, m.y / size.y * 2.0 - 1.0).clamp(Vector2(-1, -1), Vector2(1, 1)))

	_update_desktop_mode(size)

	if _args.has("record") and _shot_path != "":   # testing: --record=dir saves frames from --rec_from (for clips)
		var rf := int(_args.get("rec_from", 60))
		if _frame >= rf and _frame % int(_args.get("rec_step", 2)) == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/r_%05d.png" % [str(_args.record), _frame])
	if _shot_path != "":
		_frame += 1
		if _args.has("lightning") and _frame == _shot_frames - 4:
			Weather.strike_lightning(1.0, 0.1)
		if _frame == _shot_frames:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_shot_path)
			print("Saved screenshot: ", _shot_path)
			get_tree().quit()


## Every computer the player can lean in to: the booth's (desk_props.gd) and, in co-op, the second
## hut's (pc_station.gd). Both have crt_interact, desktop and screen_pixel().
var pcs: Array = []


func _register_pc(p: Node) -> void:
	if pcs.has(p):
		return
	pcs.append(p)
	var desk = p.desktop
	desk.world = world
	desk.refresh_hack_icon()   # NightLink, if MediCare was installed on an earlier night
	desk.state_changed.connect(func(on): if _pc() == p: hud.set_hint("Esc to sit back" if on else "Right click to sit back", on))
	desk.sound.connect(func(n, db): world.ambience.play_ui(n, db))
	world.camera.focus_changed.connect(func(f): desk.set_away(f != p.crt_interact))


## The computer the camera is leaned in to (or the booth's).
func _pc() -> Node:
	for p in pcs:
		if is_instance_valid(p) and world.camera.focus == p.crt_interact:
			return p
	return world.props


## Higher render resolution and a hidden system cursor while the player is using the desktop.
func _update_desktop_mode(win_size: Vector2) -> void:
	var desk = _pc().desktop
	var want: bool = _at_crt() and desk.is_on()
	if want != _hires:
		_hires = want
		_update_scale()
	var over := false
	if want and not hud.paused:
		var px := _screen_px(win_size)
		over = _on_screen(px) or _desk_drag
	# Keep the cursor inside the window while using the desktop; released on alt-tab.
	var focused := DisplayServer.window_is_focused()
	var confine: bool = want and not hud.paused and focused
	var mode := Input.MOUSE_MODE_VISIBLE
	var walking: bool = world.camera.state == world.camera.State.WALK
	if story.ending:
		mode = Input.MOUSE_MODE_VISIBLE   # the end screen: you need the cursor to click NEXT NIGHT
	elif walking and not hud.paused and focused and _shot_path == "" and not world.camera.blocked:
		mode = Input.MOUSE_MODE_CAPTURED
	elif confine:
		mode = Input.MOUSE_MODE_CONFINED_HIDDEN if over else Input.MOUSE_MODE_CONFINED
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode
	desk.set_pointer_visible(over)


## Leaned in to the CRT (not some other close-up view like the side window).
func _at_crt() -> bool:
	return world.camera.state == world.camera.State.ZOOMED and world.camera.focus == _pc().crt_interact


func _pointer_ndc(pos: Vector2, win_size: Vector2) -> Vector2:
	return Vector2(pos.x / win_size.x * 2.0 - 1.0, pos.y / win_size.y * 2.0 - 1.0)


func _screen_px(win_size: Vector2, pos := Vector2(-1, -1)) -> Vector2:
	var m := pos if pos.x >= 0.0 else get_tree().root.get_mouse_position()
	return _pc().screen_pixel(world.camera, _pointer_ndc(m, win_size))


func _on_screen(px: Vector2) -> bool:
	return px.x >= 0.0 and px.y >= 0.0 and px.x < 640.0 and px.y < 480.0


## Sends mouse and keyboard to the desktop while the player is leaned in to the screen.
## Returns true if the event was used.
func _desktop_input(event: InputEvent) -> bool:
	var desk = _pc().desktop
	if not _at_crt():
		_desk_drag = false
		return false
	var win_size := Vector2(get_tree().root.size)
	if event is InputEventMouse:
		var px := _screen_px(win_size, event.position)
		var on := _on_screen(px)
		if not desk.is_on():
			# The green terminal: click the glass to start the computer.
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and on:
				desk.power_on()
				return true
			return false
		var left_down: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if event is InputEventMouseButton:
			if event.pressed and not on:
				return event.button_index != MOUSE_BUTTON_RIGHT   # right click off the glass = sit back
			if not event.pressed and not on and not _desk_drag:
				return false
			if left_down:
				_desk_drag = true
			elif not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_desk_drag = false
		elif not on and not _desk_drag:
			return false
		px = px.clamp(Vector2.ZERO, Vector2(639, 479))
		var e: InputEventMouse = event.duplicate()
		e.position = px
		e.global_position = px
		if e is InputEventMouseMotion:
			e.relative = px - _desk_last
		_desk_last = px
		desk.push_input(e, true)
		return true
	if event is InputEventKey and desk.is_on():
		if event.pressed and event.keycode == KEY_ESCAPE:
			return desk.escape()   # closes a menu/dialog, otherwise falls through to "sit back"
		if event.keycode >= KEY_F1 and event.keycode <= KEY_F12:
			return false
		desk.push_input(event, true)
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not _loaded:
		return
	if not hud.paused and _desktop_input(event):
		return
	if event is InputEventMouseMotion and world.camera.state == world.camera.State.WALK and not hud.paused:
		world.camera.look(event.relative)
		return
	if event is InputEventMouseButton and event.pressed:
		if hud.paused:
			hud.set_paused(false)
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if (hud.waiting_click or not world.camera.hovered) and hud.skip_line():
				return
			if world.camera.hovered:
				world.ambience.play_ui("mouse_click", -8.0)
			world.camera.click()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			world.camera.back()
	elif event is InputEventKey and event.pressed and not event.echo:
		if hud.waiting_click and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			hud.skip_line()
			return
		# The weather, lights and barrier keys are the host's: a guest's would only change their own copy.
		if story.guest and event.keycode >= KEY_F1 and event.keycode <= KEY_F8:
			return
		match event.keycode:
			KEY_ESCAPE:
				if not world.camera.back():
					hud.set_paused(not hud.paused)
			KEY_Q:
				if hud.paused:
					get_tree().quit()
			KEY_F1:
				Weather.set_profile("clear", 8.0)
			KEY_F2:
				Weather.set_profile("rain_mist", 8.0)
			KEY_F3:
				Weather.set_profile("storm", 8.0)
			KEY_F4:
				Weather.set_profile("fog", 8.0)
			KEY_F5:
				Weather.strike_lightning(1.0)
			KEY_F6:
				Weather.set_heavy(not Weather.heavy, 6.0)
			KEY_F7:
				world.booth.force_flicker()
			KEY_F8:
				if world.lot.gate.is_open:
					world.lot.gate.close()
				else:
					world.lot.gate.open()
			KEY_F9:
				hud.toggle_debug()
			KEY_F10, KEY_P:
				hud.set_paused(not hud.paused)
			KEY_F11:
				Settings.set_graphics("fullscreen", not Settings.graphics.fullscreen)
			KEY_N:
				story.open_notes()
			KEY_J:
				story.toggle_journal()
			KEY_G:
				if story.roam:   # night three on: get up / sit back down
					story.roam.toggle()
			KEY_E:
				# Standing: E uses what you're looking at (the door needs it to leave).
				if world.camera.state == world.camera.State.WALK and world.camera.hovered and not world.camera.blocked:
					var it = world.camera.hovered
					it.key_used.emit()
					if it == world.booth.light_switch:
						it.activate()
			KEY_F12:
				# Testing menu.
				hud.set_paused(true)
				hud.show_tab("TESTING")


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else true
	if _args.has("screenshot"):
		_shot_path = _args.screenshot
		_shot_frames = int(_args.get("frames", "90"))
	if _args.has("pointer"):
		var p: PackedStringArray = str(_args.pointer).split(",")
		_args.pointer = Vector2(float(p[0]), float(p[1]))


## Testing (--hospcam): a big picture from camera 1 re-aimed at the hospital end of the aisle.
func _hospital_cam() -> void:
	var c: Dictionary = world.cctv.cams[0]
	c.viewport.size = Vector2i(1280, 720)
	c.camera.look_at_from_position(Vector3(-44.0, 2.0, -2.0), Vector3(-60.0, 1.4, -7.4))
	c.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var tr := TextureRect.new()
	tr.texture = c.viewport.get_texture()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(tr)


## Testing (--cctv): shows the four camera feeds, with the CCTV look, in a 2x2 grid over everything.
func _cctv_grid() -> void:
	world.cctv.acquire()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var shader := load("res://shaders/cctv.gdshader")
	for i in 4:
		world.cctv.cams[i].viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var tr := TextureRect.new()
		tr.texture = world.cctv.texture(i)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.size = Vector2(478, 358)
		tr.position = Vector2(160 + (i % 2) * 480, 1 + (i / 2) * 360)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("seed", float(i))
		tr.material = m
		layer.add_child(tr)


func _apply_args() -> void:
	if _args.has("logbook"):   # testing: --logbook opens the previous operator's page
		get_tree().create_timer(1.0).timeout.connect(func(): story._on_logbook())
	if _args.has("wet"):   # testing: --wet=0.9 opens the side window with the sill that wet
		world.booth.set_side_window(true)
		world.booth.sill_wet = float(_args.wet)
		world.booth.side_open = 1.0
	if _args.has("time"):   # e.g. --time=6.25 (hours) for checking the sunrise
		var th := float(_args.time)
		NightClock.set_time(int(th), int((th - int(th)) * 60.0))
	if _args.has("weather"):
		Weather.set_profile(_args.weather, 0.0)
	if _args.has("rain"):
		var r := float(_args.rain)
		Weather.force(r, lerpf(0.25, 0.8, r), Weather.fog, 0.0)
		Weather.wetness = 1.0
	if _args.has("cam"):
		# Debug camera: --cam=x,y,z,yaw,pitch (degrees)
		var c: PackedStringArray = str(_args.cam).split(",")
		world.camera.state = world.camera.State.MOVING
		world.camera.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
		world.camera.rotation_degrees = Vector3(float(c[4]), float(c[3]), 0)
		if _args.has("out") and story.roam:   # standing in the car park, torch on
			story.roam._set_outside(true)
	# Health line in the log every 15 s (or --perflog=N). The log is user://logs/godot.log;
	# on Windows: %APPDATA%\Godot\app_userdata\Dark Park\logs\godot.log
	_perf_log()
	if _args.has("paused"):
		hud.set_paused(true)
		if _args.has("tab"):
			hud.show_tab(str(_args.tab))
	if _args.has("nofog"):
		world.environment.volumetric_fog_enabled = false
	if _args.has("audiotest") or _args.has("novisuals"):
		_strip_visuals()  # audio-only run: make software rendering fast
	if _args.has("audiotest"):
		_audio_stress_test()
	if _args.has("answer"):   # testing: pick up the phone as soon as it rings
		var t := Timer.new()
		t.wait_time = 0.5
		t.autostart = true
		t.timeout.connect(story._on_phone)
		add_child(t)
	if _args.has("leave"):   # testing: send one evening car home now
		get_tree().create_timer(0.5).timeout.connect(func(): story._leavers[int(_args.leave)].go())
	if _args.has("notes"):   # testing: --notes="..." [--opennotes]
		story.notes = str(_args.notes).replace("|", "\n")
		if _args.has("opennotes"):
			get_tree().create_timer(1.0).timeout.connect(story.open_notes)
	if _args.has("tiptest"):
		hud.tip("test", "You can write things down. Press N (or click the notepad on the desk) and type.")
	if _args.has("cratetest"):   # testing: open the storage crate with things in it
		SaveGame.set_stash(["guitar", "radio", "newsletter", "cigs"])
		story.carrying = ["camera"]
		world.booth.show_crate(SaveGame.stash())
		get_tree().create_timer(1.0).timeout.connect(story._open_crate)
	if _args.has("alarmtest") and story.events:   # testing: a lot car's alarm (--alarmtest=N picks the car)
		story.events._alarm_go(int(_args.alarmtest) if str(_args.alarmtest).is_valid_int() else 1)
		if _args.has("alarmoff"):
			get_tree().create_timer(1.0).timeout.connect(story.events._check_car)
		if _args.has("readnote"):
			get_tree().create_timer(2.0).timeout.connect(story.events._read_note)
	if _args.has("buyhost") and story.events:   # testing (co-op host): Baxter turns up, crate has things
		SaveGame.set_stash(["guitar", "radio", "newsletter"])
		world.booth.show_crate(SaveGame.stash())
		get_tree().create_timer(25.0).timeout.connect(func(): story.events.baxter_outside(true, 300.0))
		get_tree().create_timer(75.0).timeout.connect(func(): print("HOST CRATE ", SaveGame.stash(), " sold=", story.sales_tonight, " money=", story.money))
	if _args.has("buyguest") and story.events:   # testing (co-op guest): walk up to Baxter and sell one thing
		get_tree().create_timer(40.0).timeout.connect(func():
			print("GUEST SEES BAXTER ", is_instance_valid(story.events.baxter), " crate=", SaveGame.stash())
			story.roam._set_outside(true)
			story._stash_ui.auto_sell = true
			story.events._on_baxter())
		get_tree().create_timer(75.0).timeout.connect(func(): print("GUEST CRATE ", SaveGame.stash()))
	if _args.has("hutdesk") and story.events:   # testing: open the hut, lean in to its PC and boot it
		story.events.debug_unlock_hut()
		get_tree().create_timer(1.0).timeout.connect(func():
			world.camera.zoom_to(story.events.hut_pc.crt_interact)
			story.events.hut_pc.desktop.power_on(true)
			if str(_args.hutdesk) != "true":
				get_tree().create_timer(3.0).timeout.connect(func(): story.events.hut_pc.desktop.open_app(str(_args.hutdesk))))
	if _args.has("sharehost"):   # testing (co-op host): use the booth PC; later, check the hut PC's screen
		get_tree().create_timer(20.0).timeout.connect(func():
			world.camera.zoom_to(world.props.crt_interact)
			world.props.desktop.power_on(true)
			get_tree().create_timer(3.0).timeout.connect(func(): world.props.desktop.open_app("notepad")))
		get_tree().create_timer(60.0).timeout.connect(func():
			var hp = story.events.hut_pc if story.events else null
			print("HOST pc_owner=", story.pc_owner(), " hut_owner=", story.events.hut_pc_owner if story.events else -1,
				" hut_open=", SaveGame.story("hut_open"), " hut screen=", hp.crt_screen_mat.get_shader_parameter("screen").get_class() if hp else "none"))
	if _args.has("shareguest"):   # testing (co-op guest): see the host's screen; open the hut from the test menu, use its PC
		get_tree().create_timer(28.0).timeout.connect(func():
			print("GUEST booth screen=", world.props.crt_screen_mat.get_shader_parameter("screen").get_class(), " owner=", story.pc_owner())
			_on_test("hut"))
		get_tree().create_timer(36.0).timeout.connect(func():
			print("GUEST hut=", story.events.hut != null, " door_locked=", story.events._hut_it.enabled)
			story.roam._set_outside(true)
			world.camera.zoom_to(story.events.hut_pc.crt_interact)
			story.events.hut_pc.desktop.power_on(true))
	if _args.has("wedgeguest"):   # testing (co-op guest): the free boot wedge from the testing menu reaches everyone
		get_tree().create_timer(25.0).timeout.connect(func(): _on_test("wedge"))
		get_tree().create_timer(32.0).timeout.connect(func(): print("GUEST WEDGE ", SaveGame.has_upgrade("boot_wedge")))
	if _args.has("bootguest"):   # testing (co-op guest): open a lot car's boot and take something, through the host
		get_tree().create_timer(22.0).timeout.connect(func(): _on_test("wedge"))
		get_tree().create_timer(28.0).timeout.connect(func():
			story.roam._set_outside(true)
			story._open_boot(world.lot.cars[1]))
		get_tree().create_timer(34.0).timeout.connect(func():
			var m = world.lot.cars[1]
			var ids: Array = story._boot_ids(m)
			print("GUEST boot_open=", m.boot_open, " items=", ids)
			if not ids.is_empty():
				story._on_take(m, 0, ids[0]))
		get_tree().create_timer(40.0).timeout.connect(func(): print("GUEST carrying=", story.carrying, " items now=", story._boot_ids(world.lot.cars[1])))
	if _args.has("boothost"):   # testing (co-op host): what the host sees of the guest's boot
		get_tree().create_timer(42.0).timeout.connect(func():
			var m = world.lot.cars[1]
			print("HOST boot_open=", m.boot_open, " items=", story._boot_ids(m), " pending=", m.get_meta("pending", -1)))
	if _args.has("journal") and story.journal:   # testing: a well-thumbed journal, opened after --journal_at seconds
		_journal_test()
	if _args.has("towntest"):   # testing: --towntest=train|walkers|bus
		var tt := str(_args.towntest)
		var c = world.lot.city
		if tt == "train":
			c.test_train()
		elif tt == "walkers":
			c.test_walkers()
		elif tt == "bus":
			get_tree().create_timer(float(_args.get("traffic_at", 0.0))).timeout.connect(func():
				var b: Node3D = c._make_bus()
				b.position = Vector3(-40.0, c.G, c.FAR_ROAD_Z + 1.8)
				b.rotation.y = PI * 0.5
				c.add_child(b)
				c._cars.append({"node": b, "dir": 1.0, "speed": 9.0}))
	if _args.has("traffictest"):   # testing: cars going past on both roads now
		get_tree().create_timer(float(_args.get("traffic_at", 0.0))).timeout.connect(world.lot.city.test_traffic)
	if _args.has("puddletest"):   # testing: someone splashing through the puddle in the aisle, every 0.4 s
		var pd = world.lot.puddles
		var spot: Vector3 = pd.SPOTS[int(_args.get("puddle", 1))]
		var k := [0]
		var tm := Timer.new()
		tm.wait_time = 0.4
		tm.autostart = true
		add_child(tm)
		tm.timeout.connect(func():
			k[0] += 1
			pd.splash(Vector3(spot.x - 0.9 + fmod(k[0] * 0.45, 1.8), 0, spot.y + sin(k[0]) * 0.3), 1.0))
	if _args.has("readtest"):   # testing: another guard reading the journal, as the other player sees it
		_read_test()
	if _args.has("objtest") and story.events:   # testing: night three's task list, and the co-op feed
		story.events.add_tasks()
		hud.add_objective("shift", "Stay at your post until 07:00")
		hud.complete_objective("t_calls")
		hud.overhearing = true
		hud.say("Kevin", "Dog had me up at five. Biscuit. Spaniel. Daft as a brush.")
		hud.show_choices([{"text": "Biscuit. Good name."}, {"text": "Bet he's the password to everything."}], 8.0, false, "P2")
	if _args.has("policetest") and story.events:   # testing: the police walk-round
		story.events.police_walk()
		if _args.has("policelog"):
			for t in [10.0, 30.0, 50.0, 70.0, 90.0, 110.0]:
				get_tree().create_timer(t).timeout.connect(func(): print("POLICE t=", t, " ", story.events.police.global_position if is_instance_valid(story.events.police) else "gone"))
	if _args.has("baxtertest") and story.events:   # testing: Baxter by the payphone
		story.events.test_mood = str(_args.get("mood", ""))   # (--mood=greedy --want=tv --haggle: walk up and start)
		story.events.test_want = str(_args.get("want", ""))
		if _args.has("haggle"):
			SaveGame.set_stash(["guitar", "boombox", "tv", "newsletter"])
			SaveGame.set_story("baxter_deal")
			get_tree().create_timer(2.0).timeout.connect(func():
				await story.roam.get_up()
				story.roam._set_outside(true)
				await world.camera.walk_to(Vector3(11.2, world.camera.floor_y + world.camera.EYE, -40.0), 0.0, 0.1)
				if _args.haggle is String and _args.haggle == "look":
					return
				if _args.haggle is String and _args.haggle == "offer":
					get_tree().create_timer(3.0).timeout.connect(func(): story._stash_ui._do("show", [0, 1]))
				story._stash_ui.auto_sell = str(_args.haggle) == "auto"
				story.events._on_baxter())
		story.events.baxter_outside(_args.has("deal"), 400.0)
	if _args.has("hut") and story.events and story.events.hut == null:   # testing: the co-op hut
		story.events._build_hut()
	if _args.has("hutopen") and story.events:   # testing: the old hut picked, with things in its box
		story.events.debug_unlock_hut()
		SaveGame.set_hut_stash(["tv", "camera", "records"])
		story.events.show_hut_box(SaveGame.hut_stash())
		if _args.has("hutshut"):
			story.events.hut_door(story.local_player_id)
	if _args.has("radiotest") and story.events:   # testing (co-op): --radiotest=masts|link|linked|kit
		var rt := str(_args.radiotest)
		if rt == "kit":
			story.carrying.append("radio_kit")
			story._update_carry()
		else:
			story.events.put_up_mast("booth", 1)
			story.events.put_up_mast("hut", 1)
			if rt in ["link", "linked"]:
				for m in story.events._masts.values():
					m.t = 100.0   # (already up)
				story.events.start_link()
				story.events.radio.progress = float(_args.get("progress", 0.38)) if rt == "link" else 0.9999
				if _args.has("wizspeed"):   # (hurry the transfer along, for a clip)
					var hurry := Timer.new()
					hurry.wait_time = 0.1
					hurry.autostart = true
					add_child(hurry)
					hurry.timeout.connect(func(): story.events.radio.progress += 0.1 * float(_args.wizspeed) / story.events.LINK_SECONDS if not story.events.radio.linked else 0.0)
	if _args.has("linksend") and story.events:   # testing (co-op): --linksend=booth|hut sends a file from that PC (after --radiotest=linked)
		get_tree().create_timer(float(_args.get("send_at", 6.0))).timeout.connect(func():
			var from := str(_args.linksend)
			var os = story.events.link.pc(from)
			os.vfs.make_dir("C:\\DOWNLOADS")
			os.vfs.write("C:\\DOWNLOADS\\LOWE_J.TXT", story.hack.file_text("lowe"))
			for f in story.events.link.files_on(os):
				if f.name == "LOWE_J.TXT":
					print("LINKSEND ", story.events.link.send_file(from, f, story.local_player_id)))
	if _args.has("clean"):
		hud.visible = false
	if _args.has("linkguest"):   # testing (co-op guest): do the whole radio link as a guest, through the host
		_link_guest_test()
	if _args.has("linkhost"):   # testing (co-op host): what the host has after that
		for t in [30.0, 60.0, 85.0]:
			get_tree().create_timer(t).timeout.connect(func():
				var ev = story.events
				print("HOST t=", t, " radio=", ev.radio, " masts=", ev._masts.keys(), " fitting=", ev.fitting.keys(), " hut_owner=", ev.hut_pc_owner,
					" share=", ev.link.state.share, " booth RECEIVED=", world.props.desktop.vfs.list("C:\\RECEIVED").map(func(n): return n.name), " log=", ev.link.state.log))
	if _args.has("masttest") and story.events:   # testing (co-op): --masttest=booth|hut puts that mast up; with --watch it's another guard doing it
		_mast_test(str(_args.masttest), _args.has("watch"))
	if _args.has("inspecttest"):   # testing: the supervisor drops in with the crate out
		SaveGame.set_stash(["guitar", "newsletter"])
		world.booth.show_crate(SaveGame.stash())
		story._run_inspection(true)
	if _args.has("buyertest"):   # testing: the buyer's deal
		SaveGame.set_stash(["guitar", "radio", "newsletter", "cigs"])
		get_tree().create_timer(1.0).timeout.connect(func(): story._stash_ui.sale(SaveGame.stash()))
	if _args.has("bootlook"):   # testing: --bootlook=N opens lot car N's boot and looks into it
		get_tree().create_timer(1.5).timeout.connect(func():
			var m = world.lot.cars[int(_args.bootlook)]
			story.roam._set_outside(true)
			world.camera.state = world.camera.State.WALK
			story._open_boot(m)
			get_tree().create_timer(1.2).timeout.connect(func(): world.camera.zoom_to(m.boot_interact)))
	if _args.has("boottest"):   # testing: open a lot car's boot as if standing behind it
		get_tree().create_timer(1.5).timeout.connect(func():
			if story.roam:
				story.roam.outside = true
			story._open_boot(world.lot.cars[1]))
	if _args.has("car"):
		story.debug_visitor(int(_args.car))
		if _args.has("idcard"):
			get_tree().create_timer(1.5).timeout.connect(func(): story._on_card(story.current, story.arrivals[int(_args.car)], story.results[-1]))
		if _args.has("vlog"):
			get_tree().create_timer(1.5).timeout.connect(func(): story._open_log())
		if _args.has("plate"):
			get_tree().create_timer(1.5).timeout.connect(func(): inspect.show_plate(story.arrivals[int(_args.car)].reg))
		if _args.has("drivein"):
			get_tree().create_timer(1.0).timeout.connect(func(): story._on_raise())
	if _args.has("side") or _args.has("sideopen"):
		await get_tree().create_timer(0.1).timeout
		world.camera.zoom_to(world.booth.side_view)
		if _args.has("sideopen"):
			world.booth.set_side_window(true)
	if _args.has("zoom") or (_args.has("desktop") and not _args.has("seated")):
		await get_tree().create_timer(0.1).timeout
		world.camera.zoom_to(world.props.crt_interact)
	if _args.has("desktop"):
		_open_desktop_for_test()


func _say_for_test(what: PackedStringArray) -> void:
	await get_tree().create_timer(1.0).timeout
	for w in what:
		var r: Dictionary = story.back_room.act(w.get_slice(":", 0), Array(w.get_slice(":", 1).split("/")), story.local_player_id, "booth")
		if r.msg != "":
			print("BACK ROOM: ", r.msg)
		await get_tree().create_timer(6.0).timeout


## --linkguest: a guest fits both masts, sets the link up, sends a file and tries the booth's switch.
func _link_guest_test() -> void:
	await get_tree().create_timer(14.0).timeout
	var ev = story.events
	var cam = world.camera
	_on_test("hut")
	story.roam._set_outside(true)
	cam.state = cam.State.WALK
	for which in ["booth", "hut"]:
		story.carrying.append("radio_kit")
		ev._on_mast(which)
		await get_tree().create_timer(2.0).timeout
		print("GUEST fitting ", which, ": mast=", ev._masts.has(which), " busy=", cam.state == cam.State.MOVING, " carrying=", story.carrying)
		await get_tree().create_timer(13.0).timeout
		print("GUEST fitted ", which, ": on=", ev._masts[which].on, " back on feet=", cam.state == cam.State.WALK)
	var os = ev.hut_pc.desktop
	os.power_on(true)
	os.set_away(false)
	await get_tree().create_timer(2.0).timeout
	print("GUEST wizard=", is_instance_valid(ev._link_win), " owner=", ev.hut_pc_owner)
	ev.start_link()
	await get_tree().create_timer(3.0).timeout
	print("GUEST progress=", ev.radio.progress)
	Net.request("test", ["link"])   # (skips to the end of the transfer)
	while not ev.radio.linked:
		await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	print("GUEST linked: offline=", os.offline, " hutnet=", os.windows.map(func(w): return w.app.name if w.app else ""), " signal=", ev.link.state.signal)
	os.visited.emit("www.ashfordgeneral.org")
	os.vfs.make_dir("C:\\DOWNLOADS")
	os.vfs.write("C:\\DOWNLOADS\\GUEST.TXT", "from the guest")
	for f in ev.link.files_on(os):
		if f.name == "GUEST.TXT":
			ev.link.send_file("hut", f, story.local_player_id)
	await get_tree().create_timer(1.5).timeout
	print("GUEST sending=", ev.link.state.send)
	await get_tree().create_timer(9.0).timeout
	print("GUEST sent; booth has ", world.props.desktop.vfs.list("C:\\RECEIVED").map(func(n): return n.name), " log=", ev.link.state.log)
	ev.link.set_share(false, story.local_player_id, "booth")
	await get_tree().create_timer(1.0).timeout
	print("GUEST line cut: share=", ev.link.state.share, " offline=", os.offline)


## --masttest: this guard fits a radio mast, or stands back and watches another one do it (--clean: no text over it).
func _mast_test(which: String, watch: bool) -> void:
	hud.visible = not _args.has("clean")
	await get_tree().create_timer(float(_args.get("mast_at", 0.5))).timeout
	var ev = story.events
	var cam = world.camera
	var spot: Array = ev._mast_spot(which)
	var base: Node3D = world.booth if which == "booth" else ev.hut
	var frame := base.global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(spot[1])), spot[0])
	story.roam._set_outside(true)
	story.roam.in_chair = false
	cam.state = cam.State.WALK
	cam.fov = 70.0
	hud.set_look_left(false)
	story.roam._refresh()
	if not watch:
		cam.global_transform = Transform3D(Basis.looking_at(frame.basis * Vector3(-0.2, -0.05, -1), Vector3.UP), frame * Vector3(0.5, 1.5, 2.6))
		cam.let_go()
		await get_tree().create_timer(0.6).timeout
		story.carrying.append("radio_kit")
		ev._on_mast(which)
		return
	var eye: Vector3 = frame * Vector3(-2.0, 1.5, 2.9)
	cam.global_transform = Transform3D(Basis.looking_at(frame * Vector3(0.2, 1.75, 0.2) - eye, Vector3.UP), eye)
	cam.let_go()
	Net.players[2] = {"guard": 1}
	coop._add_guard(2)
	ev.put_up_mast(which, 2)
	while true:
		var m = ev._masts[which]
		var e: Vector3 = m.view_point(m.t)
		var look: Vector3 = m.look_point(m.t) - e
		coop._on_pose(2, Transform3D(Basis.looking_at(look, Vector3.UP), e), 2)
		await get_tree().process_frame


## --desktop: boot the desktop straight away and open the listed programs (for screenshots).
func _open_desktop_for_test() -> void:
	var desk = world.props.desktop
	desk.net_connected = _args.has("online")
	desk.power_on(true)
	await get_tree().create_timer(0.3).timeout
	if _args.has("menu"):
		desk.toggle_start()
	if _args.has("volpopup"):
		desk._volume_popup()
	# --mcarefile : put MCARE95.EXE in C:\\DOWNLOADS and run it (shows the installer)
	if _args.has("mcarefile"):
		desk.vfs.make_dir("C:\\\\DOWNLOADS")
		desk.vfs._file("C:\\\\DOWNLOADS\\\\MCARE95.EXE", "MZ", 1210 * 1024)
		load("res://scripts/desktop/dialogs.gd").open_file(desk, "C:\\\\DOWNLOADS\\\\MCARE95.EXE")
	# --hackstep=dial|login|wrong|find|files|keith|trace|done : put the hospital hack into that step (night 3, with --desktop=remote)
	if _args.has("hackstep") and story.hack:
		var h = story.hack
		var step := str(_args.hackstep)
		if step != "dial":
			h.connect_to(h.GATEWAY_IP, 1)
		if step == "wrong":
			h.login("K.PLATT", "SPOT", 1)
		if step in ["find", "files", "keith", "trace", "done"]:
			story.flags["clue_pet_biscuit"] = true
			h.login(h.USER_ID, h.PASSWORD, 1)
			h.search(str(_args.get("find", "doyle")), 1)
			if step != "find":
				h.open_record(str(_args.get("who", "doyle")), 1)
				h.start_download(str(_args.get("who", "doyle")), 1)
				h.state.progress = 0.55
		if step == "keith":
			h.heat = 60.0
			h.state.banner = h.BANNERS[2]
			h._ask_keith()
		if step == "trace":
			h.heat = 80.0
			h.state.banner = h.BANNERS[3]
			h._suspect = true
			h.state.noise = 0.35
		if step == "done":
			h.state.progress = 0.99
			h.state.downloaded.append("lowe")
			h.download_finished.emit("lowe")   # saves it to C:\\DOWNLOADS
			story.risk = 22
		if step == "login":
			story.flags["clue_pet_biscuit"] = true
	# --backroom=lowe,plant : those posts are up on the back room's board. --brfiles=lowe,marsh : those people's
	# files are on this PC. --brsay=more:lowe,letter:marsh/4 : and that's what's been said (3 s apart).
	if _args.has("backroom") and story.back_room:
		desk.net_connected = true
		var br = story.back_room
		br._queue.clear()
		br.state.jobs.clear()
		for id in str(_args.backroom).split(",", false):
			br._post(id)
	for id in str(_args.get("brfiles", "")).split(",", false):
		desk.vfs.make_dir("C:\\DOWNLOADS")
		desk.vfs.write("C:\\DOWNLOADS\\" + story.Records.file_name(id), story.Records.text(id))
	if _args.has("pcvisit"):   # --pcvisit=booth|hut : an officer's on his way to look at that PC, now
		story.events.visiting = str(_args.pcvisit)
		story.events.police_walk(true)
		story.events.visit(_args.pcvisit == "hut")
	if _args.has("brsay"):
		_say_for_test(str(_args.brsay).split(",", false))
	for id in str(_args.desktop).split(",", false):
		if id == "1" or id == "true":
			continue
		var a := {}
		if _args.has("url"):
			a["url"] = _args.url
		if _args.has("path"):
			a["path"] = _args.path
		desk.open_app(id, a)
	# --dumpcams=dir : save each CCTV camera's raw picture as PNG
	if _args.has("dumpcams"):
		await get_tree().create_timer(2.0).timeout
		for i in world.cctv.cams.size():
			world.cctv.texture(i).get_image().save_png("%s/cam_%d.png" % [_args.dumpcams, i + 1])
		print("Saved CCTV frames to ", _args.dumpcams)
	# --sitback : sit back from the desk again after opening the programs (tests monitor mode)
	if _args.has("sitback"):
		await get_tree().create_timer(1.5).timeout
		world.camera.unzoom()
	# --simclick=x,y;x,y : inject real left clicks at window pixels (tests the screen mapping)
	if _args.has("simclick"):
		await get_tree().create_timer(1.5).timeout
		for pt in str(_args.simclick).split(";", false):
			var xy := pt.split(",")
			var pos := Vector2(float(xy[0]), float(xy[1]))
			var mv := InputEventMouseMotion.new()
			mv.position = pos
			mv.global_position = pos
			Input.parse_input_event(mv)
			await get_tree().create_timer(0.3).timeout
			for pressed in [true, false]:
				var b := InputEventMouseButton.new()
				b.button_index = MOUSE_BUTTON_LEFT
				b.pressed = pressed
				b.position = pos
				b.global_position = pos
				Input.parse_input_event(b)
				await get_tree().create_timer(0.15).timeout
			await get_tree().create_timer(0.4).timeout


## --audiotest: worst case for loudness checks. Full storm, heavy rain, and every
## loud one-shot firing repeatedly (overhead lightning, light flickers, lamp sputter, clicks).
func _audio_stress_test() -> void:
	Weather.set_profile("storm", 0.0)
	Weather.force(1.0, 1.0, 0.6, 0.0)
	Weather.wetness = 1.0
	var t := 0
	while is_inside_tree():
		await get_tree().create_timer(1.0).timeout
		t += 1
		if t % 7 == 2:
			Weather.strike_lightning(1.0, 0.0)  # directly overhead: loudest thunder
		if t % 9 == 4:
			world.booth.force_flicker()
		if t % 11 == 6:
			world.lot.lamp._sputter = 2.0
			world.lot.lamp.sputtered.emit()
		if t % 3 == 0:
			world.ambience.play_ui("mouse_click", -8.0)


func _strip_visuals() -> void:
	var env: Environment = world.environment
	env.volumetric_fog_enabled = false
	env.ssr_enabled = false
	env.ssao_enabled = false
	env.glow_enabled = false
	for l in world.find_children("*", "Light3D", true, false):
		(l as Light3D).shadow_enabled = false
	for p in world.find_children("*", "GPUParticles3D", true, false):
		(p as GPUParticles3D).visible = false


## --perflog[=seconds]: print memory and object counts every few seconds (leak hunting).
func _perf_log() -> void:
	var every := float(_args.perflog) if _args.has("perflog") and str(_args.perflog).is_valid_float() else 15.0
	var t := 0.0
	while is_inside_tree():
		await get_tree().create_timer(every).timeout
		t += every
		if _args.has("strikes"):
			Weather.strike_lightning(1.0, 0.1)
		print("PERF t=%4ds desk=%s zoom=%s rain=%.2f vram=%6.1fMB tex=%6.1fMB buf=%6.1fMB objs=%d nodes=%d res=%d static=%6.1fMB fps=%d" % [
			int(t), world.props.desktop.is_on(), world.camera.state == world.camera.State.ZOOMED, Weather.rain,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Engine.get_frames_per_second()])
		_audio_log()


## What's making a noise right now: every playing stream and how many of it, and each bus's level.
## (Sounds that pile up, or one-shots that never end, show up here as a count that only grows.)
func _audio_log() -> void:
	var playing := {}
	var idle := 0
	for p in get_tree().root.find_children("*", "", true, false):
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D:
			if p.playing and p.stream:
				var n: String = p.stream.resource_path.get_file().get_basename()
				if n == "":   # made on the spot (a voice): say whose it is
					n = "(%s)" % p.get_path().get_concatenated_names().right(40)
				playing[n] = int(playing.get(n, 0)) + 1
			else:
				idle += 1
	var buses := ""
	for i in AudioServer.bus_count:
		buses += " %s=%.0f" % [AudioServer.get_bus_name(i), AudioServer.get_bus_peak_volume_left_db(i, 0)]
	print("AUDIO playing=%s idle_players=%d peaks(dB)%s" % [playing, idle, buses])


func _journal_test() -> void:
	var j = story.journal
	for id in ["boot", "took", "hack_installed", "risk", "nitestop", "police"]:
		j.mark(id)
	var arr: Array = story.ARRIVALS
	for p in arr:
		if p.name in ["Sandra Pike", "Michael Adeyemi", "Kevin Platt", "Dr Helen Marsh", "Janet Lowe", "Tom Baxter", "R. Kessler"]:
			j.met(p)
	j.learn("Kevin Platt: dog = Biscuit")
	j.learn("Michael Adeyemi: guitar in his boot (gig tomorrow)")
	j.learn("Sandra: grey car in Row C every night, nobody gets out")
	j.learn("Dr Marsh: husband's camera bag in her boot")
	j.took("Michael Adeyemi", "Guitar")
	j.took("Dr Helen Marsh", "Camera bag")
	j._poll()
	j.state.pinned = "hack"
	j.state.ready["hack"] = 2
	j.state.nudge["hack"] = {"step": "hack:1", "level": 1 if _args.has("jnudge") else 0}
	j._changed()
	if _args.has("jpinned"):
		j.state.pinned = ""
		j._changed()
	var at := float(_args.get("journal_at", 1.0))
	get_tree().create_timer(at).timeout.connect(func():
		story.journal_ui.open()
		var tabs: Array = story.journal_ui.TABS
		var want := str(_args.journal)
		if tabs.has(want):
			get_tree().create_timer(2.0).timeout.connect(func():
				story.journal_ui.turn_to(tabs.find(want))
				if _args.has("jsel"):
					story.journal_ui.selected[want] = str(_args.jsel).replace("_", " ")
					get_tree().create_timer(0.5).timeout.connect(func(): story.journal_ui._fill())))
	if _args.has("jclose"):
		get_tree().create_timer(at + float(_args.jclose)).timeout.connect(func(): story.journal_ui.close())


## Another guard (P2's look) standing in front of the camera with the journal up, flicking pages.
func _read_test() -> void:
	var PM = load("res://scripts/world/player_model.gd")
	var g: Node3D = PM.build(int(_args.get("readguard", 1)), true)
	world.add_child(g)
	var cam: Camera3D = world.camera
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var at := cam.global_position + fwd * float(_args.get("readdist", 1.6))
	g.global_position = Vector3(at.x, cam.global_position.y - 1.62, at.z) + cam.global_transform.basis.x * float(_args.get("readside", 0.0))
	g.look_at(Vector3(cam.global_position.x, g.global_position.y, cam.global_position.z), Vector3.UP, true)
	g.rotate_y(deg_to_rad(float(_args.get("readturn", 20.0))))
	var t := [0.0]
	var on := [false]
	var start := float(_args.get("read_at", 0.5))
	get_tree().process_frame.connect(func():
		t[0] += get_process_delta_time()
		var reading: bool = t[0] > start
		if reading or on[0]:
			PM.set_reading(g, reading, t[0] - start)
			on[0] = reading)



## --walktest[ --walk_wait=S]: get up, wait, then walk into each booth wall in turn and print the position.
func _walk_test() -> void:
	await story.roam.get_up()
	var cam = world.camera
	await get_tree().create_timer(float(_args.get("walk_wait", 0.0))).timeout
	print("WALKTEST start ", cam.position)
	for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		cam.auto_walk = d
		for k in 4:
			await get_tree().create_timer(0.5).timeout
			print("WALKTEST ", d, " ", cam.position)
	cam.auto_walk = Vector2.ZERO
