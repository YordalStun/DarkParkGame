extends Node
## A co-op guest that plays the night through the same clicks a player makes (testing only):
## it answers the phone, opens the side window, takes each ID card, decides, logs the plate, raises the
## barrier, answers dialog, and dials the hospital. Every one of those goes to the host as a request.
## The host runs `--autoplay=coop_host --host` (it only clocks out), so if the night finishes with the
## right results, the requests and the mirroring both work.
##
##   godot --headless --path . -- --autoplay=coop_host --host=2 --speed=8
##   godot --headless --path . -- --autoplay --join=127.0.0.1 --speed=8
## It prints "GUEST ..." lines and "GUEST RESULT: PASS" once the host's report arrives.

var story
var world
var hud
var inspect
var _done := {}
var _finished := false
var _seen := {}       ## what the guest saw happen (for the result line)


func setup(p_story, p_world, p_hud, p_inspect) -> void:
	story = p_story
	world = p_world
	hud = p_hud
	inspect = p_inspect
	print("GUEST bot start: id=%d label=%s" % [Net.my_id(), Net.label(Net.my_id())])
	Net.event.connect(func(n, _a): _seen[n] = int(_seen.get(n, 0)) + 1)


func _once(key: String) -> bool:
	if _done.has(key):
		return false
	_done[key] = true
	return true


func _process(_delta: float) -> void:
	if _finished or not story.started:
		return
	hud.skip_line()
	if story._phone_ringing and _once("phone%d" % int(_seen.get("ring", 0))):
		print("GUEST %s: answering the phone" % NightClock.time_text())
		world.props.phone_interact.activated.emit()
	if hud._choice_open and hud._choice_can_answer and _once("choice%d" % int(_seen.get("choices", 0))):
		var pick := 1 if hud._choice_count > 1 else 0
		print("GUEST %s: dialog choice %d" % [NightClock.time_text(), pick + 1])
		hud.choice_picked.emit(pick)
	if _once("walkie"):      # the first quiet moment: call in on the radio
		story.walkie.toggle()
		story.walkie.pick(2)
	var car = story.current
	if car != null and is_instance_valid(car) and car.state == "waiting":
		_serve(car)
	elif world.booth.side_is_open and _once("shut%d" % int(_seen.get("car_new", 0))):
		world.booth.side_pane_interact.activated.emit()
	if story.hack != null:
		_hack()
	if story.roam != null:
		_roam()
	for c in story.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("end_screen.gd"):
			_finish()


func _serve(car) -> void:
	var p: Dictionary = car.person
	var key: String = str(car.name)
	if not world.booth.side_is_open and _once(key + "open"):
		print("GUEST %s: opening the window for %s" % [NightClock.time_text(), p.name])
		world.booth.side_pane_interact.activated.emit()
	if inspect.is_open and inspect.mode == "id":
		if _once(key + "decide"):
			print("GUEST %s: %s -> %s" % [NightClock.time_text(), p.name, "let in" if p.admit else "refuse"])
			inspect.close("ok" if p.admit else "refuse")
		return
	if inspect.is_open:
		return
	if car.card_out and not car.card_with_guard and car.card_interact.enabled and not _done.has(key + "decide") and _once(key + "card"):
		print("GUEST %s: taking %s's card" % [NightClock.time_text(), p.name])
		car.card_interact.activated.emit()
		return
	if _done.has(key + "decide") and p.admit and not car.card_with_guard and _once(key + "raise"):
		story.log_entry(p.reg, p.name)
		world.booth.raise_button.activated.emit()


## Starts on its feet (the host has the chair): walk out, come back, and ask for the chair (refused).
var _step := ""
var _t0 := 0
func _roam() -> void:
	var r = story.roam
	var cam = world.camera
	var now := Time.get_ticks_msec()
	match _step:
		"":
			if r.standing() and not r.in_chair and int(_seen.get("car_new", 0)) >= 1 and story.current == null:
				print("GUEST %s: standing at my spot (%.2f, %.2f), chair=%s; going outside" % [NightClock.time_text(), cam.position.x, cam.position.z, Net.label(story.chair_owner)])
				_step = "out"
				r._on_door()
		"out":
			if r.outside and r.standing():
				_step = "walk"
				_t0 = now
				cam.auto_walk = Vector2(0, -1)
		"walk":
			if now - _t0 > 1500:
				cam.auto_walk = Vector2.ZERO
				print("GUEST %s: outside at (%.2f, %.2f); back in" % [NightClock.time_text(), cam.position.x, cam.position.z])
				_step = "in"
				r._on_door()
		"in":
			if not r.outside and r.standing():
				print("GUEST %s: asking for the chair" % NightClock.time_text())
				_step = "sit"
				_t0 = now
				r.sit_down()
		"sit":
			if now - _t0 > 1500:
				print("GUEST %s: chair owner=%s in_chair=%s state=%d" % [NightClock.time_text(), Net.label(story.chair_owner), r.in_chair, cam.state])
				_seen["chair_refused"] = 0 if r.in_chair else 1
				_step = "done"


func _hack() -> void:
	var h = story.hack
	for j in story.back_room.state.jobs:   # the back room, over the network
		if j.status == "open" and j.mood == "steady" and j.thread.is_empty() and _once("haggle"):
			print("GUEST %s: asking %s for more than %d" % [NightClock.time_text(), j.from, j.offer])
			story.back_room.act("more", [j.id], story.local_player_id, "booth")
		elif j.thread.size() == 2 and _once("haggled"):
			print("GUEST %s: %s says \"%s\"" % [NightClock.time_text(), j.from, j.thread[1][1]])
	if "lowe" in h.state.downloaded:       # and send it to somebody (whoever's asking: the wrong person will do)
		_send_lowe()
	if h.state.dead:
		return
	if not h.installed:
		if _once("hinstall"):
			print("GUEST %s: installing MediCare Remote" % NightClock.time_text())
			h.install(story.local_player_id)
		return
	if not h.state.connected and _once("hconnect"):
		print("GUEST %s: dialling the hospital" % NightClock.time_text())
		h.connect_to(h.GATEWAY_IP, story.local_player_id)
	elif h.state.connected and not h.state.logged_in and _once("hlogin"):
		print("GUEST %s: logging in" % NightClock.time_text())
		h.login(h.USER_ID, h.PASSWORD, story.local_player_id)
	elif h.state.logged_in and not ("lowe" in h.state.results) and _once("hfind"):
		print("GUEST %s: looking up Lowe" % NightClock.time_text())
		h.search("lowe", story.local_player_id)
	elif "lowe" in h.state.results and h.state.open != "lowe" and _once("hopen"):
		h.open_record("lowe", story.local_player_id)
	elif h.state.open == "lowe" and h.state.downloading == "" and not ("lowe" in h.state.downloaded) and _once("hdl"):
		print("GUEST %s: downloading Lowe's file" % NightClock.time_text())
		h.start_download("lowe", story.local_player_id)
	elif not (h.state.keith as Dictionary).is_empty() and _once("hkeith"):
		h.answer_keith(0, story.local_player_id)


func _send_lowe() -> void:
	var br = story.back_room
	var os = story.world.props.desktop
	if _once("pc_on"):
		os.power_on(true)
		story._pc_use(true)
	if not bool(br.state.power.booth) or br.state.files.booth.get("lowe", "") != "disk":
		return
	for j in br.state.jobs:
		if j.status == "open" and j.id != "plant" and float(j.busy) <= 0.0 and _once("send"):
			print("GUEST %s: sending Lowe's file to %s" % [NightClock.time_text(), j.from])
			_sent_to = j.id
			br.act("send", [j.id, "lowe"], story.local_player_id, "booth")
	if float(br.state.uploads.booth.get("p", 0.0)) > 0.5 and not _halfway:
		_halfway = true
		print("GUEST %s: half of it's gone" % NightClock.time_text())
	if _sent_to != "" and br.job(_sent_to).sending == "" and _halfway and _once("sent"):
		print("GUEST %s: they've got it: \"%s\"" % [NightClock.time_text(), br.job(_sent_to).thread[-1][1]])


var _sent_to := ""
var _halfway := false


func _finish() -> void:
	_finished = true
	var files: Array = story.world.props.desktop.vfs.list("C:\\DOWNLOADS") if story.world.props.desktop.vfs.has_method("list") else []
	print("GUEST radio heard: %s" % str(story.walkie.heard))
	print("GUEST notepad: %s" % str((story.notes as String).split("\n", false)))
	print("GUEST newsletter on the desk: %s" % world.props.newsletter.visible)
	print("GUEST RESULT: PASS report received; entries=%d risk=%d hack_logged_in=%s downloaded=%s files=%s events=%s" % [
		story.entries.size(), story.risk, story.hack.state.logged_in if story.hack else false,
		str(story.hack.state.downloaded) if story.hack else "[]", str(files), str(_seen)])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(0)
