extends Control
## NightLink Remote: dial into the hospital's gateway, log in, look somebody up and download their file.
## It also shows what gives you away: the hospital's notices, how many users are on the line, Keith from I.T.
## asking questions, and the noise on the line while a call's being traced.
## Talks to the story's Hack node (world.story.hack). All actions go through it with this player's id,
## and only the player who owns the PC can act (the others see the same screen but get a message).

const W95 := preload("res://scripts/desktop/w95.gd")

var os: Node
var story
var hack
var _dial: Control
var _login: Control
const GREEN := Color(0.4, 1.0, 0.5)
var _find: Control
var _ip: LineEdit
var _user: LineEdit
var _pass: LineEdit
var _msg: Label
var _lock: Label
var _risk: Control
var _risk_lbl: Label
var _log: Label
var _query: LineEdit
var _hits: ItemList
var _hit_ids: Array = []
var _card: Label
var _get: Button
var _what: Label
var _eta: Label
var _bar_dl: Control
var _users: Label
var _banner: Label
var _line: Control
var _noise := 0.0
var _chat: Control
var _said: Label
var _said_last := ""
var _replies: Array = []


func setup(p_os: Node, _win: Control, _args: Dictionary) -> void:
	os = p_os
	story = os.world.story if os.world != null and "story" in os.world else null
	if story == null or story.get("hack") == null:
		var l := Label.new()
		l.text = "NightLink is not installed on this machine."
		l.position = Vector2(16, 16)
		add_child(l)
		return
	hack = story.hack
	_build()
	hack.changed.connect(_refresh)
	hack.message.connect(func(m: String):   # co-op guest: the host's answer
		if is_instance_valid(_msg):
			_msg.text = m)
	_refresh()


func _label(text: String, pos: Vector2, parent: Control, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	if bold:
		l.add_theme_font_override("font", W95.font("sansb"))
	parent.add_child(l)
	return l


## A slim progress bar (the theme's ProgressBar is too tall for these rows). Set value with set_meta("v", 0..1).
func _bar(pos: Vector2, size: Vector2, color: Color) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = size
	c.custom_minimum_size = size
	c.set_meta("v", 0.0)
	c.draw.connect(func():
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(1, 1, 1))
		c.draw_rect(Rect2(Vector2(1, 1), c.size - Vector2(2, 2)), Color(0.78, 0.78, 0.78))
		c.draw_rect(Rect2(Vector2(1, 1), Vector2((c.size.x - 2) * clampf(c.get_meta("v"), 0.0, 1.0), c.size.y - 2)), color)
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.35, 0.35, 0.35), false, 1.0))
	return c


func _set_bar(c: Control, v: float) -> void:
	c.set_meta("v", v)
	c.queue_redraw()


func _build() -> void:
	# ---- page 1: dial
	_dial = Control.new()
	_dial.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dial)
	_label("NightLink Remote Connect", Vector2(14, 10), _dial, true)
	_label("Dial a remote host by its IP address.", Vector2(14, 34), _dial)
	_label("Host address:", Vector2(14, 66), _dial)
	_ip = LineEdit.new()
	_ip.position = Vector2(100, 62)
	_ip.size = Vector2(150, 23)
	_ip.placeholder_text = "000.000.000.000"
	_ip.max_length = 15
	_ip.text_submitted.connect(func(_t): _on_connect())
	_dial.add_child(_ip)
	var cb: Button = os.button("Connect", Vector2(80, 25))
	cb.position = Vector2(262, 61)
	cb.pressed.connect(_on_connect)
	_dial.add_child(cb)
	_label("Modem: 2400 baud on COM2   -   Each call is logged by the phone company.", Vector2(14, 100), _dial)

	# ---- page 2: login
	_login = Control.new()
	_login.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_login)
	_label("ASHFORD GENERAL HOSPITAL", Vector2(14, 10), _login, true)
	_label("Remote clinic gateway  -  authorised staff only", Vector2(14, 30), _login)
	_label("User ID:", Vector2(14, 64), _login)
	_user = LineEdit.new()
	_user.position = Vector2(90, 60)
	_user.size = Vector2(150, 23)
	_login.add_child(_user)
	_label("Password:", Vector2(14, 92), _login)
	_pass = LineEdit.new()
	_pass.position = Vector2(90, 88)
	_pass.size = Vector2(150, 23)
	_pass.secret = true
	_pass.text_submitted.connect(func(_t): _on_login())
	_login.add_child(_pass)
	var lb: Button = os.button("Log in", Vector2(80, 25))
	lb.position = Vector2(256, 86)
	lb.pressed.connect(_on_login)
	_login.add_child(lb)
	_lock = _label("", Vector2(14, 118), _login, true)

	# ---- page 3: look somebody up
	_find = Control.new()
	_find.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_find)
	_label("Patient and staff records", Vector2(14, 8), _find, true)
	_users = _label("", Vector2(250, 8), _find)
	_users.size = Vector2(176, 16)
	_users.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_query = LineEdit.new()
	_query.position = Vector2(14, 28)
	_query.size = Vector2(230, 23)
	_query.placeholder_text = "Surname, number, plate or department"
	_query.max_length = 30
	_query.text_submitted.connect(func(_t): _on_search())
	_find.add_child(_query)
	var fb: Button = os.button("Find", Vector2(70, 24))
	fb.position = Vector2(250, 27)
	fb.pressed.connect(_on_search)
	_find.add_child(fb)
	var hb: Button = os.button("Hang up", Vector2(80, 24))
	hb.position = Vector2(346, 27)
	hb.pressed.connect(func(): hack.hang_up("HUNG UP"))
	_find.add_child(hb)
	var screen := Control.new()   # what the hospital's computer sends back: green on black
	screen.position = Vector2(14, 56)
	screen.size = Vector2(412, 132)
	screen.draw.connect(func():
		screen.draw_rect(Rect2(Vector2.ZERO, screen.size), Color(0.01, 0.03, 0.02))
		screen.draw_line(Vector2(178, 6), Vector2(178, 126), Color(0.1, 0.35, 0.15)))
	_find.add_child(screen)
	_hits = ItemList.new()
	_hits.position = Vector2(18, 60)
	_hits.size = Vector2(170, 124)
	_hits.add_theme_font_override("font", W95.font("mono"))
	_hits.add_theme_font_size_override("font_size", 12)
	_hits.add_theme_stylebox_override("panel", W95.empty())
	_hits.add_theme_stylebox_override("focus", W95.empty())
	for st in ["font_color", "font_hovered_color"]:
		_hits.add_theme_color_override(st, GREEN)
	for st in ["font_selected_color", "font_hovered_selected_color"]:
		_hits.add_theme_color_override(st, Color(0, 0.05, 0.02))
	for st in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		_hits.add_theme_stylebox_override(st, W95.flat(GREEN))
	_hits.item_selected.connect(func(i): _on_open(_hit_ids[i]))
	_find.add_child(_hits)
	_card = _label("", Vector2(200, 60), _find)
	_card.size = Vector2(222, 96)
	_card.add_theme_color_override("font_color", GREEN)
	_card.add_theme_font_override("font", W95.font("mono"))
	_card.add_theme_font_size_override("font_size", 12)
	_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_get = os.button("Download this file", Vector2(130, 24))
	_get.position = Vector2(200, 160)
	_get.pressed.connect(func(): _on_download(str(hack.state.open)))
	_find.add_child(_get)
	_what = _label("", Vector2(14, 192), _find)
	_bar_dl = _bar(Vector2(210, 195), Vector2(216, 10), Color(0.05, 0.1, 0.55))
	_find.add_child(_bar_dl)
	_eta = _label("", Vector2(210, 207), _find)

	# ---- somebody on the line
	_chat = Control.new()
	_chat.position = Vector2(14, 56)
	_chat.size = Vector2(412, 132)
	_chat.draw.connect(func():
		_chat.draw_rect(Rect2(Vector2.ZERO, _chat.size), Color(0, 0, 0))
		_chat.draw_rect(Rect2(Vector2.ZERO, _chat.size), Color(0.2, 0.9, 0.3), false, 1.0)
		var left: float = float(hack.state.keith.get("left", 0.0)) / hack.KEITH_SECONDS
		_chat.draw_rect(Rect2(Vector2(8, 39), Vector2(396.0 * left, 3)), Color(0.2, 0.9, 0.3)))
	add_child(_chat)
	_said = _label("", Vector2(8, 4), _chat)
	_said.size = Vector2(396, 34)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_said.add_theme_constant_override("line_spacing", 0)
	_said.add_theme_font_override("font", W95.font("mono"))
	_said.add_theme_font_size_override("font_size", 12)
	_said.add_theme_color_override("font_color", GREEN)
	for i in 3:
		var b: Button = os.button("", Vector2(396, 24))
		b.position = Vector2(8, 47 + i * 27)
		b.pressed.connect(func():
			_msg.text = hack.answer_keith(i, _pid(), _hut()).msg
			_refresh())
		_chat.add_child(b)
		_replies.append(b)

	# ---- always visible: what the hospital's put up, the state of the line, the risk meter, the call log
	_banner = _label("", Vector2(14, 214), self, true)
	_banner.size = Vector2(412, 32)
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_theme_color_override("font_color", Color(0.65, 0.05, 0.05))
	_msg = _label("", Vector2(14, 248), self, true)
	_msg.size = Vector2(412, 16)
	_msg.clip_text = true
	_risk_lbl = _label("Risk of being caught:", Vector2(14, 270), self)
	_risk = _bar(Vector2(170, 274), Vector2(120, 10), Color(0.75, 0.1, 0.1))
	add_child(_risk)
	_line = Control.new()   # the line itself: a steady hum, until it isn't
	_line.position = Vector2(300, 266)
	_line.size = Vector2(126, 26)
	_line.draw.connect(_draw_line)
	add_child(_line)
	_log = _label("", Vector2(14, 296), self)
	_log.add_theme_font_override("font", W95.font("mono"))
	_log.add_theme_font_size_override("font_size", 11)


## The sound on the line, drawn: a small steady wave. Somebody tracing the call makes a mess of it.
func _draw_line() -> void:
	var s := _line.size
	_line.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.06, 0.03))
	_line.draw_rect(Rect2(Vector2.ZERO, s), Color(0.35, 0.35, 0.35), false, 1.0)
	var st: Dictionary = hack.state
	if not st.connected:
		_line.draw_line(Vector2(3, s.y / 2), Vector2(s.x - 3, s.y / 2), Color(0.15, 0.5, 0.2))
		return
	var n: float = st.noise
	var t := Time.get_ticks_msec() * 0.001
	var pts := PackedVector2Array()
	for x in range(3, int(s.x) - 2, 2):
		var y := sin(x * 0.22 + t * 7.0) * (3.0 + (3.0 if st.downloading != "" else 0.0) * absf(sin(t * 3.0)))
		y += randf_range(-1.0, 1.0) * n * 13.0
		pts.append(Vector2(x, clampf(s.y / 2 + y, 2, s.y - 2)))
	_line.draw_polyline(pts, Color(0.3, 1.0, 0.4).lerp(Color(1.0, 0.25, 0.15), smoothstep(0.05, 0.6, n)), 1.0)


func _pid() -> int:
	return story.local_player_id


## This window is on the old hut's PC (co-op), not the booth's: it goes over the radio link.
func _hut() -> bool:
	return story.events != null and story.events.hut_pc != null and os == story.events.hut_pc.desktop


func _on_connect() -> void:
	_msg.text = hack.connect_to(_ip.text, _pid(), _hut()).msg
	_refresh()


func _on_login() -> void:
	var r: Dictionary = hack.login(_user.text, _pass.text, _pid(), _hut())
	_msg.text = r.msg
	_pass.text = ""
	_refresh()


func _on_search() -> void:
	_msg.text = hack.search(_query.text, _pid(), _hut()).msg
	_refresh()


func _on_open(id: String) -> void:
	_msg.text = hack.open_record(id, _pid(), _hut()).msg
	_refresh()


func _on_download(id: String) -> void:
	_msg.text = hack.start_download(id, _pid(), _hut()).msg
	_refresh()


func on_closed() -> void:
	if hack and hack.state.connected:
		hack.hang_up("DISCONNECTED")


## The desktop only draws when something's changed; the line's always moving.
func _process(_delta: float) -> void:
	if _line != null and hack.state.connected:
		_line.queue_redraw()


func _refresh() -> void:
	if hack == null or _dial == null:
		return
	var st: Dictionary = hack.state
	_dial.visible = not st.connected
	_login.visible = st.connected and not st.logged_in
	_find.visible = st.logged_in
	_lock.text = ("LOCKED OUT - %d s" % int(ceil(st.lock_left))) if st.lock_left > 0.0 else ""
	_banner.text = st.banner if st.connected else ""
	if st.say != "" and st.say != _said_last:   # something nobody asked for (Keith, or the line)
		_msg.text = st.say
	_said_last = st.say
	# Somebody on the line.
	var k: Dictionary = st.keith
	if not k.is_empty() and not _chat.visible:
		os.play("ding", -8.0)
	_chat.visible = st.logged_in and not k.is_empty()
	if _chat.visible:
		_said.text = "KEITH, I.T.: %s" % k.text
		for i in _replies.size():
			_replies[i].text = k.options[i]
		_chat.queue_redraw()
	_users.text = "%d user%s on this line" % [st.users, "" if st.users == 1 else "s"]
	_users.add_theme_color_override("font_color", Color(0.65, 0.05, 0.05) if st.users > 1 else Color(0.25, 0.25, 0.25))
	for mark in [0.04, 0.4, 0.75]:
		if _noise < mark and float(st.noise) >= mark:
			os.play("click2", -4.0)
	_noise = st.noise
	# What the search found.
	if _hit_ids != st.results:
		_hit_ids = (st.results as Array).duplicate()
		_hits.clear()
		for id in _hit_ids:
			_hits.add_item(hack.Records.info(id).name)
	var open: String = st.open
	_card.text = _summary(open) if open != "" else ("" if _hit_ids.is_empty() else "Pick a name to see their record.")
	_get.visible = open != ""
	var got: bool = open in st.downloaded and hack._still_have(open)
	_get.disabled = got or st.downloading != ""
	_get.text = "Saved" if got else ("Carry on" if st.partial.has(open) else "Download this file")
	var busy: String = st.downloading
	_what.text = "Getting %s   %d%%" % [hack.Records.file_name(busy), int(st.progress * 100.0)] if busy != "" else ""
	_eta.text = ""
	if busy != "":
		_eta.text = "%s left" % hack.Records.how_long(hack.Records.seconds(busy) * (1.0 - st.progress) / maxf(hack.speed(), 0.1))
	_bar_dl.visible = busy != ""
	_set_bar(_bar_dl, st.progress)
	_set_bar(_risk, story.risk / 100.0)
	_risk_lbl.text = "Risk of being caught: %d%%" % story.risk
	_log.text = "\n".join(st.log.slice(maxi(0, st.log.size() - 5)))
	if not st.connected:
		_line.queue_redraw()


## What the hospital's computer shows of a record before you've got the file.
func _summary(id: String) -> String:
	var p: Dictionary = hack.Records.info(id)
	var t := "%s\nNo. %s   %s\n%s%s\n" % [p.name, p.no, p.kind, (p.job + "\n") if p.job != "" else "", p.where]
	if p.plate != "":
		t += "Vehicle  %s\n" % p.plate
	return t + "%d KB, %s" % [p.kb, hack.Records.how_long(hack.Records.seconds(id) / maxf(hack.speed(), 0.1))]
