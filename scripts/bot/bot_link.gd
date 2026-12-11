class_name BotLink
extends Node
## Test link: lets the Dark Park test agent (the darkpark-testbot repo) watch and drive this copy of
## the game. Only exists when the game is started with --botlink=PORT; normal players never have it.
##
##   DarkPark.exe -- --botlink=8765 --botid=2 --bottoken=abc [--autoplay ...]
##
## It connects to ws://127.0.0.1:PORT/game and then:
##   * sends the game's state twice a second (night, clock, coins, objectives, subtitles, dialog options,
##     what's in reach, on-screen buttons, the PC's windows...) and a perf line once a second,
##   * sends JPEG frames of the window (and of the PC screen while leaned in) when the agent asks,
##   * takes raw mouse/keyboard from a person taking over in the dashboard,
##   * takes high-level actions from the AI ("use the phone", "walk to the payphone", "pick option 2")
##     and does them through the same clicks and keys a player uses, then answers with what happened,
##   * can pause the autoplay bot, hold the world still while the AI thinks, and change the speed.
## When the autoplay bot gets stuck it reports it here instead of quitting, so a person can take over.

static var instance: BotLink

const STATE_EVERY := 0.5        ## real seconds between state messages
const PERF_EVERY := 1.0
const REACH := 4.0              ## the camera's use distance (desk_camera.gd casts 4 m)
const NEAR := 25.0              ## things further away than this are left out of the state
const ALLOWED_KEYS := {          ## keys the AI may press (the agent's takeover may press anything)
	"E": KEY_E, "G": KEY_G, "J": KEY_J, "N": KEY_N, "ESCAPE": KEY_ESCAPE, "SPACE": KEY_SPACE,
	"ENTER": KEY_ENTER, "1": KEY_1, "2": KEY_2, "3": KEY_3, "4": KEY_4, "BACKSPACE": KEY_BACKSPACE,
	"TAB": KEY_TAB, "UP": KEY_UP, "DOWN": KEY_DOWN, "LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT,
}

var main: Node
var port := 0
var bot_id := "1"
var token := ""
var ws := WebSocketPeer.new()
var _connected := false
var _retry := 0.0
var _state_t := 0.0
var _perf_t := 0.0
var _frame_t := 0.0
var frame_fps := 0.0
var frame_width := 640
var frame_quality := 0.6
var bot_paused := false
var fps_cap := 20               ## the game runs no faster than this under the testbot (0 = no cap; benchmarks lift it)
var _held := false              ## we paused the tree (AI thinking)
var _busy := false              ## an action is running
var _ids := {}                  ## Interactable -> short id ("i12")
var _by_id := {}
var _next_id := 1
var _frame_times: PackedFloat32Array = []
var _bench := false
var _bench_times: PackedFloat32Array = []
var _stuck_reported := ""
var _events: Array = []         ## things that happened since the last state (subtitles, notices...)
var _last_sub := ""
var _last_prompt := ""
var _last_note_id := 0
var _action_notes: Array = []   ## notices the game showed while the current action ran
var _aim_blocker := ""           ## what the pointer landed on instead, last time aiming failed
var _logger = null              ## bot_logger.gd (Godot 4.5+): every log line and error goes to the agent


func setup(p_main: Node, args: Dictionary) -> void:
	main = p_main
	instance = self
	name = "BotLink"
	process_mode = Node.PROCESS_MODE_ALWAYS
	port = int(args.get("botlink", "0"))
	bot_id = str(args.get("botid", "1"))
	token = str(args.get("bottoken", ""))
	fps_cap = int(args.get("botfps", "20"))
	if args.has("botseed"):
		seed(int(args.botseed))
	if ClassDB.class_exists("Logger") and OS.has_method("add_logger"):
		_logger = load("res://scripts/bot/bot_logger.gd").new()
		OS.add_logger(_logger)
	ws.outbound_buffer_size = 8 * 1024 * 1024
	ws.inbound_buffer_size = 1024 * 1024
	_connect()


func _connect() -> void:
	var url := "ws://127.0.0.1:%d/game?inst=%s&token=%s" % [port, bot_id.uri_encode(), token.uri_encode()]
	var err := ws.connect_to_url(url)
	if err != OK:
		_retry = 2.0


func _exit_tree() -> void:
	if instance == self:
		instance = null
	if _logger != null:
		_flush_log()
		OS.remove_logger(_logger)
	ws.close()


# ------------------------------------------------------------------ the loop
func _process(delta: float) -> void:
	# Uncapped for benchmarks, and for fast-forwarded runs (autoplay at speed 30 needs the frames).
	var want := 0 if _bench or Engine.time_scale > 1.5 else fps_cap
	if Engine.max_fps != want:   # the game's own settings set it too: keep ours
		Engine.max_fps = want
	var real := delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale > 0.0 else delta
	_frame_times.append(real)
	if _frame_times.size() > 240:
		_frame_times = _frame_times.slice(_frame_times.size() - 240)
	if _bench:
		_bench_times.append(real)
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED:
		_connected = false
		_retry -= real
		if _retry <= 0.0:
			_retry = 2.0
			_connect()
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if not _connected:
		_connected = true
		_send({"t": "hello", "inst": bot_id, "version": ProjectSettings.get_setting("application/config/version", "?"),
			"build": _build(), "pid": OS.get_process_id(), "args": OS.get_cmdline_user_args(),
			"headless": DisplayServer.get_name() == "headless"})
	while ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet()
		if ws.was_string_packet():
			var msg = JSON.parse_string(pkt.get_string_from_utf8())
			if msg is Dictionary:
				_on_command(msg)
	_state_t -= real
	if _state_t <= 0.0:
		_state_t = STATE_EVERY
		_send(state())
	_perf_t -= real
	if _perf_t <= 0.0:
		_perf_t = PERF_EVERY
		_send(perf())
	if frame_fps > 0.0:
		_frame_t -= real
		if _frame_t <= 0.0:
			_frame_t = 1.0 / frame_fps
			_send_frame()
	_watch_text()
	_flush_log()


func _flush_log() -> void:
	if _logger == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var lines: Array = _logger.take()
	if not lines.is_empty():
		_send({"t": "log", "lines": lines})


func _build() -> String:
	var bi = load("res://scripts/build_info.gd")
	if bi != null and "BUILD" in bi:
		return str(bi.BUILD)
	return "dev"


func _send(d: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(d))


## Subtitles and HUD notices go into the event list as they change, so the AI sees lines it would
## otherwise miss between two state messages.
func _watch_text() -> void:
	var hud = _hud()
	if hud == null:
		return
	var sub := _subtitle()
	if sub != "" and sub != _last_sub:
		_push_event("line", sub)
	_last_sub = sub
	var p := str(hud._prompt.text) if hud.get("_prompt") != null else ""
	_last_prompt = p
	# Notices at the top of the screen ("Your shift isn't over yet.", "Locked. You'd need a boot wedge").
	var nid: int = hud.get("_note_id") if hud.get("_note_id") != null else 0
	if nid != _last_note_id:
		_last_note_id = nid
		var t := str(hud._note.text) if hud.get("_note") != null else ""
		if t != "":
			_push_event("notice", t)
			if _busy:
				_action_notes.append(t)


func _push_event(kind: String, text: String) -> void:
	_events.append({"k": kind, "text": text, "clock": _clock()})
	if _events.size() > 40:
		_events.pop_front()


# ------------------------------------------------------------------ references
func _hud():
	return main.get("hud") if main != null else null


func _story():
	return main.get("story") if main != null else null


func _world():
	return main.get("world") if main != null else null


func _cam():
	var w = _world()
	return w.camera if w != null and w.get("camera") != null else null


func _loaded() -> bool:
	return main != null and bool(main.get("_loaded"))


func _clock() -> String:
	return NightClock.time_text() if NightClock.has_method("time_text") else ""


func _autoplay() -> Node:
	if main == null:
		return null
	var n := main.get_node_or_null("Autoplay")
	return n if n != null else main.get_node_or_null("CoopBot")


# ------------------------------------------------------------------ state
func state() -> Dictionary:
	var d := {"t": "state", "inst": bot_id, "scene": "loading", "busy": _busy, "held": _held,
		"bot_paused": bot_paused, "speed": Engine.time_scale, "stuck": _stuck_reported}
	if not _loaded():
		d.scene = "title" if main != null and main.get_node_or_null("TitleScreen") != null else "loading"
		for c in (main.get_children() if main != null else []):
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("title_screen.gd"):
				d.scene = "title"
		d.buttons = _buttons()
		return d
	var story = _story()
	var hud = _hud()
	var cam = _cam()
	d.scene = "game"
	d.night = story.night
	d.clock = _clock()
	d.shift_over = NightClock.shift_over
	d.coins = hud.money
	d.risk = story.risk
	d.paused = hud.paused
	d.flags = story.flags.keys()
	d.carrying = story.carrying
	d.objectives = hud._objectives.map(func(o): return {"id": o.id, "text": _plain(str(o.text)), "done": o.done})
	d.subtitle = _subtitle()
	d.screen_text = _screen_text(d.subtitle)
	d.waiting_click = hud.waiting_click
	d.prompt = str(hud._prompt.text)
	d.choices = _choices()
	d.phone_ringing = story._phone_ringing and not story._phone_answered
	d.on_call = story._in_call and story._phone_answered   ## answered: the caller is talking
	var car = story.current
	d.car_at_window = car.state if car != null and is_instance_valid(car) else ""
	## How each visitor went, for the testbot's points (not shown to the AI as a hint)
	d.cars = story.results.map(func(r): return {"name": str(r.name), "decided": str(r.decided), "checked": bool(r.checked),
		"right": str(r.decided) != "" and (str(r.decided) == "admitted") == bool(r.admit)})
	d.logged = story.entries.map(func(e): return str(e.get("reg", "")))
	d.inspect = {"open": main.inspect.is_open, "mode": str(main.inspect.mode), "text": _inspect_text()}
	var states := ["seated", "moving", "zoomed", "walking"]
	d.view = states[cam.state] if cam.state < states.size() else str(cam.state)
	d.focus = cam.focus.prompt if cam.focus != null else ""
	d.overlay_open = cam.blocked   ## notepad, journal, an ID card or a menu is in front of the view
	d.hovered = cam.hovered.prompt if cam.hovered != null else ""
	d.outside = cam.outside
	d.pos = [snappedf(cam.global_position.x, 0.01), snappedf(cam.global_position.z, 0.01)]
	d.yaw = snappedf(rad_to_deg(cam.rotation.y), 0.1)
	d.can_roam = story.roam != null
	d.in_chair = story.roam.in_chair if story.roam != null else true
	d.things = _things()
	d.buttons = _buttons()
	d.pc = _pc_state()
	d.net = {"active": Net.active(), "host": Net.is_host(), "id": Net.my_id() if Net.active() else 1,
		"players": Net.ids() if Net.active() else [1]}
	d.events = _events.duplicate()
	_events.clear()
	return d


func perf() -> Dictionary:
	var ft := _frame_times
	var avg := 0.0
	var worst := 0.0
	for f in ft:
		avg += f
		worst = maxf(worst, f)
	avg = avg / maxf(1.0, ft.size())
	return {"t": "perf", "fps": Engine.get_frames_per_second(), "frame_ms": snappedf(avg * 1000.0, 0.01),
		"worst_ms": snappedf(worst * 1000.0, 0.01),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"clock": _clock() if _loaded() else "", "speed": Engine.time_scale}


func _plain(t: String) -> String:
	var re := RegEx.create_from_string("\\[[^\\]]*\\]")
	return re.sub(t, "", true).strip_edges()


func _subtitle() -> String:
	var hud = _hud()
	if hud == null or hud.get("_sub_box") == null or not hud._sub_box.visible:
		return ""
	return _plain(str(hud._sub.text)).replace("click to continue", "").strip_edges()


## The ID card, tonight's list and the number plate are painted, not labels: write out what they show.
func _inspect_text() -> Array:
	var ins = main.inspect
	var out: Array = []
	if ins == null or not ins.is_open:
		return out
	if ins._plate != null and ins._plate.visible:
		var reg: String = ins._id_car if str(ins.mode) == "id" else ins._reg
		if reg != "":
			out.append("NUMBER PLATE of the car: " + reg)
	if ins._card != null and ins._card.visible:
		var p: Dictionary = ins._person
		var looks: Array = [("long" if p.get("hair_style", "short") == "long" else "short") + " hair"]
		if p.get("glasses", false):
			looks.append("glasses")
		if p.get("moustache", false):
			looks.append("moustache")
		out.append("ID CARD: %s, STAFF IDENTITY CARD\n  NAME: %s\n  POSITION: %s\n  DEPARTMENT: %s\n  STAFF No.: %s\n  EXPIRES: %s\n  Photo: %s%s" % [
			p.get("org", "ASHFORD GENERAL HOSPITAL"), p.get("name", ""), p.get("role", ""), p.get("dept", ""),
			p.get("staff_no", ""), p.get("expires", ""), ", ".join(looks),
			"\n  The card is water-stained." if p.get("stained", false) else ""])
	if ins._list != null and ins._list.visible:
		var rows: Array = ["TONIGHT'S LIST: NIGHT STAFF - CAR PARK C, " + str(ins._date_text)]
		for e in ins._staff_list:
			rows.append("  %s  %s  (%s)%s" % [e.name, e.staff_no, e.dept, ("  CAR: " + e.reg) if e.has("reg") else ""])
		rows.append("  Cards must be in date. No list, no entry. - D.W.")
		out.append("\n".join(rows))
	return out


## Every bit of 2D text a player can read right now (hints, tips, ID cards, logbook pages, the end-of-night
## card...), so the AI isn't left guessing. The 3D world and the PC screen are covered elsewhere.
func _screen_text(subtitle: String) -> Array:
	var out: Array = []
	var seen := {}
	var skip: Array = []
	var hud = _hud()
	if hud != null and hud.get("_pages") != null and hud._pages.has("TESTING"):
		skip.append(hud._pages["TESTING"])
	if hud != null:
		for k in ["_sub_box", "_obj_box", "_status_label", "_note", "_prompt"]:   # sent separately
			if hud.get(k) != null:
				skip.append(hud.get(k))
	var total := 0
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n in skip or n is SubViewport or n is SubViewportContainer or n is Node3D or n is BaseButton:
			continue
		if n is CanvasItem and not n.visible:
			continue
		if (n is Label or n is RichTextLabel) and n.is_visible_in_tree() and _alpha(n) > 0.15:
			var t := _plain(str(n.text)).replace("\n\n", "\n").strip_edges()
			if t != "" and not seen.has(t) and t != subtitle and not subtitle.begins_with(t):
				seen[t] = true
				t = t.left(700)
				total += t.length()
				out.append(t)
				if total > 3000:
					break
		var kids := n.get_children()
		kids.reverse()
		for ch in kids:
			stack.append(ch)
	return out


func _alpha(n: Node) -> float:
	var a := 1.0
	var c: Node = n
	while c != null and c is CanvasItem:
		a *= c.modulate.a * c.self_modulate.a
		c = c.get_parent()
	return a


func _choices() -> Dictionary:
	var hud = _hud()
	if not hud._choice_open:
		return {"open": false}
	var opts := []
	for b in hud._choice_rows:
		if is_instance_valid(b) and b.visible:
			opts.append(_plain(str(b.text)))
	return {"open": true, "can_answer": hud._choice_can_answer, "head": _plain(str(hud._choice_head.text)),
		"options": opts}


## Every Interactable that's switched on and near enough, with a short id the AI can name.
func _things() -> Array:
	var cam = _cam()
	var out := []
	var vp: Viewport = cam.get_viewport()
	var size := Vector2(vp.size)
	for it in _all_interactables():
		if not it.enabled or not it.is_visible_in_tree():
			continue
		var p := _aim_point(it)
		var dist: float = cam.global_position.distance_to(p)
		if dist > NEAR:
			continue
		var e := {"id": _id_of(it), "name": it.prompt if it.prompt != "" else str(it.name), "dist": snappedf(dist, 0.1)}
		if it.requires_focus != null:
			e.needs = it.requires_focus.prompt
		if cam.outside and not it.outdoor:
			e.inside_only = true
		if not cam.is_position_behind(p):
			var s: Vector2 = cam.unproject_position(p)
			if s.x >= 0 and s.y >= 0 and s.x < size.x and s.y < size.y:
				e.screen = [snappedf(s.x / size.x, 0.01), snappedf(s.y / size.y, 0.01)]
		out.append(e)
	out.sort_custom(func(a, b): return a.dist < b.dist)
	return out.slice(0, 30)


func _all_interactables() -> Array:
	var out := []
	var w = _world()
	if w == null:
		return out
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Interactable:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func _id_of(it: Node) -> String:
	if not _ids.has(it):
		var id := "i%d" % _next_id
		_next_id += 1
		_ids[it] = id
		_by_id[id] = it
	return _ids[it]


func _thing(id: String) -> Interactable:
	var it = _by_id.get(id)
	return it if it != null and is_instance_valid(it) else null


## The middle of its first hit box (what the camera's ray has to hit).
func _aim_point(it: Node3D) -> Vector3:
	for c in it.get_children():
		if c is CollisionShape3D:
			return c.global_position
	return it.global_position


## Buttons on screen (menus, the end-of-night report, dialog options, pop-ups). The testing menu and
## QUIT are left out: the AI should play the game, not use the cheats or close it.
func _buttons() -> Array:
	var out := []
	if main == null:
		return out
	var skip: Array = []
	var hud = _hud()
	if hud != null and hud.get("_pages") != null and hud._pages.has("TESTING"):
		skip.append(hud._pages["TESTING"])
		if hud._tab_btns.has("TESTING"):
			skip.append(hud._tab_btns["TESTING"])
	var root_size := Vector2(get_tree().root.size)
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n in skip or n is SubViewport or n is SubViewportContainer:
			continue
		if n is BaseButton and n.is_visible_in_tree() and not n.disabled:
			var r: Rect2 = n.get_global_rect()
			var text := _plain(str(n.get("text"))) if n.get("text") != null else ""
			if text == "" and n.get("tooltip_text") != null:
				text = str(n.tooltip_text)
			if "QUIT" in text.to_upper() or r.size.x <= 1.0:
				continue
			var c := r.get_center()
			if c.x < 0 or c.y < 0 or c.x > root_size.x or c.y > root_size.y:
				continue
			out.append({"id": "b%d" % n.get_instance_id(), "text": text,
				"at": [snappedf(c.x / root_size.x, 0.01), snappedf(c.y / root_size.y, 0.01)]})
		for ch in n.get_children():
			stack.append(ch)
	return out.slice(0, 40)


func _pc() -> Node:
	if main == null or not main.has_method("_pc"):
		return null
	return main._pc()


func _pc_state() -> Dictionary:
	var pc = _pc()
	if pc == null:
		return {}
	var desk = pc.desktop
	var d := {"state": str(desk.state), "leaned_in": main._at_crt()}
	if not desk.is_on() or not main._at_crt():
		return d
	var wins := []
	for w in desk.windows:
		if is_instance_valid(w) and w.visible and not w.minimized:
			var r: Rect2 = w.get_global_rect()
			wins.append({"title": str(w.title), "active": w.active, "rect": [int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)]})
	for w in (desk.dialog_layer.get_children() if desk.dialog_layer != null else []):
		if w is Control and w.visible and w.get("title") != null:
			var r: Rect2 = w.get_global_rect()
			wins.append({"title": str(w.title), "active": true, "dialog": true, "rect": [int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)]})
	d.windows = wins
	var items := []
	var stack: Array = [desk.ui] if desk.ui != null else []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and not n.is_visible_in_tree():
			continue
		if n is Control and n.get("caption") != null and n.get("action") != null:   # a desktop icon (double click)
			var ir: Rect2 = n.get_global_rect()
			items.append({"kind": "Icon", "text": str(n.caption), "at": [int(ir.get_center().x), int(ir.get_center().y)]})
			continue
		if n is Control and (n is BaseButton or n is LineEdit or n is TextEdit or (n is Label and n.get_parent() is Control and n.get_parent().mouse_filter == Control.MOUSE_FILTER_STOP)):
			var r: Rect2 = n.get_global_rect()
			var text := ""
			if n.get("text") != null:
				text = _plain(str(n.text)).left(40)
			if r.size.x > 1.0 and r.position.x < 640 and r.position.y < 480:
				items.append({"kind": n.get_class(), "text": text, "at": [int(r.get_center().x), int(r.get_center().y)]})
		for c in n.get_children():
			stack.append(c)
	d.items = items.slice(0, 60)
	return d


# ------------------------------------------------------------------ frames
func _send_frame() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tex := get_tree().root.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	_send_jpeg(0, img, frame_width)
	if main != null and _loaded() and main._at_crt():
		var pc = _pc()
		if pc != null and pc.desktop.is_on():
			var di: Image = pc.desktop.get_texture().get_image()
			if di != null and not di.is_empty():
				_send_jpeg(1, di, 640)


func _send_jpeg(kind: int, img: Image, width: int) -> void:
	if img.get_width() > width:
		img = img.duplicate()
		img.resize(width, int(img.get_height() * float(width) / img.get_width()), Image.INTERPOLATE_BILINEAR)
	var buf := img.save_jpg_to_buffer(frame_quality)
	var out := PackedByteArray([kind])
	out.append_array(buf)
	ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)


func _image_b64(which: String) -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var img: Image
	if which == "pc":
		var pc = _pc()
		if pc == null or not pc.desktop.is_on():
			return ""
		img = pc.desktop.get_texture().get_image()
	else:
		img = get_tree().root.get_texture().get_image()
		if img != null and img.get_width() > 960:
			img.resize(960, int(img.get_height() * 960.0 / img.get_width()), Image.INTERPOLATE_BILINEAR)
	if img == null or img.is_empty():
		return ""
	return Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.8))


# ------------------------------------------------------------------ commands from the agent
func _on_command(m: Dictionary) -> void:
	match str(m.get("cmd", "")):
		"frames":
			frame_fps = float(m.get("fps", 0))
			frame_width = int(m.get("width", 640))
			frame_quality = float(m.get("quality", 0.6))
		"bot":
			set_bot_paused(bool(m.get("paused", false)))
		"hold":
			_hold(bool(m.get("on", false)))
		"speed":
			Engine.time_scale = clampf(float(m.get("x", 1.0)), 0.05, 60.0)
		"pointer":
			if m.get("release", false):
				main.set("bot_pointer", null)
		"input":
			_takeover_input(m.get("ev", {}))
		"act":
			_run_action(m)
		"shot":
			_send({"t": "shot", "id": m.get("id", 0), "which": m.get("which", "view"), "jpg": _image_b64(str(m.get("which", "view")))})
		"bench":
			if m.get("op") == "start":
				_bench_times = []
				_bench = true
			else:
				_bench = false
				_send({"t": "bench", "id": m.get("id", 0), "frames": _bench_stats()})
		"state":
			_send(state())
		"quit":
			get_tree().quit(int(m.get("code", 0)))


func set_bot_paused(p: bool) -> void:
	bot_paused = p
	var bot := _autoplay()
	if bot != null:
		bot.process_mode = Node.PROCESS_MODE_DISABLED if p else Node.PROCESS_MODE_INHERIT
	if not p and _stuck_reported != "":
		_stuck_reported = ""
		if bot != null and bot.get("_finished") != null:
			bot._finished = false   # carry on from wherever the person left it
			bot._last_change = bot._t


func _hold(on: bool) -> void:
	if on and not get_tree().paused:
		get_tree().paused = true
		_held = true
	elif not on and _held:
		get_tree().paused = false
		_held = false


func _bench_stats() -> Dictionary:
	var t := _bench_times.duplicate()
	if t.is_empty():
		return {}
	t.sort()
	var total := 0.0
	for f in t:
		total += f
	var n := t.size()
	var low_1 := 0.0
	var k := maxi(1, n / 100)
	for i in k:
		low_1 += t[n - 1 - i]
	return {"frames": n, "seconds": snappedf(total, 0.01), "avg_fps": snappedf(n / maxf(total, 0.0001), 0.1),
		"avg_ms": snappedf(total / n * 1000.0, 0.01), "p50_ms": snappedf(t[n / 2] * 1000.0, 0.01),
		"p95_ms": snappedf(t[int(n * 0.95)] * 1000.0, 0.01), "p99_ms": snappedf(t[mini(n - 1, int(n * 0.99))] * 1000.0, 0.01),
		"low1_fps": snappedf(k / maxf(low_1, 0.0001), 0.1), "worst_ms": snappedf(t[n - 1] * 1000.0, 0.01)}


## The autoplay bot calls this instead of quitting when it gets stuck.
func report_stuck(why: String) -> void:
	_stuck_reported = why.left(2000)
	_send({"t": "stuck", "why": _stuck_reported, "clock": _clock() if _loaded() else ""})


# ------------------------------------------------------------------ takeover (raw input)
## A person in the dashboard: mouse position as 0..1 of the picture, buttons, wheel, keys, and relative
## mouse movement (pointer lock) for looking around while walking.
func _takeover_input(ev: Dictionary) -> void:
	var size := Vector2(get_tree().root.size)
	var pos := Vector2(float(ev.get("x", 0.5)) * size.x, float(ev.get("y", 0.5)) * size.y)
	match str(ev.get("type", "")):
		"move":
			_point_at_window(pos)
			var mm := InputEventMouseMotion.new()
			mm.position = pos
			mm.global_position = pos
			mm.relative = Vector2(float(ev.get("dx", 0)), float(ev.get("dy", 0)))
			Input.parse_input_event(mm)
		"rel":
			var r := InputEventMouseMotion.new()
			r.position = size * 0.5
			r.global_position = size * 0.5
			r.relative = Vector2(float(ev.get("dx", 0)), float(ev.get("dy", 0)))
			Input.parse_input_event(r)
		"button":
			_point_at_window(pos)
			_mouse_button(pos, int(ev.get("button", 1)), bool(ev.get("down", true)))
		"wheel":
			var up := float(ev.get("dy", 0)) < 0.0
			_mouse_button(pos, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, true)
			_mouse_button(pos, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, false)
		"key":
			var code := _keycode(str(ev.get("key", "")), str(ev.get("code", "")))
			if code != KEY_NONE:
				_key(code, bool(ev.get("down", true)), str(ev.get("text", "")))


func _keycode(key: String, code: String) -> int:
	# Browser KeyboardEvent.code first ("KeyW", "Digit1", "Space"), then .key ("w", "Escape").
	if code.begins_with("Key") and code.length() == 4:
		return OS.find_keycode_from_string(code.substr(3))
	if code.begins_with("Digit"):
		return OS.find_keycode_from_string(code.substr(5))
	var names := {"Space": KEY_SPACE, "Enter": KEY_ENTER, "Escape": KEY_ESCAPE, "Backspace": KEY_BACKSPACE,
		"Tab": KEY_TAB, "ArrowUp": KEY_UP, "ArrowDown": KEY_DOWN, "ArrowLeft": KEY_LEFT, "ArrowRight": KEY_RIGHT,
		"ShiftLeft": KEY_SHIFT, "ShiftRight": KEY_SHIFT, "ControlLeft": KEY_CTRL, "ControlRight": KEY_CTRL,
		"Delete": KEY_DELETE, "Period": KEY_PERIOD, "Comma": KEY_COMMA, "Minus": KEY_MINUS, "Slash": KEY_SLASH}
	if names.has(code):
		return names[code]
	if code.begins_with("F") and code.substr(1).is_valid_int():
		return OS.find_keycode_from_string(code)
	if key.length() == 1:
		return OS.find_keycode_from_string(key.to_upper())
	return OS.find_keycode_from_string(key)


func _key(code: int, down: bool, text := "") -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = down
	if down and text.length() == 1:
		k.unicode = text.unicode_at(0)
	elif down and code >= KEY_A and code <= KEY_Z:
		k.unicode = code + 32   # lower case letter
	elif down and ((code >= KEY_0 and code <= KEY_9) or code == KEY_SPACE or code == KEY_PERIOD):
		k.unicode = code
	Input.parse_input_event(k)


func _mouse_button(pos: Vector2, button: int, down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.position = pos
	b.global_position = pos
	b.button_index = button
	b.pressed = down
	if button == MOUSE_BUTTON_LEFT and down:
		b.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(b)


## Seated, the game aims from the real mouse position; with the link it aims from ours instead
## (main.gd reads bot_pointer), so the test PC's own mouse never matters.
func _point_at_window(pos: Vector2) -> void:
	var size := Vector2(get_tree().root.size)
	if size.x <= 0.0:
		return
	main.set("bot_pointer", Vector2(pos.x / size.x * 2.0 - 1.0, pos.y / size.y * 2.0 - 1.0).clamp(Vector2(-1, -1), Vector2(1, 1)))


# ------------------------------------------------------------------ AI actions
## {"cmd":"act","id":7,"name":"use","args":{"id":"i3"}} -> {"t":"result","id":7,"ok":true,"msg":"..."}
func _run_action(m: Dictionary) -> void:
	var rid = m.get("id", 0)
	if _busy:
		_send({"t": "result", "id": rid, "ok": false, "msg": "still doing the last action"})
		return
	_busy = true
	var was_held := _held
	_hold(false)
	var res: Dictionary = {"ok": false, "msg": "unknown action"}
	var args: Dictionary = m.get("args", {}) if m.get("args") is Dictionary else {}
	var before := _signature()
	_action_notes.clear()
	match str(m.get("name", "")):
		"use":
			res = await _act_use(str(args.get("id", "")), str(args.get("how", "click")))
		"go_to":
			res = await _act_go_to(str(args.get("id", "")))
		"press":
			res = await _act_press(str(args.get("id", "")))
		"choose":
			res = await _act_choose(int(args.get("n", 1)))
		"key":
			res = await _act_key(str(args.get("key", "")))
		"type":
			res = await _act_type(str(args.get("text", "")))
		"look":
			res = await _act_look(str(args.get("dir", "")))
		"walk":
			res = await _act_walk(str(args.get("dir", "forward")), float(args.get("seconds", 1.5)))
		"back":
			# Right click off the computer's glass (a corner): on the glass the computer takes the click itself.
			var corner := Vector2(12, get_tree().root.size.y - 12)
			_mouse_button(corner, MOUSE_BUTTON_RIGHT, true)
			_mouse_button(corner, MOUSE_BUTTON_RIGHT, false)
			await _settle(0.8)
			res = {"ok": true, "msg": "right click (back / sit back)"}
		"continue":
			_mouse_button(Vector2(get_tree().root.size) * 0.5, MOUSE_BUTTON_LEFT, true)
			_mouse_button(Vector2(get_tree().root.size) * 0.5, MOUSE_BUTTON_LEFT, false)
			await _settle(0.5)
			res = {"ok": true, "msg": "clicked to continue"}
		"pc_click":
			res = await _act_pc_click(int(args.get("x", 0)), int(args.get("y", 0)), bool(args.get("double", false)), bool(args.get("right", false)))
		"wait":
			await _settle(clampf(float(args.get("seconds", 3.0)), 0.1, 60.0))
			res = {"ok": true, "msg": "waited"}
	var after := _signature()
	res.changed = before != after
	await get_tree().process_frame   # let _watch_text pick up a notice shown on the last frame
	var why := _why_nothing(str(m.get("name", "")), args)
	if why != "":
		res.msg = str(res.msg) + ": nothing happens (%s)" % why
	elif res.get("ok", false) and not res.changed and _action_notes.is_empty() and str(res.msg).find("(") < 0 \
			and str(m.get("name", "")) in ["use", "press", "key", "pc_click", "choose", "type"]:
		res.msg = str(res.msg) + ": but nothing happened (the game didn't react)"
	if not _action_notes.is_empty():
		res.msg = str(res.msg) + ". A notice came up: \"%s\"" % "\" / \"".join(_action_notes)
	res.t = "result"
	res.id = rid
	_busy = false
	if was_held:
		_hold(true)
	_send(res)


## When an action did nothing, the reasons the game knows about (things that come on later nights).
func _why_nothing(action: String, args: Dictionary) -> String:
	var story = _story()
	if story == null:
		return ""
	if action == "key":
		match str(args.get("key", "")).to_upper():
			"E":
				return "E only does something standing up, pointing at the door or the light switch" if _cam().state != _cam().State.WALK else ""
	return ""


## A rough fingerprint of what's going on, to tell the AI whether its action did anything.
func _signature() -> String:
	if not _loaded():
		return "loading" + str(_buttons().size())
	var cam = _cam()
	var hud = _hud()
	var story = _story()
	var jr = story.get("journal_ui")
	var journal_open: bool = jr != null and bool(jr.is_open)
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [cam.state, cam.focus, hud.money, hud._objectives.size(),
		hud._choice_open, _subtitle().left(40), str(story._phone_answered) + str(story._phone_ringing) + str(main.world.props.radio_player.is_on) + str(_pc_state().get("state", "")), main.inspect.is_open, _pc_state().get("windows", []).size(),
		journal_open, cam.blocked]


## Wait in game time, but never longer than a few real seconds (or forever at speed 0).
func _settle(seconds: float) -> void:
	var t := 0.0
	var real := 0.0
	while t < seconds and real < seconds + 5.0:
		await get_tree().process_frame
		var d := get_process_delta_time()
		t += d
		real += d / maxf(Engine.time_scale, 0.0001)


func _act_use(id: String, how: String) -> Dictionary:
	var it := _thing(id)
	if it == null:
		return {"ok": false, "msg": "no such thing (%s)" % id}
	var cam = _cam()
	if cam.state == cam.State.MOVING:
		await _settle(1.0)
	if cam.state == cam.State.WALK:
		var r := await _face(it)
		if not r.ok:
			return r
		if how == "e":
			_key(KEY_E, true)
			_key(KEY_E, false)
		else:
			_mouse_button(Vector2(get_tree().root.size) * 0.5, MOUSE_BUTTON_LEFT, true)
			_mouse_button(Vector2(get_tree().root.size) * 0.5, MOUSE_BUTTON_LEFT, false)
		await _settle(0.8)
		return {"ok": true, "msg": "used %s (%s)" % [it.prompt, "E" if how == "e" else "click"]}
	# Seated or leaned in: move the pointer onto it, check the game shows its name, click.
	if cam.blocked:
		return {"ok": false, "msg": "something is open on screen (notepad, journal, a card or a menu): close it first (ESCAPE, or its button)"}
	if it.requires_focus != null and cam.focus != it.requires_focus:
		return {"ok": false, "msg": "%s can only be used from the %s view: use %s first" % [it.prompt, it.requires_focus.prompt, it.requires_focus.prompt]}
	if cam.outside and not it.outdoor:
		return {"ok": false, "msg": "%s can only be used from inside the booth" % it.prompt}
	if cam.focus == it:
		return {"ok": false, "msg": "you're already at the %s (right click / back to sit back)" % it.prompt}
	if cam.focus != null and cam.focus.zoom_look == Vector2.ZERO and it.requires_focus != cam.focus:   # the PC holds the view still
		return {"ok": false, "msg": "you're leaned in to the %s: right click (action back) to sit back first" % cam.focus.prompt}
	if how == "e":
		return {"ok": false, "msg": "E does nothing while seated (it only works standing up, e.g. at the door). Seated, click things instead: action use"}
	_aim_blocker = ""
	var target := await _aim_seated(it)
	if target.x < -1.5:
		var why := "it's behind you or out of reach from the chair: turn to face it first (look left/right)"
		if _aim_blocker != "":
			why = "the pointer lands on %s instead" % _aim_blocker
		return {"ok": false, "msg": "can't point at %s from here: %s" % [it.prompt, why]}
	var size := Vector2(get_tree().root.size)
	var px := (target * 0.5 + Vector2(0.5, 0.5)) * size
	var ringing: bool = _story()._phone_ringing and not _story()._phone_answered
	_mouse_button(px, MOUSE_BUTTON_LEFT, true)
	_mouse_button(px, MOUSE_BUTTON_LEFT, false)
	await _settle(0.8)
	var msg := "clicked %s" % it.prompt
	if it == main.world.props.phone_interact and not ringing:
		if _story()._in_call and _story()._phone_answered:
			msg += " (you're already on this call: use continue to hear the rest)"
		elif _story()._phone_ringing and not _story()._phone_answered:
			msg += " (it wasn't ringing yet, but it has just started ringing: click it again to answer)"
		else:
			msg += " (it isn't ringing, so picking it up does nothing)"
	return {"ok": true, "msg": msg}


## Tries the middle of the hit box, then a few points round it, until the camera says it's hovered.
## Returns the pointer (-1..1) or Vector2(-9, -9).
func _aim_seated(it: Interactable) -> Vector2:
	var cam = _cam()
	var p := _aim_point(it)
	var vp_size := Vector2(cam.get_viewport().size)
	# Off to the side, above or below: push the pointer to that edge so the head turns, like a player would.
	for turn in 3:
		var on: bool = not cam.is_position_behind(p)
		var sp: Vector2 = cam.unproject_position(p) if on else Vector2(-1, -1)
		if on and sp.x >= 0.0 and sp.y >= 0.0 and sp.x < vp_size.x and sp.y < vp_size.y:
			break
		var local: Vector3 = cam.global_transform.affine_inverse() * p
		main.set("bot_pointer", Vector2(clampf(local.x * 3.0, -0.97, 0.97), clampf(-local.y * 3.0, -0.95, 0.95)))
		await _settle(1.2)
	if cam.is_position_behind(p):
		return Vector2(-9, -9)
	# Points across its hit box, middle first, until the camera reports it under the pointer.
	var tries: Array = [p]
	for c in it.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			var h: Vector3 = (c.shape as BoxShape3D).size * 0.5
			for fx in [-0.6, 0.6, 0.0]:
				for fz in [-0.6, 0.6, 0.0]:
					for fy in [0.9, 0.0]:
						tries.append(c.global_transform * Vector3(h.x * fx, h.y * fy, h.z * fz))
	var seen := ""
	for round in 2:
		for q in tries:
			if cam.is_position_behind(q):
				continue
			var s: Vector2 = cam.unproject_position(q)
			var ptr := Vector2(s.x / vp_size.x * 2.0 - 1.0, s.y / vp_size.y * 2.0 - 1.0)
			if absf(ptr.x) > 1.0 or absf(ptr.y) > 1.0:
				continue
			main.set("bot_pointer", ptr)
			for k in 3:
				await get_tree().physics_frame
			if cam.hovered == it:
				return ptr
			if cam.hovered != null:
				seen = cam.hovered.prompt
		await _settle(0.4)   # the head may still be turning: once more from where it ends up
	_aim_blocker = seen
	return Vector2(-9, -9)


## Standing: turn to it and walk up to it until it's under the crosshair.
func _face(it: Interactable) -> Dictionary:
	var r := await _act_go_to(_id_of(it))
	if not r.ok:
		return r
	var cam = _cam()
	if cam.hovered == it:
		return {"ok": true}
	return {"ok": false, "msg": "walked up to %s but couldn't get it under the crosshair (%s)" % [it.prompt, r.msg]}


func _turn_to(p: Vector3) -> void:
	var cam = _cam()
	var d: Vector3 = p - cam.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var dyaw: float = wrapf(yaw - cam._wyaw, -PI, PI)
	var dpitch: float = pitch - cam._wpitch
	# Through the same path as mouse look (0.0035 rad per pixel), in a few steps.
	for k in 6:
		cam.look(Vector2(-dyaw / 0.0035 / 6.0, -dpitch / 0.0035 / 6.0))
		await get_tree().process_frame


func _act_go_to(id: String) -> Dictionary:
	var it := _thing(id)
	if it == null:
		return {"ok": false, "msg": "no such thing (%s)" % id}
	var cam = _cam()
	if cam.state != cam.State.WALK:
		return {"ok": false, "msg": "you're sitting in the chair: you can't walk around from here"}
	var p := _aim_point(it)
	var last: Vector3 = cam.global_position
	var still := 0.0
	var t := 0.0
	var side := 1.0
	while t < 40.0:
		await _turn_to(p)
		var flat: float = Vector2(p.x - cam.global_position.x, p.z - cam.global_position.z).length()
		if cam.hovered == it:
			cam.auto_walk = Vector2.ZERO
			return {"ok": true, "msg": "at %s" % it.prompt}
		if flat < 1.0:
			break
		cam.auto_walk = Vector2(0, -1)
		await _settle(0.25)
		t += 0.25
		var moved: float = cam.global_position.distance_to(last)
		last = cam.global_position
		still = still + 0.25 if moved < 0.02 else 0.0
		if still > 0.75:
			# Blocked: side-step for a moment, then try again.
			cam.auto_walk = Vector2(side, 0)
			await _settle(0.8)
			t += 0.8
			side = -side
			still = 0.0
	cam.auto_walk = Vector2.ZERO
	await _turn_to(p)
	for k in 4:
		await get_tree().physics_frame
	if cam.hovered == it:
		return {"ok": true, "msg": "at %s" % it.prompt}
	return {"ok": false, "msg": "couldn't reach %s (got within %.1f m)" % [it.prompt, Vector2(p.x - cam.global_position.x, p.z - cam.global_position.z).length()]}


func _act_press(id: String) -> Dictionary:
	for b in _buttons():
		if b.id == id or str(b.text).to_upper() == id.to_upper():
			var size := Vector2(get_tree().root.size)
			var pos := Vector2(float(b.at[0]) * size.x, float(b.at[1]) * size.y)
			var mm := InputEventMouseMotion.new()
			mm.position = pos
			mm.global_position = pos
			Input.parse_input_event(mm)
			await get_tree().process_frame
			_mouse_button(pos, MOUSE_BUTTON_LEFT, true)
			await get_tree().process_frame
			_mouse_button(pos, MOUSE_BUTTON_LEFT, false)
			await _settle(0.6)
			return {"ok": true, "msg": "pressed %s" % b.text}
	return {"ok": false, "msg": "no button %s on screen" % id}


func _act_choose(n: int) -> Dictionary:
	var hud = _hud()
	if hud == null or not hud._choice_open:
		return {"ok": false, "msg": "no dialog options are showing"}
	if not hud._choice_can_answer:
		return {"ok": false, "msg": "someone else is answering this one"}
	if n < 1 or n > hud._choice_count:
		return {"ok": false, "msg": "pick 1-%d" % hud._choice_count}
	_key(KEY_1 + n - 1, true)
	_key(KEY_1 + n - 1, false)
	await _settle(0.6)
	return {"ok": true, "msg": "picked option %d" % n}


func _act_key(name: String) -> Dictionary:
	var k := name.to_upper()
	if not ALLOWED_KEYS.has(k):
		return {"ok": false, "msg": "key %s isn't allowed (use: %s)" % [name, ", ".join(ALLOWED_KEYS.keys())]}
	_key(ALLOWED_KEYS[k], true)
	await get_tree().process_frame
	_key(ALLOWED_KEYS[k], false)
	await _settle(1.0)
	return {"ok": true, "msg": "pressed %s" % k}


func _act_type(text: String) -> Dictionary:
	for ch in text.left(200):
		var code := KEY_SPACE if ch == " " else OS.find_keycode_from_string(ch.to_upper())
		if ch == "\n":
			code = KEY_ENTER
		if code == KEY_NONE:
			continue
		_key(code, true, ch)
		await get_tree().process_frame
		_key(code, false)
		await get_tree().process_frame
	await _settle(0.3)
	return {"ok": true, "msg": "typed %d characters" % text.length()}


func _act_look(dir: String) -> Dictionary:
	var cam = _cam()
	if cam.state == cam.State.WALK:
		var d := {"left": Vector2(-260, 0), "right": Vector2(260, 0), "up": Vector2(0, -120), "down": Vector2(0, 120),
			"behind": Vector2(900, 0)}
		if not d.has(dir):
			return {"ok": false, "msg": "look left/right/up/down/behind"}
		for k in 6:
			cam.look(d[dir] / 6.0)
			await get_tree().process_frame
		return {"ok": true, "msg": "turned %s" % dir}
	var ptr := {"left": Vector2(-0.97, 0), "right": Vector2(0.97, 0), "up": Vector2(0, -0.95), "down": Vector2(0, 0.95),
		"center": Vector2.ZERO}
	if not ptr.has(dir):
		return {"ok": false, "msg": "look left/right/up/down/center"}
	main.set("bot_pointer", ptr[dir])
	await _settle(1.2)
	return {"ok": true, "msg": "looking %s" % dir}


func _act_walk(dir: String, seconds: float) -> Dictionary:
	var cam = _cam()
	if cam.state != cam.State.WALK:
		return {"ok": false, "msg": "you're sitting in the chair: you can't walk around from here"}
	var d := {"forward": Vector2(0, -1), "back": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	if not d.has(dir):
		return {"ok": false, "msg": "walk forward/back/left/right"}
	var from: Vector3 = cam.global_position
	cam.auto_walk = d[dir]
	await _settle(clampf(seconds, 0.2, 8.0))
	cam.auto_walk = Vector2.ZERO
	return {"ok": true, "msg": "walked %s %.1f m" % [dir, from.distance_to(cam.global_position)]}


## Click on the PC screen at desktop pixels (0..640, 0..480). Only while leaned in to the PC.
func _act_pc_click(x: int, y: int, double: bool, right: bool) -> Dictionary:
	if not main._at_crt():
		return {"ok": false, "msg": "lean in to the computer first (use the computer screen)"}
	var desk = _pc().desktop
	var px := Vector2(clampi(x, 0, 639), clampi(y, 0, 479))
	var mm := InputEventMouseMotion.new()
	mm.position = px
	mm.global_position = px
	desk.push_input(mm, true)
	await get_tree().process_frame
	if not desk.is_on():
		desk.power_on()
		await _settle(1.0)
		return {"ok": true, "msg": "switched the computer on"}
	for k in (2 if double else 1):
		for down in [true, false]:
			var b := InputEventMouseButton.new()
			b.position = px
			b.global_position = px
			b.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
			b.pressed = down
			b.double_click = double and k == 1 and down
			desk.push_input(b, true)
			await get_tree().process_frame
	await _settle(0.6)
	return {"ok": true, "msg": "clicked the screen at %d,%d" % [x, y]}
