extends Node
## Night one: the story director.
##
## 1. The desk phone rings: Dale (the supervisor) explains the job.
## 2. Night-shift hospital staff arrive one at a time at the side window. For each:
##    slide the window open, take the ID, check it against tonight's list (and the date),
##    read the plate, log the reg in GateLog on the PC, then raise the barrier - or refuse.
## 3. Something arrives at 3am that shouldn't.
##
## Everything the player decides is recorded in `results` and summed up at the end.

signal list_changed   ## the log or the expected list changed (GateLog listens)
signal clocked_out    ## the player signed out in the logbook after the shift ended

const START_MONEY := 8
const BONUS_PLATES := 3

const VisitorCar := preload("res://scripts/world/visitor_car.gd")
const DATE_TEXT := "Friday 13th October 1989  -  23:00 to 07:00"

## Tonight's list (what's on Dale's clipboard and in GateLog).
## Alphabetical, like a real rota, so it never hints at who turns up when.
const LIST := [
	{"name": "ADEYEMI, Michael", "staff_no": "40388", "dept": "Porter"},
	{"name": "BAXTER, Tom", "staff_no": "40562", "dept": "Medical Records (Admin)"},
	{"name": "DOYLE, Mick", "staff_no": "40391", "dept": "Porter"},
	{"name": "LOWE, Janet", "staff_no": "40115", "dept": "Pharmacy"},
	{"name": "MARSH, Dr Helen", "staff_no": "31105", "dept": "Registrar - A&E"},
	{"name": "PIKE, Sandra", "staff_no": "40217", "dept": "Staff Nurse - Ward 7"},
]

## Who actually turns up, in order. `admit` is the right call under Dale's rules.
const ARRIVALS := [
	{"name": "Sandra Pike", "role": "Staff Nurse", "dept": "Ward 7", "staff_no": "40217", "expires": "03 / 1990",
		"reg": "E412 KTV", "paint": Color(0.55, 0.06, 0.05), "style": "supermini", "skin": Color(0.9, 0.72, 0.6), "hair": Color(0.55, 0.32, 0.12),
		"hair_style": "long", "shirt": Color(0.2, 0.3, 0.55), "admit": true, "delay": 14.0,
		"greet": ["Evening, Dave. Still flooded over our side, then?", "It's going to be a long night. Full moon and Friday the thirteenth. A&E will be heaving."],
		"ok": "Ta, love.", "drive": "See you in the morning, Dave.", "refused": "You what? I'm on the rota! Fine. I'll ring the ward from the payphone."},
	{"name": "Michael Adeyemi", "role": "Porter", "dept": "Portering Services", "staff_no": "40388", "expires": "11 / 1990",
		"reg": "C771 PFM", "paint": Color(0.62, 0.57, 0.45), "style": "estate", "skin": Color(0.36, 0.24, 0.16), "hair": Color(0.05, 0.04, 0.03),
		"shirt": Color(0.6, 0.6, 0.62), "admit": true, "delay": 30.0,
		"greet": ["Alright Dave? Night four of the swimming pool.", "Here you go. Same face as yesterday, I promise."],
		"ok": "Cheers, mate.", "drive": "Don't let the bogeyman in.", "refused": "Seriously? I'm on there, Dave. Check again. ...Unbelievable."},
	{"name": "Kevin Platt", "role": "Porter", "dept": "Portering Services", "staff_no": "40612", "expires": "06 / 1991",
		"reg": "B908 RWD", "paint": Color(0.82, 0.82, 0.8), "style": "van", "skin": Color(0.88, 0.7, 0.58), "hair": Color(0.15, 0.12, 0.1),
		"shirt": Color(0.6, 0.6, 0.62), "moustache": true, "admit": false, "delay": 34.0,
		"why": "Not on tonight's list. He said he was covering for Mick Doyle, but nobody had told you.",
		"greet": ["Evening. Don't think we've met. I'm covering for Mick Doyle, he's off sick.", "Nobody told you? Typical."],
		"ok": "Lovely. Knew you'd be sensible.", "drive": "Cheers, pal.", "refused": "You're joking. Right. I'll tell them you sent me home, shall I?"},
	{"name": "Dr Helen Marsh", "role": "Registrar", "dept": "Accident & Emergency", "staff_no": "31105", "expires": "08 / 1990",
		"reg": "F23 HLM", "paint": Color(0.1, 0.2, 0.14), "style": "exec", "skin": Color(0.92, 0.76, 0.66), "hair": Color(0.12, 0.1, 0.08),
		"hair_style": "long", "glasses": true, "shirt": Color(0.7, 0.72, 0.75), "card_color": Color(0.55, 0.08, 0.1),
		"admit": true, "delay": 30.0,
		"greet": ["Hello again. Marsh, A&E. Sorry, I'm in a terrible hurry. Again."],
		"ok": "Thank you.", "drive": "Thanks. Stay dry.", "refused": "I'm the on-call registrar. If someone dies tonight it's on you."},
	{"name": "Tom Baxter", "role": "Records Clerk", "dept": "Medical Records", "staff_no": "40562", "expires": "30 / 09 / 1989",
		"reg": "A456 GNB", "paint": Color(0.33, 0.22, 0.12), "style": "coupe", "skin": Color(0.85, 0.65, 0.52), "hair": Color(0.45, 0.42, 0.4),
		"shirt": Color(0.15, 0.4, 0.35), "admit": false, "delay": 34.0,
		"why": "His ID card had expired (30 / 09 / 1989), and tonight is 13th October.",
		"greet": ["Evening, Dave. Bet you're glad you're inside tonight.", "You didn't look at my card last night, you know. Very trusting."],
		"ok": "Ta.", "drive": "Night, Dave.", "refused": "Expired? Oh, for... I've been meaning to get a new one. Fine. Fine."},
	{"name": "Janet Lowe", "role": "Pharmacist", "dept": "Pharmacy", "staff_no": "40115", "expires": "01 / 1991",
		"reg": "D310 YXE", "paint": Color(0.6, 0.62, 0.64), "style": "hatch", "skin": Color(0.95, 0.8, 0.7), "hair": Color(0.75, 0.72, 0.68),
		"hair_style": "long", "glasses": true, "shirt": Color(0.5, 0.25, 0.45), "admit": true, "delay": 30.0,
		"greet": ["Hiya Dave. Only me. Your fourth night of this, isn't it?", "Have you noticed? Someone's been sitting in a car in Row C every night since the flood. Gives me the creeps."],
		"ok": "Lovely.", "drive": "Mind how you go.", "refused": "Me? I've been coming here eleven years, Dave."},
	{"name": "R. Kessler", "role": "Night Security", "dept": "Lot C - Booth 2", "staff_no": "00217", "expires": "29 / 09 / 1989",
		"org": "ASHFORD PARKING AUTHORITY", "card_color": Color(0.25, 0.27, 0.22), "stained": true,
		"reg": "TKM 117", "paint": Color(0.16, 0.17, 0.18), "style": "saloon", "skin": Color(0.78, 0.78, 0.74), "hair": Color(0.3, 0.3, 0.3),
		"shirt": Color(0.12, 0.14, 0.2), "admit": false, "delay": 40.0, "ghost": true, "bay": Vector3(12.95, -0.15, -27.0),
		"why": "Not on the list, an expired card (29 / 09 / 1989), the wrong organisation, and not a real person.",
		"greet": ["...", "It's raining in here, Dave.", "You know me. I used to sit where you're sitting."],
		"ok": "Thank you.", "drive": "Row C. Like always.", "refused": "You'll let me in. Everyone does, in the end."},
]

## Free bays in row A (facing the booth) for arrivals; the leavers start in LEAVER_BAYS.
## (Bays 1 and 2 are clipped by the lamp island.)
const BAYS := [4, 5, 6, 8, 9, 0]
const LEAVER_BAYS := [10, 11]
## Evening staff still parked when you come on, who go home during the night.
const LEAVERS := [
	{"reg": "D88 OPW", "style": "4x4", "paint": Color(0.2, 0.22, 0.25)},
	{"reg": "B227 TRE", "style": "sports", "paint": Color(0.75, 0.75, 0.72)},
	{"reg": "E640 MBC", "style": "mpv", "paint": Color(0.35, 0.08, 0.1)},
]
const LeavingCar := preload("res://scripts/world/leaving_car.gd")

var world
var hud
var camera
var inspect
var started := false
var entries: Array = []     ## GateLog: [{time, reg, name}]
var results: Array = []     ## per arrival: {name, admit, decided, checked, logged}
var current                 ## the car at the window (visitor_car.gd), or null
var _bay_i := 0
var _phone_ringing := false
var _phone_answered := false
var _ring: AudioStreamPlayer3D
var _debug_skip := false
var start_money := START_MONEY   ## coins brought forward from the last night (user://progress.cfg)
var night := 1
var money := START_MONEY   ## the coins shown top right; wages are settled when you clock out
const EndScreen := preload("res://scripts/ui/end_screen.gd")
var _shift_done := false
var _pc_off := false
var _order: Array = []       ## tonight's arrivals, shuffled (the 3am car always last)
var _bays: Array = []
var _leavers: Array = []
var _kessler_res: Dictionary = {}
const NightTwo := preload("res://scripts/story/night_two.gd")
## The previous operator's margin notes (the logbook on the desk, night two on).
## Roy Kessler's last week: Friday is the 29th of September, the night he vanished (before the flood).
const LOGBOOK_PAGE := "Mon 25 Sept   Quiet. Rain. Out of milk again.\n\nTue 26   Rain. Dale rang three times to ask if I was awake.\n\nWed 27   ROW C. Dark saloon. Third night running. Nobody got out. Nobody got in. Bonnet was cold.\n\nThu 28   Still there. Counted the bays twice. Don't tell Dale.\n\nFri 29   It moved. Not far. Closer to the barrier. Light's on in the car, but nobody's in it.\n\n[i]... don't look at it for too long.[/i]"
const Dialog := preload("res://scripts/story/dialog.gd")
const Hack := preload("res://scripts/story/hack.gd")
const Records := preload("res://scripts/story/records.gd")
const BackRoom := preload("res://scripts/story/back_room.gd")
const Samples := preload("res://scripts/story/dialogs/samples.gd")
const Doris := preload("res://scripts/story/dialogs/doris.gd")
const NightThree := preload("res://scripts/story/dialogs/night_three.gd")
const NightEvents := preload("res://scripts/story/night_events.gd")
var events: Node              ## night three on: the alarm car, the police, Baxter, the Nite Stop, the tasks
var spent_tonight := 0        ## coins spent during the night (the Nite Stop)
var _in_call := false
var _talk_car = null          ## the car whose driver the conversation is with (null: anyone else)
signal pc_added(station: Node)   ## another computer appeared (the second hut's); main.gd drives it like the booth's
signal test_requested(id: String, from: int)   ## co-op: a guest pressed a testing-menu button (main.gd runs it)
const ScreenShare := preload("res://scripts/net/screen_share.gd")
const Journal := preload("res://scripts/story/journal.gd")
const Gazette := preload("res://scripts/story/gazette.gd")
const SpotCheck := preload("res://scripts/story/spot_check.gd")
const JournalUI := preload("res://scripts/ui/journal_ui.gd")
var walkie: Node             ## the guards' radios (co-op)
var journal: Node            ## the journal's data (J): jobs, visitors, guards, mechanics
var journal_ui: CanvasLayer  ## the book on screen
var share: Node                  ## co-op: shows each PC's screen to everyone
var hack: Node                ## the hospital side hustle (night three on)
var back_room: Node           ## who pays for what's in it (night three on)
var files_tonight := 0        ## coins from files and letters tonight (on the end-of-shift pay list)
## Selectable dialog (night three on). Shared state: in co-op it is the HOST's copy that counts.
var dialog: Node
var flags := {}               ## story flags set by dialog effects (clues learned, favours owed...)
var dialog_coins := 0         ## coins won or lost in conversations (part of the shared team result)
var risk := 0                 ## the hacking side hustle's "getting caught" meter (0-100)
var local_player_id := 1      ## this machine's player (the host is always 1)
var player_ids := [1]         ## everyone in the booth; co-op will fill this in
var _phone_owner := 1         ## who answered the phone (they answer the replies in that call)
## Co-op (scripts/net/coop.gd). The host's story runs the night; a guest's only mirrors it.
var guest := false            ## this machine is a friend in someone else's game
var net_cars := {}            ## name -> visitor car (host and guests use the same names)
var _window_opener := 1       ## who last opened the side window (they talk to the next visitor)
## Leaving the hut (night three on, scripts/player/roam.gd). One desk chair: who is sitting in it
## (0 = nobody). The host decides; P1 starts in it.
const Roam := preload("res://scripts/player/roam.gd")
var roam: Node
var chair_owner := 1
var _choice_tick := 0.0
## Tonight's data (night one's constants, or night two's from night_two.gd).
var arrivals: Array = []     ## who turns up
var list_now: Array = []     ## the printed list you check IDs against
var log_list: Array = []     ## names you can log in GateLog / the clipboard (the ward can add one)
var date_text := DATE_TEXT
var date_short := "FRI 13 OCT 1989"
var notes := ""              ## the player's notepad (N)
var _call_done := false


func setup(p_world, p_hud, p_inspect) -> void:
	world = p_world
	hud = p_hud
	camera = p_world.camera
	inspect = p_inspect
	guest = Net.is_guest() and Net.in_game
	if Net.active():
		local_player_id = Net.my_id()
		player_ids = Net.ids()
	_load_progress()
	world.booth.chair_changed.connect(func(o, w): _send_chair(o, w))
	if night >= 2:
		arrivals = NightTwo.arrivals(ARRIVALS)
		list_now = NightTwo.LIST.duplicate(true)
		date_text = NightTwo.DATE_TEXT
		date_short = NightTwo.DATE_SHORT
	else:
		arrivals = ARRIVALS.duplicate(true)
		list_now = LIST.duplicate(true)
	if night >= 3:   # night three's own people and conversations (dialogs/night_three.gd)
		arrivals = NightThree.arrivals(ARRIVALS, night, SaveGame.story("taken_from", {}))
		list_now = NightThree.LIST.duplicate(true)
	if night >= 3:   # night three is Sunday 15th; every night after is the next day
		var dd: Array = NightThree.date_for(night)
		date_text = dd[0]
		date_short = dd[1]
	if night >= 3:   # Doris Fenn, Ward 7's clerk, who hands over the staff newsletter (the hospital's address)
		var d: Dictionary = Doris.ARRIVAL.duplicate(true)
		d["convo"] = Doris.window() if night <= 3 else NightThree.later(Doris.window())
		if night >= 4:
			d["greet"] = ["Evening, love! Me again."]
		d["after_call"] = true   # the ward rings to add her to the list
		arrivals.append(d)
		world.props.newsletter_interact.activated.connect(_read_newsletter)
	log_list = list_now.duplicate(true)
	for i in arrivals.size():
		arrivals[i]["idx"] = i   # the same on every machine, so a car can be named by number
	if night >= 2:
		world.props.logbook_interact.prompt = "Read the logbook"
	world.props.paper_interact.activated.connect(_read_paper)
	world.props.set_paper(Gazette.front().head)
	if guest:
		world.props.phone_interact.activated.connect(func(): Net.request("phone"))
	else:
		world.props.phone_interact.activated.connect(_on_phone.bind(local_player_id))
	world.props.terminal.lot_fn = _cars_on_lot
	world.props.terminal.gate_fn = func() -> bool: return world.lot.gate.is_open
	_setup_dialog()
	if night >= 3:
		_setup_hack()
	if world.props.notepad_interact:
		world.props.notepad_interact.activated.connect(open_notes)
	world.props.logbook_interact.activated.connect(_on_logbook)
	NightClock.shift_ended.connect(_on_seven)
	hud.set_money(money, false)
	hud.set_night(night, "", false)
	if guest:
		world.booth.raise_button.activated.connect(func(): Net.request("raise"))
		world.booth.lower_button.activated.connect(func(): Net.request("lower"))
		# The side window opens on the host's say-so (so everyone sees the same window).
		var pane: Interactable = world.booth.side_pane_interact
		for c in pane.activated.get_connections():
			pane.activated.disconnect(c.callable)
		pane.activated.connect(func(): Net.request("window", [not world.booth.side_is_open]))
	else:
		world.booth.raise_button.activated.connect(func(): _on_raise())
		world.booth.lower_button.activated.connect(func(): _on_lower())
		world.booth.side_window_moved.connect(func(o: bool):
			Net.send("window", [o])
			if not _remote_window:
				_window_opener = local_player_id)
		world.lot.gate.moved.connect(func(o: bool): Net.send("gate", [o]))
	if world.booth.vehicle_log:   # bought as an upgrade after a shift
		world.booth.vehicle_log.activated.connect(_open_log)
		inspect._log_ready = true
	if Net.active():
		camera.zoom_guard = _may_zoom
	if night >= Roam.FROM_NIGHT:
		roam = Roam.new()
		roam.name = "Roam"
		add_child(roam)
		roam.setup(self)
	world.booth.side_window_moved.connect(func(o: bool):
		world.ambience.play_at("window_open" if o else "window_close", world.booth.side_pane.global_position, -4.0))
	_ring = AudioStreamPlayer3D.new()
	var rs := load("res://assets/audio/phone_ring.ogg") as AudioStreamOggVorbis
	rs.loop = true
	_ring.stream = rs
	_ring.bus = "Interior"
	_ring.unit_size = 1.5
	_ring.max_db = 0.0
	_ring.volume_db = -11.0   # (an electronic ring: it carries, so it needn't be loud)
	world.props.add_child(_ring)
	_ring.global_position = world.props.phone_interact.global_position
	# Tonight's order: everyone but the 3am car, shuffled. On night two the ward's call comes
	# after the first two cars, and the people it's about only turn up after it.
	var before := []
	var after := []
	for p in arrivals:
		if p.get("ghost", false):
			continue
		(after if p.get("after_call", false) else before).append(p)
	before.shuffle()
	if night >= 2:   # the ward rings with a change to the list (night two: Kevin; night three on: Doris)
		var first := before.slice(0, 2)
		var rest: Array = before.slice(2) + after
		rest.shuffle()
		_order = first + [{"ward_call": true}] + rest
	else:
		_order = before + after
		_order.shuffle()
	for p in arrivals:
		if p.get("ghost", false):
			_order.append(p)
	_bays = BAYS.duplicate()
	_bays.shuffle()
	_spawn_leavers()
	_setup_crate()
	for c in world.lot.cars:
		if c is CarModel:
			_hook_boot(c, "")
	for l in _leavers:
		if is_instance_valid(l) and l._model:
			_hook_boot(l._model, "")
	if Net.active():
		share = ScreenShare.new()
		share.name = "ScreenShare"
		add_child(share)
		share.setup(self)
		share.add_pc(world.props, pc_owner)
	if night >= 3:
		events = NightEvents.new()
		events.name = "NightEvents"
		add_child(events)
		events.setup(self)
		_setup_back_room()
	walkie = preload("res://scripts/net/walkie.gd").new()
	walkie.name = "Walkie"
	add_child(walkie)
	walkie.setup(self)
	journal = Journal.new()
	journal.name = "Journal"
	add_child(journal)
	journal.setup(self)
	journal.unlocked.connect(func(t): hud.notify_local(t + "  [{journal}]", 4.0))
	journal_ui = JournalUI.new()
	journal_ui.name = "JournalUI"
	add_child(journal_ui)
	journal_ui.setup(journal, world.ambience)
	if Net.active():
		var designs: Array = load("res://scripts/world/player_model.gd").DESIGNS
		var d: Dictionary = designs[Net.guard_of(local_player_id) % designs.size()]
		journal_ui.skin = d.spec.skin
		journal_ui.sleeve = d.spec.top
	journal_ui.opened_changed.connect(func(o: bool):
		camera.blocked = o or inspect.is_open
		hud._hint.visible = not o)


## Vehicles on the lot right now, for the green terminal: parked all night, the evening staff who haven't
## gone home yet, and whoever you've let in.
func _cars_on_lot() -> int:
	var n: int = world.lot.cars.filter(func(c): return c is CarModel).size()
	for c in _leavers:
		if is_instance_valid(c) and c.state != "gone":
			n += 1
	for nm in net_cars:
		if is_instance_valid(net_cars[nm]) and net_cars[nm].is_past_barrier():
			n += 1
	return n


## Which car is in which row-A bay (bay index -> car). A bay is free again once its car has
## driven off (or was turned away and reversed out).
var _bay_cars := {}
const SPARE_BAYS := [12, 10, 11, 0]   ## the far east bay, then the evening staff's once they've gone


func _bay_free(i: int) -> bool:
	var c = _bay_cars.get(i)
	if c == null or not is_instance_valid(c):
		return true
	return str(c.get("state")) in ["leaving", "gone"]


## A free bay for this car (the shuffled ones first). Never two cars in one bay.
func _take_bay(car) -> int:
	var order: Array = _bays.duplicate()
	for b in SPARE_BAYS:
		if not order.has(b):
			order.append(b)
	for b in order:
		if _bay_free(b):
			_bay_cars[b] = car
			return b
	# Everything's full (shouldn't happen): the least recently used of tonight's bays.
	var b2: int = _bays[_bay_i % _bays.size()]
	_bay_i += 1
	_bay_cars[b2] = car
	return b2


func _bay_pos(i: int, nose_out := false) -> Vector3:
	return Vector3(-16.7 + (i + 0.5) * 2.7, -0.15, -11.7 if nose_out else -11.9)


func _spawn_leavers() -> void:
	var bays := LEAVER_BAYS.duplicate()
	bays.append(BAYS[-1])   # one more in the far west bay
	_bays.erase(BAYS[-1])
	for i in LEAVERS.size():
		var c = LeavingCar.new()
		var d: Dictionary = LEAVERS[i]
		c.world = world
		c.style = d.style
		c.paint = d.paint
		c.reg = d.reg
		c.name = "Leaver_%d" % i
		world.add_child(c)
		c.park_at(_bay_pos(bays[i], true))
		_leavers.append(c)
		_bay_cars[bays[i]] = c   # free once they've driven off


## Everyone from the evening shift has gone home (sends any stragglers off now).
func _all_leavers_gone() -> void:
	for c in _leavers:
		if is_instance_valid(c) and c.state == "parked" and _to_end == "":
			await _leaver_go(c)
			await _wait(6.0)   # one behind the other, not all at once
	for c in _leavers:
		while is_instance_valid(c) and _to_end == "":
			await _wait(0.5)


## Sends the evening staff home at random moments, never while someone is driving in.
func _run_leavers() -> void:
	var left := _leavers.duplicate()
	left.shuffle()
	for c in left:
		await _wait(randf_range(35.0, 110.0))
		while current != null and is_instance_valid(current) and current.state == "entering":
			await _wait(1.0)
		if is_instance_valid(c) and c.state == "parked":
			_leaver_go(c)


## They come out to their car and go. Not while somebody's got their head in its boot: they hang back
## until you've moved away (or a minute's gone by), and shut the lid themselves if you've left it up.
func _leaver_go(c) -> void:
	if c.has_meta("going"):
		return
	c.set_meta("going", true)
	var model: CarModel = c._model
	var waited := 0.0
	while is_instance_valid(c) and waited < 60.0 and _guards_at(c.global_position, 4.0) > 0:
		await _wait(0.5)
		waited += 0.5
	while events and events.owners.car == model:     # (somebody's at it, getting their glasses)
		await _wait(0.5)
	if not is_instance_valid(c) or c.state != "parked":
		return
	if model.boot_open:
		_close_boot(model)
		await _wait(1.5)
	var pending := int(model.get_meta("pending", 0))
	if pending > 0 and not model.get_meta("resolved", false):   # (you never walked off: they've noticed)
		model.set_meta("resolved", true)
		add_risk(pending)
	if model.boot_interact:
		model.boot_interact.enabled = false
	Net.send("leaver", [_leavers.find(c)])
	c.go()


## Expected names for GateLog.
func staff_list() -> Array:
	return log_list


func log_entry(reg: String, staff: String) -> void:
	if guest:
		Net.request("log", [reg, staff])   # the host's log is the one that counts
		return
	var shown := reg.strip_edges().to_upper()
	entries.append({"time": NightClock.time_text(), "reg": shown, "key": _norm(reg), "name": staff})
	Net.send("entries", [entries])
	list_changed.emit()


## A plate with the spaces taken out, so "E412 KTV" and "E412KTV" are the same plate.
func _norm(r: String) -> String:
	var out := ""
	for ch in r.to_upper():
		if ch != " " and ch != "\t" and ch != "\u00a0":
			out += ch
	return out


func start() -> void:
	if started:
		return
	started = true
	hud.set_night(night, date_text.split("  -  ")[0])
	hud.set_objectives([["phone", "Answer the phone (click it)"] if night >= 2 else ["phone", "Answer the phone"]])
	await _wait(5.0)
	var opening: Array = NightThree.dale_call(night) if night >= 3 else (NightTwo.dale_call() if night >= 2 else _dale_call())
	var boots := _dale_boots_lines()
	if not boots.is_empty() and opening.size() > 1:   # before his sign-off
		opening = opening.slice(0, -1) + boots + [opening[-1]]
	var read_it: Array = Gazette.dale_lines()
	if not read_it.is_empty() and opening.size() > 1:
		opening = opening.slice(0, -1) + read_it + [opening[-1]]
	await _phone_call(opening + _dale_reports_lines())
	hud.complete_objective("phone")
	if night >= 3:   # night three on: required tasks that stay until they're done
		events.add_tasks()
		if Net.active():
			get_tree().create_timer(24.0).timeout.connect(func(): hud.tip("walkie", "You've each got a walkie-talkie on your shoulder. Press {radio}, then a number, and everybody hears it. Handy if one of you keeps a lookout.", 9.0))
		hud.add_objective("shift", "Stay at your post until 07:00")
	elif night >= 2:
		hud.add_objective("ids", "Check each ID against tonight's list")
		hud.add_objective("plate", "Their plate must match the car on the list (click the car to read it)")
		hud.add_objective("log", "Log the plate of every car you let in")
		hud.add_objective("shift", "Stay at your post until 07:00")
		hud.tip("n2_plates", "NEW TONIGHT: the list shows each person's car. At the side window, click their car to read the plate. A different car means no entry.")
		hud.tip("notepad", "You can write things down. Press {notes} (or click the notepad on the desk) and type. Your notes show next to every ID card you check.")
	else:
		hud.add_objective("ids", "Check each visitor's ID against tonight's list")
		hud.add_objective("log", "Log the plate of every car you let in")
		hud.add_objective("shift", "Stay at your post until 07:00")
	if night >= 3:
		_watch_hack()
	_watch_wet()
	await _wait(2.0)
	hud.notify("Cars arrive at the side window. Click  <  on the left, or the window itself.", 6.0)
	_run_leavers()
	_run_buyer()
	_run_inspection()
	if events:
		events.owners.run()
		events.run_fox()
	var police_after := randi_range(2, 3)   # night three on: the police walk-round, after the 2nd or 3rd car
	var baxter_queued: bool = not (night >= 3 and not SaveGame.story("baxter_met"))
	var i := -1
	_cars_on = true
	while i + 1 < _order.size() and _to_end == "":
		i += 1
		_order_i = i
		var p: Dictionary = _order[i]
		if night >= 3 and i > 0 and not p.get("ward_call", false):
			var cars_done := 0
			for o in _order.slice(0, i):
				if not o.get("ward_call", false):
					cars_done += 1
			if cars_done == 2 and not SaveGame.story("dealer_note") and events.alarm_car == null:
				events.start_alarm()
			if cars_done == police_after and events.police == null:
				events.police_walk()
		# Baxter comes in later, once the dealer note's been found: about the fifth car, never the last.
		if not baxter_queued and flags.get("dealer_note", false) and not p.get("ghost", false):
			baxter_queued = true
			var bx: Dictionary = NightThree.baxter(ARRIVALS)
			bx["idx"] = arrivals.size()
			arrivals.append(bx)
			_order.insert(maxi(i + 1, 5), bx)
		if p.get("ward_call", false):
			await _gap(randf_range(12.0, 20.0))
			if _to_end == "":
				await _ward_call()
			continue
		if p.get("ghost", false):
			await _all_leavers_gone()
		await _gap(p.delay if p.get("ghost", false) else (14.0 if i == 0 else randf_range(18.0, 36.0)))
		if _to_end == "":
			await _visitor(p)
	_order_i = _order.size()
	await _gap(10.0)
	if _to_end == "":
		await _phone_call(_kessler_call())
		await _wait(3.0)
	night_flow_done = true   # every car and call is done: all that's left is waiting for 07:00
	await _shift_over()
	_summary()


## 07:00 with people still to see: the clock waits, and so do they.
func _on_seven() -> void:
	if started and not guest and not night_flow_done and _to_end == "" and not ending:
		hud.notify("07:00, but there's still someone to come. See them through, then you can clock out.", 7.0)


# ------------------------------------------------------------------ hurrying the night along (the testing menu)
## The testing menu never runs a second copy of anything. It cuts short the wait for the next car or call, or
## calls off what's left of tonight, and the one night that's going on carries on from there.
var _cars_on := false          ## the opening call's over: cars are turning up
var _order_i := -1             ## whose turn it is in _order
var _hurry := false            ## don't wait for the next car (or call)
var _to_end := ""              ## "" or how far to go: "clockout" / "leave" / "report"
var _auto_going := false


## The gap before the next car or call.
func _gap(sec: float) -> void:
	var left := sec
	while left > 0.0 and not _hurry and _to_end == "":
		await _frame()
		if not get_tree().paused:
			left -= get_process_delta_time()
	_hurry = false


## The next car now: driving up, or (at_window) already there. Returns what to tell whoever asked.
func hurry_next(at_window := false) -> String:
	if _phone_ringing:
		return "Answer the phone first: the next car comes after the call."
	if _in_call:
		return "Finish the phone call first: the next car comes after it."
	if not _cars_on:
		return "The night's only just started. The first car comes after Dale's call."
	if is_instance_valid(current):
		return "There's already a car at the window. See to them first." if current.state in ["approach", "waiting"] \
			else "The last car's still on the move. Give it a moment."
	if night_flow_done:
		return "Everyone's been. All that's left is 07:00."
	_hurry = true
	if _order_i >= _order.size():
		return "That was the last car. The phone's about to ring."
	if _order[_order_i].get("ward_call", false):
		return "The ward rings before the next car. Answer the phone."
	_debug_skip = at_window
	if _order[_order_i].get("ghost", false):
		return "The last car comes once the evening staff have gone home."
	return "TEST: the next car's %s." % ("at the window" if at_window else "on its way")


## Call off the rest of tonight and go to the end of it. Returns why not, or "".
func hurry_to_end(how: String) -> String:
	if ending:
		return "The night's already over."
	if not started:
		return "The night hasn't started yet."
	if how == "leave" and roam and roam.outside:
		return "You're out in the car park. Go back in through the door first."
	if _shift_done:
		if how == "clockout":
			return "It's already 07:00: turn off the PC, sign the logbook, switch the light off and leave."
		if roam and roam.outside:
			return "You're out in the car park. Go back in through the door first."
		_auto_leave()
		return ""
	var first := _to_end == ""
	_to_end = how
	if first:
		NightClock.skip_to(6, 59)
		if _in_call and _phone_answered:   # put the phone down
			if dialog.active and _talk_car == null:
				dialog.stop()
			hud.skip_line()
		_call_off(current)
	if how == "leave":
		_auto_leave()
	return ""


## Whoever's at the window turns round and goes, as if they'd never come (it isn't marked for or against you).
func _call_off(car) -> void:
	if not is_instance_valid(car) or not car.state in ["approach", "waiting"] or car.has_meta("told"):
		return
	car.set_meta("told", "off")
	results.erase(car.get_meta("res"))
	if _talk_car == car:
		dialog.stop()
	hud.clear_lines()
	Net.send("close_inspect")
	if inspect.is_open:
		inspect.close("off")
	if car.card_with_guard:
		_car(car, "return_card")
	_car(car, "retract_card")
	while is_instance_valid(car) and car.state == "approach":
		await _frame()
	_car(car, "reverse_out")


## Clocks out by itself, from wherever you've got to: PC, logbook, up, light, door.
func _auto_leave() -> void:
	if _auto_going:
		return
	_auto_going = true
	while not _shift_done:
		await _frame()
	inspect.close()
	var desk = world.props.desktop
	while desk.is_on() and not _left_on:
		desk.shut_down("shutdown")
		await _frame()
	while not _pc_off:
		await _frame()
	await _wait(0.5)
	_on_logbook()
	var booth = world.booth
	while not ending:
		await _wait(0.6)
		for c in hud.get_children():
			if c is Button and c.text == "GET UP" and not c.is_queued_for_deletion():
				c.pressed.emit()
		if not _leaving or camera.state != camera.State.WALK:
			continue
		if booth.light_on:
			booth.light_switch.activate()
		elif booth.door_interact.enabled:
			booth.door_interact.key_used.emit()


func _watch_hack() -> void:
	while not _shift_done:
		if hack and hack.state.logged_in:
			return
		await _wait(1.0)


## A hint (once) when rain is blowing in through the open side window.
func _watch_wet() -> void:
	while not _shift_done:
		if world.booth.sill_wet > 0.5:
			hud.notify("Rain is blowing in through the open window. The sill is getting soaked.", 6.0)
			return
		await _wait(1.0)


## Testing (--carstyle=<style>): a car of that style at the side window with its driver, window open.
func debug_car(style: String) -> void:
	started = true
	var p: Dictionary = arrivals[0].duplicate(true)
	p["style"] = style
	_debug_skip = true
	world.booth.set_side_window(true)
	camera.zoom_to(world.booth.side_view)
	_visitor(p)
	await _wait(0.8)
	if current:
		_car(current, "offer_card")


## Testing (--dialog=window|phone|patrol): plays a sample conversation right now.
func debug_dialog(which: String) -> void:
	started = true
	var S := load("res://scripts/story/dialogs/samples.gd")
	if which.begins_with("n3_"):   # night three's (e.g. --dialog=n3_tom; the dealer note counts as found)
		S = NightThree
		which = which.substr(3)
		flags["dealer_note"] = true
	var tree: Dictionary = S.call(which) if which != "baxter_payphone" else NightThree.baxter_payphone(true)
	var res := await talk(tree)
	print("DIALOG RESULT ", res)


## Testing (--walker): someone has just got out of their car and is walking to the hospital,
## already most of the way along the aisle.
func debug_walker(idx := 0, x := -52.0) -> void:
	started = true
	var p: Dictionary = ARRIVALS[idx]
	var car = VisitorCar.new()
	car.setup(world, p, Vector3(-9.0, -0.15, -11.9))
	world.add_child(car)
	await _frame()
	await _frame()
	car._climb_out()
	car._settled = true
	car._start_walk()
	car._walker.global_position = Vector3(x, -0.15, -7.4)
	car._walk_path.pop_front()   # skip the leg from the car to the aisle


## Testing (--getout): someone's just pulled into the bay, and gets out.
func debug_getout(idx := 0) -> void:
	started = true
	var car = VisitorCar.new()
	car.setup(world, ARRIVALS[idx], Vector3(-4.55, -0.15, -11.9))
	world.add_child(car)
	car.state = "entering"
	car._target = car._curve.get_baked_length()
	car._dist = car._target - 0.3


## Testing (--shiftend, with --time=6.98): the 07:00 hand-over, clocking out by itself after a few seconds.
func debug_shift_end() -> void:
	started = true
	hud.set_objectives([["ids", "Check each visitor's ID"], ["log", "Log the plate of every car you let in"], ["shift", "Stay at your post until 07:00"]])
	get_tree().create_timer(4.0).timeout.connect(_on_logbook)
	await _shift_over()
	debug_report()


## Night two: the ward rings mid-shift with changes to the list. The printed list doesn't change,
## so the player has to remember them, or (better) write them down.
func _ward_call() -> void:
	var notes_before_call := notes
	_notes_opened_since_call = false
	hud.add_objective("ward", "Answer the phone: the ward is ringing")
	await _phone_call(NightThree.ward_call(night) if night >= 3 else NightTwo.ward_call())
	hud.complete_objective("ward")
	if _to_end != "":   # (testing: cut off before they'd said who)
		return
	if events:
		events.task_done("t_calls")
	_call_done = true
	log_list.append((NightThree.ADDED if night >= 3 else NightTwo.ADDED).duplicate())   # GateLog can log them
	Net.send("log_list", [log_list])
	list_changed.emit()
	hud.add_objective("notes", "Write down the changes: press N for your notepad")
	hud.tip("notepad_call", "Changes to the list come by phone. Press {notes}, type what you were told, then close it (Esc). It stays beside every ID card you check.")
	# The night must never wait on this: it's ticked off whenever the notes change or the pad is
	# opened (even if you'd already written them down during the call), and the next car comes anyway.
	_watch_notes(notes_before_call)


func _watch_notes(before: String) -> void:
	while not _shift_done:
		if notes != before or _notes_opened_since_call:
			hud.complete_objective("notes")
			return
		await _wait(0.5)


var _notes_opened_since_call := false
var ending := false             ## the end-of-night screen is up (the mouse must be free to click it)
var _leaving := false           ## up from the desk, clocked out: only the light and the door are left
var night_flow_done := false   ## the cars and phone calls are over; only 07:00 is left (used by the autoplay watchdog)


## The notepad (N, or the pad on the desk): type anything; shown beside the ID card.
## J: the journal comes out of the pocket (or goes back).
func toggle_journal() -> void:
	if journal_ui == null or ending or inspect.is_open:
		return
	journal_ui.toggle()


func open_notes() -> void:
	if guest:
		Net.request("notes_open")     # (somebody's writing the ward's changes down)
	elif _call_done:
		_notes_opened_since_call = true
	if inspect.is_open:
		if inspect.mode == "notes":
			inspect.close("done")
		return
	world.ambience.play_ui("paper", -14.0)
	inspect.show_notes(notes, func(t): notes = t)


## Testing menu: send one of the evening cars home now. Returns what to tell whoever asked.
func send_leaver() -> String:
	for c in _leavers:
		if is_instance_valid(c) and c.state == "parked" and not c.has_meta("going"):
			if is_instance_valid(current) and current.state == "entering":
				return "Someone's driving in. Wait until they've parked."
			_leaver_go(c)
			return "TEST: one of the evening staff is off home."
	return "The evening staff have all gone home."


## Testing (--leave_booth): skip to clocking out, then get up, switch off and leave by itself.
func debug_leave() -> void:
	started = true
	_shift_done = true
	_pc_off = true
	var auto := func():
		await _wait(1.0)
		for c in hud.get_children():
			if c is Button and c.text == "GET UP":
				c.pressed.emit()
		await _wait(3.5)
		world.booth.light_switch.activate()
		await _wait(1.0)
		world.booth.door_interact.key_used.emit()
	auto.call()
	await _leave_booth()
	debug_report()


## Testing (--report): a made-up night, ending on the report screen.
func debug_report() -> void:
	started = true
	var plan := ["admitted", "admitted", "admitted", "refused", "admitted", "refused", "refused"]
	for i in arrivals.size():
		var p: Dictionary = arrivals[i]
		results.append({"name": p.name, "reg": p.reg, "admit": p.admit, "decided": plan[i % plan.size()], "checked": i != 1, "why": p.get("why", "")})
	log_entry("e412ktv", "PIKE, Sandra")
	log_entry("C771PMF", "ADEYEMI, Michael")
	log_entry("F23 HLM", "MARSH, Dr Helen")
	_summary()


signal _never   ## never emitted: a coroutine waiting on it is parked for good


## Waits one frame. If this node has left the scene tree (the night was restarted or the scene reloaded)
## the coroutine is parked for good instead of spinning: calling get_tree() on a node outside the tree
## fails instantly, which turned every wait loop into an endless busy loop and hung the game.
func _frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		await _never


func _wait(sec: float) -> void:
	var left := sec
	while left > 0.0:
		await _frame()
		if not get_tree().paused:
			left -= get_process_delta_time()


# ------------------------------------------------------------------ the hospital side hustle
func _setup_hack() -> void:
	hack = Hack.new()
	hack.name = "Hack"
	add_child(hack)
	hack.setup(self)
	hack.remote = guest
	hack.persist = not guest   # a guest's install is the host's (only the host's save changes)
	hack.installed = SaveGame.has_upgrade("medicare")   # installed on an earlier night
	# Placeholder until night three's real conversations are written: Kevin Platt's window chat
	# (his dog's name is the hospital gateway's password).
	for p in arrivals:
		if p.name == "Kevin Platt" and not p.has("convo"):
			p["convo"] = Samples.window()
	# Whoever started using the PC first owns it until they stop (co-op rule): sitting back or shutting
	# down frees it. Everyone else can watch the screen but not act.
	var desk = world.props.desktop
	desk.away_changed.connect(func(away: bool): _pc_use(not away))
	desk.state_changed.connect(func(on: bool):
		if not on:
			_pc_use(false))
	hack.installed_changed.connect(desk.refresh_hack_icon)
	hack.download_finished.connect(func(id: String):
		var hut: bool = hack.state.via_hut
		_save_download(id, hut)
		hud.notify("Download finished: %s%s" % [Records.file_name(id), " (it's on the old PC)" if hut else ""], 4.0)
		Net.send("download", [id, hut])
		flags["got_" + id] = true)
	if not guest:
		hack.changed.connect(func(): _hack_dirty = true)


var _hack_dirty := false
var _hack_sent := 0.0


## It's saved on the PC that fetched it: the booth's, or the old one in the hut (co-op).
func _save_download(id: String, hut := false) -> void:
	var desk = events.hut_pc.desktop if hut and events and events.hut_pc else world.props.desktop
	desk.vfs.make_dir("C:\\DOWNLOADS")
	desk.vfs.write("C:\\DOWNLOADS\\" + Records.file_name(id), hack.file_text(id))


# ------------------------------------------------------------------ the back room, and being found out
func _setup_back_room() -> void:
	back_room = BackRoom.new()
	back_room.name = "BackRoom"
	add_child(back_room)
	back_room.setup(self)
	for side in ["booth", "hut"]:
		back_room.put_files_back(side)
	if guest:
		return
	if back_room.left_on:
		world.props.desktop.power_on(true)
	hack.warned.connect(_hospital_suspects)
	hack.found.connect(func(in_hut: bool): events.computer_found(in_hut))
	back_room.plant_sold.connect(func(in_hut: bool): events.computer_found(in_hut, true))


## Coins for a file or a letter (or gone from the drawer).
func paid_for_file(n: int) -> void:
	files_tonight += n
	money = maxi(0, money + n)
	hud.set_money(money)
	if n > 0:
		world.ambience.play_ui("ding", -14.0)
		if journal:
			journal.mark("file_sold")


## Host: the hospital's more suspicious than it was. This is how anybody finds out.
func _hospital_suspects(stage: int) -> void:
	if journal:
		journal.mark("noticed")
	await _wait(randf_range(4.0, 8.0))
	if ending:
		return
	if stage == 2:
		await _phone_call([NightThree.dale_pc()])
		if flags.get("dale_honest", false):
			flags.erase("dale_honest")
			hack.add_heat(-12.0)
			add_report("You told Dale you'd been on the hospital's computer.")
	elif stage == 3:
		while _in_call and not ending:
			await _wait(1.0)
		if ending:
			return
		_in_call = true   # (nobody else can ring for a second)
		_ring.play()
		Net.send("ring_once")
		await _wait(1.5)
		_ring.stop()
		_in_call = false
		hud.notify("The phone rang once, and stopped.", 5.0)


## This player started or stopped using the PC.
func _pc_use(on: bool) -> void:
	if guest:
		Net.request("pc", [on])
	else:
		_set_pc_owner(local_player_id if on else 0, local_player_id)


## Whoever started using the PC first owns it until they free it up. `who` is the player asking.
func _set_pc_owner(id: int, who := 1) -> void:
	if hack == null:
		return
	var before: int = hack.pc_owner
	if id == 0:
		if hack.pc_owner == who:
			hack.pc_owner = 0
	elif hack.pc_owner == 0:
		hack.pc_owner = id
	elif hack.pc_owner != id:
		Net.send_to(who, "pc_taken", [hack.pc_owner])   # someone got there first: sit them back
	if hack.pc_owner != before:
		Net.send("pc_owner", [hack.pc_owner])


func pc_owner() -> int:
	return hack.pc_owner if hack else 0


## Co-op: leaning in to the PC is only allowed when nobody else is using it.
func _may_zoom(it) -> bool:
	if events and events.hut_pc and it == events.hut_pc.crt_interact:
		var ho: int = events.hut_pc_owner
		if ho != 0 and ho != local_player_id:
			hud.notify_local("%s is using the old PC. You can watch the screen; it's yours once they sit back." % Net.label(ho), 4.0)
			return false
		return true
	if it != world.props.crt_interact:
		return true
	var o := pc_owner()
	if o != 0 and o != local_player_id:
		hud.notify_local("%s is using the PC. You can watch over their shoulder; it's yours once they sit back." % Net.label(o), 4.0)
		return false
	return true


## The risk of being caught goes up with each hacking action (0-100). At 100 the session is cut.
func add_risk(n: int) -> void:
	if n > 0 and Net.count() > 1:   # co-op: more guards, faster-rising risk (numbers still to tune)
		n = int(ceil(n * (1.0 + 0.25 * (Net.count() - 1))))
	risk = clampi(risk + n, 0, 100)
	_update_status()
	if risk >= 100 and hack and not hack.state.dead:
		hack.caught()
		hud.notify("SECURITY ALERT: the hospital has cut your session.", 6.0)


# ------------------------------------------------------------------ selectable dialog
func _setup_dialog() -> void:
	dialog = Dialog.new()
	dialog.name = "Dialog"
	dialog.say_fn = _dialog_say
	dialog.effect_fn = _apply_effect
	dialog.flag_fn = func(f: String) -> bool: return bool(flags.get(f, false))
	add_child(dialog)
	dialog.options_ready.connect(func(_nid, ents, owner_id, seconds):
		Net.send("choices", [ents, owner_id, seconds])
		hud.show_choices(ents, seconds, owner_id == local_player_id, _player_label(owner_id)))
	dialog.tick.connect(func(left: float, total: float):
		hud.update_choice_time(left, total)
		_choice_tick -= get_process_delta_time()
		if _choice_tick <= 0.0:
			_choice_tick = 0.2
			Net.send("choice_time", [left, total]))
	dialog.chosen.connect(func(_nid, _i, _o, _auto):
		Net.send("choices_hide")
		hud.hide_choices())
	if guest:
		hud.choice_picked.connect(func(i): Net.request("choice", [i]))
	else:
		hud.choice_picked.connect(func(i): dialog.submit_choice(i, local_player_id))


func _player_label(id: int) -> String:
	return "YOU" if id == local_player_id else (Net.label(id) if Net.active() else "P%d" % id)


## Plays a conversation (see dialog.gd). `owner_id` is whoever is talking: the player who opened the
## window or took the ID, answered the phone, or walked up to the NPC. Returns the result dictionary.
## `car`: whose window it's at. If they've been let in or sent off by the time it's their turn, nobody talks.
func talk(tree: Dictionary, owner_id := -1, car = null) -> Dictionary:
	if owner_id < 0:
		owner_id = local_player_id
	# Co-op: one guard at the window, another out with the officer. One conversation at a time.
	if dialog.active:
		_tell(owner_id, "(%s is talking to somebody. Give it a moment.)" % ("Someone" if dialog.talker == owner_id else _player_label(dialog.talker)), 4.0)
	while dialog.active:
		await _frame()
	if car != null and not _at_window(car):
		return {}
	var t := tree.duplicate()
	t["player"] = _player_label(owner_id)
	# Co-op: everyone who isn't in this conversation follows it in the small feed under the objectives.
	Net.send("talker", [owner_id])
	hud.overhearing = Net.active() and owner_id != local_player_id
	_talk_car = car
	var r: Dictionary = await dialog.run(t, owner_id)
	_talk_car = null
	Net.send("talker", [0])
	hud.overhearing = false
	return r


func _dialog_say(speaker: String, text: String, auto: bool, is_player: bool) -> void:
	if is_player:
		Net.send("say_player", [dialog.talker, text, auto])
		await hud.say_player(speaker, text, auto)
	else:
		await hud.say(speaker, text)


## Applies one dialog effect. Runs on the host only; the result is what everyone shares.
func _apply_effect(e: Dictionary) -> void:
	if e.has("flag"):
		flags[e.flag] = e.get("value", true)
	if e.has("coins"):
		dialog_coins += int(e.coins)
	if e.has("risk"):
		add_risk(int(e.risk))
	if e.has("note"):
		note_for(dialog.talker, str(e.note))


## Host: something gets written down in the notepad of the guard who heard it (`who`). Everybody has their own
## pad. What the journal makes of it is the team's.
func note_for(who: int, text: String) -> void:
	if who != local_player_id and Net.players.has(who):
		Net.send_to(who, "note", [text])
	else:                       # (us, or somebody who's since gone)
		jot(text)
	if journal:
		journal.learn(text)


## This guard's own notepad gets a line added to it (also if they've got it open).
func jot(text: String) -> void:
	notes += ("\n" if notes != "" else "") + text
	inspect.add_note(text)
	list_changed.emit()


# ------------------------------------------------------------------ end of the shift
## Waits for 07:00, then tells the player to turn off the PC and clock out (sign the logbook).
func _shift_over() -> void:
	while not NightClock.shift_over:
		await _frame()
	_shift_done = true
	hud.complete_objective("ids")
	hud.complete_objective("log")
	hud.complete_objective("shift")
	hud.complete_objective("notes")
	Net.send("chime")
	if Net.active():
		Net.send("hud", ["notify", ["07:00. The shift is over. %s clocks out for the team." % Net.label(1), 9.0]])
		hud.relay_paused = true   # the clock-out is the host's job (they press NEXT NIGHT too)
	var job: String = _pc_busy()       # (it can be left on to finish something off)
	hud.add_objective("pc", "Shut down the PC" + (", or leave it on to finish" if job != "" else ""))
	hud.add_objective("out", "Clock out: sign the logbook")
	world.ambience.strike(7)   # the church clock, over the canal
	world.props.logbook_interact.prompt = "Logbook (clock out)"
	if job != "":
		hud.notify("07:00. Your shift is over. The PC's still %s. Turn it off, or leave it on all day to finish." % job, 9.0)
		hud.say("", "(07:00. The shift is over. The PC's still %s.)" % job, 6.0)
	else:
		hud.notify("07:00. Your shift is over. Turn off the PC and clock out.", 9.0)
		hud.say("", "(07:00. The shift is over. Turn off the PC, then clock out in the logbook.)", 6.0)
	if _to_end == "report":   # (testing: straight to the end screen)
		return
	var desk = world.props.desktop
	while desk.is_on() and not _left_on:
		await _frame()
	_pc_off = true
	hud.complete_objective("pc")
	if not _left_on:
		hud.notify("PC off. Now clock out in the logbook.", 5.0)
		if roam and roam.outside:
			hud.notify_local("You're outside. Go back in through the door to sign the logbook.", 6.0)
		await clocked_out
	hud.complete_objective("out")
	world.ambience.play_ui("pen_sign", -10.0)
	await _wait(1.0)
	await _leave_booth()


## Get up, turn the light off by the door, and walk out. The door's sound plays as the
## night fades out (the end-of-shift screen takes over from there).
func _leave_booth() -> void:
	if roam:
		roam.finish()   # from here the door is the way home
	hud.set_look_left(false)
	if camera.state == camera.State.ZOOMED:
		camera.unzoom()
		await camera.zoom_changed
	if camera.state != camera.State.WALK:   # still at the desk: get up as before
		hud.add_objective("getup", "Get up from the desk")
		await hud.big_button("GET UP")
		hud.complete_objective("getup")
		inspect.close()
		world.booth.push_chair_back()
		world.ambience.play_at("chair_roll", world.booth.chair.global_position + Vector3(0, 0.3, 0), -8.0)
		await camera.stand_up()
	hud.set_look_left(false)
	hud.set_look_back(false)
	hud.set_crosshair(true)
	hud.add_objective("light", "Turn off the light (switch by the door)")
	hud.add_objective("leave", "Leave by the door behind you")
	hud.notify("{move} to walk, mouse to look, click or {use} to use.", 6.0)
	var booth = world.booth
	booth.door_interact.enabled = true
	booth.door_interact.prompt = "Leave  [E]"
	booth.door_interact.activated.connect(func():
		hud.notify("Press {use} to leave." if not booth.light_on else "Turn the light off first.", 3.0))
	booth.light_switch.activated.connect(func():
		world.ambience.play_at("light_switch", booth.light_switch.global_position, -4.0)
		if not booth.light_on:
			hud.complete_objective("light"))
	_leaving = true
	while true:
		await booth.door_interact.key_used
		if booth.light_on:
			hud.notify("Turn the light off first.", 3.0)
			continue
		break
	hud.complete_objective("leave")
	booth.door_interact.enabled = false
	camera.blocked = true
	hud.set_crosshair(false)
	# The door: latch, creak open (a breath of rain), then it bangs shut as everything fades.
	world.ambience.play_at("door_open_close", booth.door.global_position + Vector3(-0.4, 1.0, 0), -2.0, "Interior", 3.0)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(booth.door, "rotation:y", deg_to_rad(80.0), 1.2)
	tw.tween_interval(0.6)
	tw.tween_property(booth.door, "rotation:y", 0.0, 0.45).set_ease(Tween.EASE_IN)
	await _wait(0.5)


## Going home with the PC still on, to finish what it's doing (back_room.gd). It takes a second click.
var _left_on := false
var _leave_on_by := 0


func _pc_busy() -> String:
	return back_room.running("booth") if back_room else ""


func _on_logbook() -> void:
	if not _shift_done:
		if night >= 2 and not inspect.is_open:
			world.ambience.play_ui("book_open", -13.0)
			inspect.show_page("LOGBOOK  -  BOOTH 2  -  the last operator's notes", LOGBOOK_PAGE)
		else:
			hud.notify_local("Your shift isn't over yet.", 3.0)
	elif guest:
		hud.notify_local("%s clocks out for the team." % Net.label(1), 3.0)
	elif not _pc_off:
		var job := _pc_busy()
		if job == "":
			hud.notify_local("Shut down the PC before you clock out.", 4.0)
		elif Time.get_ticks_msec() < _leave_on_by:
			_left_on = true
		else:
			_leave_on_by = Time.get_ticks_msec() + 15000
			hud.notify_local("The PC's still %s. Click the logbook again to leave it on all day, or shut it down first." % job, 8.0)
	else:
		clocked_out.emit()


# ------------------------------------------------------------------ phone
## After the 3am car: Roy Kessler's wife, looking for him. She rings every night, and it's never the same
## call twice until night five, when there's nobody on the line but the rain.
func _kessler_call() -> Array:
	var let_in: bool = _kessler_res.get("decided", "") == "admitted"
	match night:
		1:
			return [
				["Woman", "Hello? Is that Booth 2? Lot C?"],
				["Woman", "I'm sorry to ring so late. It's Margaret Kessler. Roy's wife."],
				["Woman", "He hasn't been home since the twenty-ninth. The police say he just drove off. People do, they said."],
				["Woman", "But he rang me tonight. Just now. First time in two weeks."],
				["Woman", "He said he was back at work. He said the new lad let him in, and he'd parked in Row C." if let_in \
					else "He said he was at work, but the new lad wouldn't let him in. He said he'd wait."],
				["Woman", "He sounded so cold. Is he there? Can you go and look? ...Please?" if let_in \
					else "He said it's ever so cold, waiting. Is he out there? ...Can you see him?"],
				["", "(Before you can answer, she hangs up.)"]]
		2:
			return [
				["Margaret", "Hello? It's Margaret Kessler again. I'm sorry. I know what time it is."],
				["Margaret", "He's just rung. Same time as last night."],
				["Margaret", "He said you let him in. He said it's nice and quiet in Row C." if let_in \
					else "He said you wouldn't lift the barrier. He wasn't cross about it. He said he'll try again tomorrow."],
				["Margaret", "I asked him when he's coming home. He said, when the shift's over."],
				["", "(You can hear rain on the line. It isn't raining where she is, she says. Then she's gone.)"]]
		3:
			return [
				["Margaret", "It's only me. Margaret."],
				["Margaret", "I rang the police again. I told them he's in your car park. They said they'd walked round it and there's nobody there."],
				["Margaret", "He says the water's coming up round the wheels. Is it? Is it flooded, where you are?" if let_in \
					else "He says he's at your window every night. He says you look tired."],
				["Margaret", "I could hear him walking up and down. It sounded like he was walking in a puddle."],
				["", "(She waits for you to say something. Then she hangs up.)"]]
		4:
			return [
				["Margaret", "I won't keep you, love. I've left his dinner in the oven. Silly, isn't it?"],
				["Margaret", "He says I'm not to ring you any more. He says you've got enough on."],
				["Margaret", "He says there's room for one more in Row C." if let_in \
					else "He says he doesn't mind waiting. He says everybody comes out to look, in the end."],
				["Margaret", "You won't, will you? Go out and look? Promise me."],
				["", "(The line goes dead before you can promise.)"]]
	return [
		["", "(Nobody speaks. It sounds like rain on the roof of a car, a long way off.)"],
		["Margaret", "...Roy? Is that you?"],
		["", "(She hangs up.)"]]


## Dale on the complaints (single player): 5+ he's suspicious, 7+ he thinks it's Dave.
func _dale_reports_lines() -> Array:
	if Net.active():
		return []
	var n := SaveGame.reports()
	if n >= SaveGame.REPORTS_WARNING:
		return [["Dale", "One more thing. I've had %d complaints now. People's cars, opened up in my car park." % n],
			["Dale", "I've got footage, Dave. I know it's you. It stops tonight, or you're finished."]]
	if n >= SaveGame.REPORTS_SUSPICIOUS:
		return [["Dale", "Oh, and I've had %d complaints. Someone's been in people's boots." % n],
			["Dale", "Keep your eyes open out there, will you? ...You would tell me if it was you."]]
	return []


func _dale_call() -> Array:
	return [
		["Dale", "Dave? It's Dale. You got in alright, then. Roads are like rivers."],
		["Dale", "Hospital car park's still under water. Fourth night now, so you know the drill."],
		["Dale", "Their night lot come through our gate. They'll pull up on your left. Slide the window open, take the card."],
		["Dale", "Name on tonight's list, card in date. The list's in GateLog on the PC, same as the last few nights."],
		["Dale", "If they're good, type the reg into GateLog, then the green button lifts the barrier."],
		["Dale", "Not on the list, or the card's out of date? They don't come in. I don't care how nice they are."],
		["Dale", "Take your time with them, mind. Nobody gets in till you press that button."],
		["Dale", "And never mind the patrols while it's like this. Stay in the dry."],
		["Dale", "Facilities reckon the water'll be gone by Monday. Don't hold your breath."],
		["Dale", "Right. I'm off to bed. Don't ring me."],
	]


func _phone_call(lines: Array) -> void:
	while _in_call and not ending:   # one call at a time
		await _wait(1.0)
	if ending or _to_end != "":
		return
	_in_call = true
	_phone_ringing = true
	_phone_answered = false
	_ring.play()
	Net.send("ring", [true])
	hud.notify("The phone is ringing.", 4.0)
	while not _phone_answered and not ending and _to_end == "":
		await _frame()
	_ring.stop()
	Net.send("ring", [false])
	if not _phone_answered:   # the night's over: it can ring all it likes
		_phone_ringing = false
		_in_call = false
		return
	if Net.active() and _phone_owner != local_player_id:
		hud.notify_local("%s answered the phone." % Net.label(_phone_owner), 3.0)
	world.ambience.play_ui("handset_up", -9.0)
	_lift_handset(true)
	for l in lines:
		if _to_end != "":
			break
		if l is Dictionary:   # a conversation with replies: the person who answered the phone answers
			await talk(l, _phone_owner)
		else:
			await hud.say(l[0], l[1], -1.0, true)
	world.ambience.play_ui("handset_down", -9.0)
	_lift_handset(false)
	_in_call = false


func _on_phone(from_player := 1) -> void:
	if _phone_ringing and not _phone_answered:
		_phone_owner = from_player
		_phone_ringing = false
		_phone_answered = true


func _lift_handset(up: bool) -> void:
	hud.on_phone = up
	Net.send("handset", [up])
	var hs: Node3D = world.props.get_node_or_null("Phone/Handset")
	if hs == null:
		return
	var tw := create_tween()
	tw.tween_property(hs, "position:y", 0.3 if up else 0.085, 0.3)
	hs.visible = not up


# ------------------------------------------------------------------ a visitor
func _visitor(p: Dictionary) -> void:
	var bay: Vector3
	if p.has("bay"):
		bay = p.bay
	else:
		bay = Vector3.INF
	var car = VisitorCar.new()
	if bay == Vector3.INF:
		bay = _bay_pos(_take_bay(car))
	car.setup(world, p, bay)
	car.parked.connect(func(): _hook_boot(car._model, str(p.name)))
	car.name = "Visitor_" + p.reg.replace(" ", "")
	world.add_child(car)
	current = car
	net_cars[car.name] = car
	car.tree_exiting.connect(func(): net_cars.erase(car.name))
	Net.send("car_new", [int(p.get("idx", -1)), bay, car.name, p])   # the person too: night three's pool is random
	if _debug_skip:
		_debug_skip = false
		car._dist = car._stop_dist - 0.02
	var res := {"name": p.name, "reg": p.reg, "admit": p.admit, "decided": "", "checked": false, "why": p.get("why", "")}
	results.append(res)
	car.set_meta("res", res)
	if p.get("ghost", false):
		_kessler_res = res
	car.card_interact.activated.connect(func(): _on_card(car, p, res))
	car.plate_interact.activated.connect(func(): _on_plate(car, p))
	await car.arrived
	if camera.focus != world.booth.side_view:
		hud.notify("A car has pulled up at the side window.", 5.0)
	# Wait for the window to open. Knock now and then.
	var waited := 0.0
	var knocked := 0
	while not world.booth.side_is_open and car.state == "waiting":
		await _frame()
		waited += get_process_delta_time()
		if waited > 14.0 + knocked * 16.0 and knocked < 3:
			knocked += 1
			_knock()
			hud.say("", "(Knock knock on the side window.)", 2.5)
	_claim_talker(car, _window_opener)
	if journal and _at_window(car):
		journal.met(p)
	# The barrier can go up at any point in this: they stop talking and drive in.
	if _at_window(car):
		await _wait(0.6)
		for l in p.greet:
			if not _at_window(car):
				break
			await hud.say(_short(p), l)
		if back_room and _at_window(car):   # what's happened to them since somebody sold their file
			var extra: String = back_room.heard(p.name)
			if extra != "":
				await hud.say(_short(p), extra)
		# Night three on: some visitors have a conversation with replies instead of fixed lines.
		if _at_window(car) and p.has("convo"):
			await talk(p.convo, _talker_of(car), car)
			if p.get("baxter", false) and flags.get("baxter_scared", false) and events:
				SaveGame.set_story("baxter_met")
				_baxter_later()
		if _at_window(car) and p.get("hands", "") == "newsletter":
			_hand_newsletter(_short(p))
		if _at_window(car) and not res.checked:
			_car(car, "offer_card")
	# Until it drives in or reverses away. (It may have gone already: a car that's been sent off is freed.)
	while is_instance_valid(car) and car.state in ["waiting", "approach"]:
		await _frame()
	if p.get("ghost", false) and res.decided == "admitted":
		await _ghost_parks(car)
	while is_instance_valid(car) and not car.is_done():
		await _frame()
	current = null


## Still at the side window with nothing decided: not let in, not sent off.
func _at_window(car) -> bool:
	return is_instance_valid(car) and car.state == "waiting" and not car.has_meta("told")


## Baxter, scared at the window, goes to the payphone a little later: the next talk is out there.
func _baxter_later() -> void:
	await _wait(35.0)
	if not ending:
		events.baxter_outside(false, 240.0)


func _short(p: Dictionary) -> String:
	var n: String = p.name
	return n.split(" ")[0] if not n.begins_with("Dr") else n


## Whoever opens the window or takes the ID first owns the conversation with that visitor.
func _claim_talker(car, player_id: int) -> void:
	if not car.has_meta("talker"):
		car.set_meta("talker", player_id)


func _talker_of(car) -> int:
	return int(car.get_meta("talker", local_player_id))


func _on_card(car, p: Dictionary, res: Dictionary) -> void:
	if not _at_window(car) or inspect.is_open:
		return
	_claim_talker(car, local_player_id)
	_car(car, "take_card")
	world.ambience.play_ui("id_card", -13.0)
	res.checked = true
	var choice: String = await _show_card(p)
	await _card_choice(car, p, res, choice, local_player_id)


func _show_card(p: Dictionary) -> String:
	inspect.smudge = night >= 2 and Weather.rain > 0.3   # rain-soaked paperwork
	inspect.show_id(p, list_now, date_text, p.reg if night >= 2 else "", notes)
	return await inspect.closed


## What the guard holding the ID card decided (`from` is that player). Runs on the host.
func _card_choice(car, p: Dictionary, res: Dictionary, choice: String, from: int) -> void:
	if not _at_window(car):
		return   # the barrier went up meanwhile (that hands the card back)
	match choice:
		"refuse":
			_car(car, "return_card")
			res.decided = "refused"
			car.set_meta("told", "out")
			await hud.say(_short(p), p.refused)
			# (Unless the barrier's gone up while they were still grumbling: then they've been let in.)
			if is_instance_valid(car) and car.state == "waiting" and car.get_meta("told") == "out":
				_car(car, "reverse_out")
		"ok":
			# Handed back, but nothing is decided until the barrier goes up.
			_car(car, "return_card")
			_card_prompt(car, "Ask for the ID again")
			await hud.say(_short(p), p.ok)
			# (Raised before they'd pulled up? Then there's nothing to wait for.)
			if _at_window(car) and world.lot.gate.is_open and not car.card_with_guard and not inspect.is_open:
				_on_raise("ALREADY UP")
		_:
			# Kept hold of it to go and check something. The driver waits.
			_card_prompt(car, "Look at the ID card again")
			_tell(from, "You keep hold of the card. The driver waits.", 3.5)


## A car does something (offer_card, take_card, drive_in...): here, and on every guest's screen.
func _car(car, method: String) -> void:
	if not is_instance_valid(car):
		return
	Net.send("car", [car.name, method])
	car.call(method)


func _card_prompt(car, prompt: String) -> void:
	car.card_interact.prompt = prompt
	car.card_interact.enabled = true
	Net.send("car_prompt", [car.name, prompt])


func _knock() -> void:
	Net.send("knock")
	world.ambience.play_at("knock", world.booth.side_pane.global_position + Vector3(-0.05, 0, 0), -6.0)


func _term(text: String) -> void:
	Net.send("term", [text])
	world.props.terminal.add_log(text)


## A notice for one player (on their screen only).
func _tell(id: int, text: String, seconds := 4.0) -> void:
	if id == local_player_id:
		hud.notify_local(text, seconds)
	else:
		Net.send_to(id, "hud", ["notify", [text, seconds]])


func _on_plate(car, p: Dictionary) -> void:
	if inspect.is_open:
		return
	inspect.show_plate(p.reg)
	if car.has_meta("res"):
		car.get_meta("res")["plate_seen"] = true
	var choice: String = await inspect.closed
	if choice == "log":
		_open_log()


## The vehicle log clipboard under the side window: logs straight into GateLog.
func _open_log() -> void:
	if inspect.is_open:
		return
	var reg := ""
	if current != null and is_instance_valid(current) and current.state == "waiting":
		reg = current.person.reg
	world.ambience.play_ui("clipboard", -13.0)
	inspect.show_log(reg, log_list, date_text, log_entry, func(): return entries)
	await inspect.closed


# ------------------------------------------------------------------ the barrier
## Gate Control on the PC: exactly what the buttons do, from the desk.
func gate_from_pc(open: bool) -> void:
	if guest:
		Net.request("raise" if open else "lower", ["REMOTE"])
	elif open:
		_on_raise("REMOTE")
	else:
		_on_lower("REMOTE")


func _on_raise(from := "BOOTH") -> void:
	if from == "BOOTH":
		world.ambience.play_at("barrier_button", world.booth.raise_button.global_position, -6.0)
	var gate = world.lot.gate
	if not gate.is_open:
		gate.open()
		_term("GATE OPENED - " + from)
	var car = current
	# (Once is enough: a second press while they're finding first gear changes nothing.)
	if is_instance_valid(car) and car.state == "waiting" and car.get_meta("told", "") != "in":
		var res: Dictionary = car.get_meta("res")
		res.decided = "admitted"
		car.set_meta("told", "in")
		if _talk_car == car:
			dialog.stop()
		Net.send("close_inspect")
		if inspect.is_open:
			inspect.close("ok")
		if car.card_with_guard:
			_car(car, "return_card")
		_car(car, "retract_card")   # nothing more to look at: they're going in
		hud.say(_short(car.person), car.person.drive)
		await _wait(1.0)
		_car(car, "drive_in")
		_auto_close(car)


func _on_lower(from := "BOOTH") -> void:
	if from == "BOOTH":
		world.ambience.play_at("barrier_button", world.booth.lower_button.global_position, -6.0)
	var car = current
	if is_instance_valid(car) and not car.is_past_barrier() and (car.state == "entering" or car.get_meta("told", "") == "in"):
		return   # safety: won't drop on a car
	if world.lot.gate.is_open:
		world.lot.gate.close()
		_term("GATE CLOSED - " + from)


## The induction loop drops the barrier once the car is through.
func _auto_close(car) -> void:
	while is_instance_valid(car) and not car.is_past_barrier():
		await _frame()
	await _wait(1.5)
	if is_instance_valid(current) and current != car and current.state == "entering":
		return   # (the next one's already on its way under it: theirs will drop it)
	if world.lot.gate.is_open:
		world.lot.gate.close()


# ------------------------------------------------------------------ 3am
func _ghost_parks(car) -> void:
	while is_instance_valid(car) and not car.is_done():
		await _frame()
	Net.send("ghost", [car.name])
	await _ghost_fx(car)


func _lamps(level: float) -> void:
	for l in [world.lot.lamp] + world.lot.far_lamps:
		l.level = level


func _ghost_fx(car) -> void:
	await _wait(6.0)
	world.booth.force_flicker()
	await _wait(0.5)
	_lamps(0.0)
	world.booth.lane_flood.visible = false
	await _wait(1.2)
	if is_instance_valid(car):
		car.queue_free()
	world.booth.force_flicker()
	_lamps(1.0)
	world.booth.lane_flood.visible = true
	if not guest:
		_term("VEHICLE TKM 117 - NOT DETECTED")


# ------------------------------------------------------------------ end of night
## Scores the night. Coins: +1 for each correct car let in, -2 for each one let in who shouldn't
## have been, +3 if every car let in had its plate logged right (spaces in the reg don't matter).
func evaluate() -> Dictionary:
	var rows: Array = []
	var wrong: Array = []
	var earned := 0
	var right_in := 0
	var wrong_in := 0
	var admitted := 0
	var plates_ok := 0
	for r in results:
		var in_: bool = r.decided == "admitted"
		var key := _norm(r.reg)
		var logged := false
		for e in entries:
			if e.key == key:
				logged = true
		var delta := 0
		var verdict := ""
		if in_ and r.admit:
			delta = 1
			right_in += 1
			verdict = "let in - correct"
		elif in_ and not r.admit:
			delta = -2
			wrong_in += 1
			verdict = "let in - [color=#ff7060]should have been turned away[/color]"
			wrong.append("[color=#ff7060]You let in %s.[/color] %s" % [r.name, r.why])
		elif not in_ and not r.admit:
			verdict = "turned away - correct"
		else:
			verdict = "turned away - [color=#ff7060]they were allowed in[/color]"
			wrong.append("[color=#ffb060]You turned away %s,[/color] who was on the list with a card in date. (No coins lost, but they are stuck outside in the rain.)" % r.name)
		if in_ and not r.checked:
			wrong.append("[color=#ffb060]You let in %s without looking at their ID card.[/color]" % r.name)
		if in_:
			admitted += 1
			if logged:
				plates_ok += 1
			else:
				wrong.append("[color=#ffb060]The plate of %s's car (%s) was never logged correctly.[/color]" % [r.name, r.reg])
		earned += delta
		rows.append({"name": r.name, "delta": delta, "verdict": verdict})
	# Plates typed into GateLog that match no car at all.
	var real := {}
	for r in results:
		real[_norm(r.reg)] = true
	for e in entries:
		if not real.has(e.key):
			wrong.append("[color=#ffb060]You logged the plate '%s', which didn't match any car that came.[/color]" % e.reg)
	if night == 3:   # payroll's frozen: night three pays nothing (mistakes still cost)
		for r in rows:
			if int(r.delta) > 0:
				earned -= int(r.delta)
				r.delta = 0
		rows.append({"name": "Payroll", "delta": 0, "verdict": "frozen - no pay tonight"})
	if dialog_coins != 0:
		earned += dialog_coins
		rows.append({"name": "Conversations", "delta": dialog_coins, "verdict": "coins from what you said"})
	if world and world.booth.peak_wet > 0.75:
		wrong.append("[color=#ffb060]You left the side window open in the rain. The sill and floor were soaked; Dale noticed the puddle in the morning.[/color]")
	var bonus := BONUS_PLATES if admitted > 0 and plates_ok == admitted and night != 3 else 0
	var total := start_money + earned + bonus
	return {"rows": rows, "wrong": wrong, "earned": earned, "bonus": bonus, "total": total,
		"right_in": right_in, "wrong_in": wrong_in, "admitted": admitted, "plates_ok": plates_ok,
		"no_bonus": "(payroll's frozen)" if night == 3 else "",
		"start": start_money, "success": wrong_in == 0 and right_in > 0}


const NIGHT_WORDS := ["ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN"]


func _summary() -> void:
	if ending:   # (caught in the last minute: that's already starting the night again)
		return
	ending = true
	hud.clear_lines()
	inspect.close()
	if journal_ui and journal_ui.is_open:
		journal_ui.close()
	var ev := evaluate()
	_stash_carried()
	if sales_tonight > 0:
		ev.earned += sales_tonight
		ev.total += sales_tonight
		ev.rows.append({"name": "Baxter", "delta": sales_tonight, "verdict": "for what you sold him"})
	if files_tonight != 0:
		ev.earned += files_tonight
		ev.total += files_tonight
		ev.rows.append({"name": "The back room", "delta": files_tonight, "verdict": "for what you found out"})
	if back_room:
		back_room.overnight()
	if Net.active():   # co-op: the team's quota is what tonight brought in (4 coins, +2 every 3 nights)
		ev["quota"] = [4 + 2 * int(maxi(0, night - 3) / 3), ev.earned + ev.bonus]
	if spent_tonight > 0:
		ev.earned -= spent_tonight
		ev.total -= spent_tonight
		ev.rows.append({"name": "Nite Stop", "delta": -spent_tonight, "verdict": "what you bought"})
	if not Net.active():   # survival meters, reports and risk are single player
		ev["meters"] = SaveGame.meters().duplicate()
		ev["reports"] = SaveGame.reports()
		ev["risk"] = risk
	money = ev.total
	_term("SHIFT REPORT: WAGES %+d" % (ev.earned + ev.bonus))
	var word: String = NIGHT_WORDS[night - 1] if night <= NIGHT_WORDS.size() else str(night)
	hud.visible = false
	var es = EndScreen.new()
	add_child(es)
	var settle := func(coins):
		for u in es.bought_upgrades():
			SaveGame.add_upgrade(u)
		SaveGame.finish_night(coins, ev.earned + ev.bonus, es.skipped_bills(), risk if not Net.active() else -1)
	es.saved_quit.connect(func(coins):
		settle.call(coins)
		get_tree().quit())
	es.next_night.connect(func(coins):
		settle.call(coins)
		Net.ready_ids = {1: true}
		Net.send("next_night", [coins, SaveGame.night()])
		_restart())
	es.start_again.connect(func():
		if es.lost_reason == "QUOTA MISSED":   # co-op: the team plays tonight again
			SaveGame.undo_night()
			SaveGame.set_progress(start_money, night)
			Net.ready_ids = {1: true}
			Net.send("next_night", [start_money, night])
			_restart()
			return
		if es.lost_reason == "CAUGHT" and not Net.active():
			# Caught: tonight starts again, but Dale's reports (the suspicion) stay.
			SaveGame.undo_night()
			SaveGame.data["risk"] = 50
			SaveGame.set_progress(start_money, night)
			_restart()
			return
		if not Net.active() and SaveGame.slot != 0:
			SaveGame.new_game(SaveGame.slot, false)   # a fresh start: meters, reports and risk reset
		SaveGame.set_progress(START_MONEY, 1)
		if Net.active():   # night one isn't a co-op night: everyone else goes back to the title screen
			Net.send("ended", ["The host started again from night one."])
			await _wait(0.3)
			Net.leave()
		_restart())
	es.show_night(ev, "END OF NIGHT %s" % word, date_short, _dale_note(ev))
	Net.send("report", [ev, "END OF NIGHT %s" % word, date_short, _dale_note(ev)])
	if night == 2 and not SaveGame.data.get("coop_unlocked", false):
		SaveGame.data["coop_unlocked"] = true
		await _wait(6.0)
		es.show_unlock("CO-OP UNLOCKED", "From night three you'll be leaving the hut: boot checks, patrols and more.\nA second guard can join you for those nights.")


## One line from Dale about the night: the worst thing that went wrong, or a nod.
func _dale_note(ev: Dictionary) -> String:
	return "Dale: \"%s\"" % _dale_says(ev)


func _dale_says(_ev: Dictionary) -> String:
	var let_in := ""
	var sent_off := ""
	var unseen := ""
	var no_plate := ""
	var keys := {}
	for e in entries:
		keys[e.key] = true
	for r in results:
		var in_: bool = r.decided == "admitted"
		if in_ and not r.admit and let_in == "":
			let_in = r.name
		elif in_ and not r.checked and unseen == "":
			unseen = r.name
		elif in_ and not keys.has(_norm(r.reg)) and no_plate == "":
			no_plate = r.reg
		elif not in_ and r.admit and sent_off == "":
			sent_off = r.name
	if let_in == "R. Kessler":
		return "I've got 'Kessler' let in here at gone three. If that's a joke, Dave, it's not funny."
	if let_in != "":
		return "Who let %s in? That's what the list's for, Dave. That's coming out of your money." % let_in
	if sent_off != "":
		return "%s rang me from the road, wet through. They were on the list, Dave. Read the list." % sent_off
	if unseen != "":
		return "You waved %s through without looking at the card. Look at the cards, Dave." % unseen
	if no_plate != "":
		return "There's a car in my car park with no plate in the log. %s. Write them down, Dave." % no_plate
	var real := {}
	for r in results:
		real[_norm(r.reg)] = true
	for e in entries:
		if not real.has(e.key):
			return "Who's %s when they're at home? No car like that came in. Type them right, Dave." % e.reg
	if world and world.booth.peak_wet > 0.75:
		return "There's a puddle on my floor. Shut the side window when it's raining, Dave."
	return ["Not bad, Dave. Same again tonight.", "No complaints. Don't let it go to your head.", "All present and correct. Get some sleep, Dave."][night % 3]


func _load_progress() -> void:
	SaveGame.ensure_slot()
	SaveGame.begin_night()
	start_money = SaveGame.coins()
	night = SaveGame.night()
	money = start_money
	if not Net.active():
		risk = SaveGame.risk()
	_update_status.call_deferred()


# ------------------------------------------------------------------ car boots (night three on)
## Boots hold real things (scripts/world/boot_items.gd). Take one: it adds to your risk and takes up
## space in your hands (CARRY_SLOTS). Drop them in the storage crate in the hut. At the end of the night
## the man by the payphone buys everything you've stored (or are still carrying).
const CARRY_SLOTS := 3
## Some owners' boots are known from what they say at the window (night three).
const KNOWN_BOOTS := {"Michael Adeyemi": ["guitar"], "Dr Helen Marsh": ["camera", "shopping"]}
var carrying: Array = []    ## item ids in your hands
var sales_tonight := 0     ## coins from the buyer tonight (on the end-of-shift pay list)
const StashPanel := preload("res://scripts/ui/stash_panel.gd")
const PersonModel := preload("res://scripts/world/person_model.gd")
var _stash_ui: CanvasLayer
var buyer: Node3D           ## the man by the payphone, while he's here
var _crate_busy := false


## Every car you can walk up to gets a boot (lot cars, the evening shift's, tonight's arrivals).
func _hook_boot(model: CarModel, owner_name: String) -> void:
	if night < 3 or model == null:
		return
	model.boot_owner = owner_name
	var it := model.add_boot()
	if not it.activated.is_connected(_open_boot):
		it.activated.connect(_open_boot.bind(model))
		it.key_used.connect(_close_boot.bind(model))
	_setup_crate()


## The same car always has the same things in its boot (known owners have what they said).
func _boot_contents(model: CarModel) -> Array:
	if KNOWN_BOOTS.has(model.boot_owner):   # (less whatever you've already had out of it on another night)
		var gone: Array = SaveGame.story("taken_from", {}).get(model.boot_owner, [])
		return KNOWN_BOOTS[model.boot_owner].filter(func(id): return not gone.has(id))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(model.get_path()) + str(night))
	if model.is_van():   # a van: four or five good things (and a lot of risk)
		var loot: Array = BootItems.VAN_LOOT.duplicate()
		var outv := []
		for k in 4 + rng.randi() % 2:
			outv.append(loot.pop_at(rng.randi() % loot.size()))
		return outv
	var ids: Array = BootItems.ITEMS.keys()
	var out := []
	for i in [0, 1, 1, 2, 2, 3, 3, 4, 5][rng.randi() % 9]:   # up to 5, usually 1-3
		var id: String = ids[rng.randi() % ids.size()]
		if not out.has(id):
			out.append(id)
	if events:   # the radio car (co-op, night six on): a CB set in the boot
		out = (out.slice(0, 3) if events.boot_extra(model).size() > 0 else out) + events.boot_extra(model)
	return out


func _slots(ids: Array) -> int:
	var n := 0
	for id in ids:
		n += int(BootItems.info(id)[3])
	return n


func _update_carry() -> void:
	if carrying.is_empty():
		hud.set_carry("")
		return
	var names := []
	for id in carrying:
		names.append(_bare(str(BootItems.info(id)[0])))
	hud.set_carry("CARRYING: %s  (%d/%d)" % [", ".join(names), _slots(carrying), CARRY_SLOTS])


## "a guitar in a hard case" -> "guitar in a hard case"
func _bare(name: String) -> String:
	return name.trim_prefix("a ").trim_prefix("an ")


const VAN_RISK := 1.6        ## a van's things add this much more risk (and you never get away clean)
const CLEAN_CHANCE := {1: 0.7, 2: 0.4}   ## took 1 or 2 things, shut the boot and walked off: the risk may never land
const LEFT_OPEN_RISK := 20   ## walking off and leaving a boot open: the owner rings in, and this on top
const CAUGHT_DIST := 9.0     ## the police this close while you're looking into a boot: caught


## Boots in co-op go through the host: whoever opens, closes or takes from one asks the host, and
## everyone sees the same lid, the same things and the same risk. A boot is named so every machine
## finds the same car: "lot:N" (parked all night), "leaver:N" (evening staff), or a visitor's car name.
func _boot_key(model: CarModel) -> String:
	var i: int = world.lot.cars.find(model)
	if i >= 0:
		return "lot:%d" % i
	for k in _leavers.size():
		if is_instance_valid(_leavers[k]) and _leavers[k]._model == model:
			return "leaver:%d" % k
	for nm in net_cars:
		var c = net_cars[nm]
		if is_instance_valid(c) and c._model == model:
			return "car:" + str(nm)
	return ""


## Whose car this is, if it's somebody the journal knows (a visitor tonight).
func _boot_owner(model: CarModel) -> String:
	var key := _boot_key(model)
	if key.begins_with("car:"):
		var c = net_cars.get(key.substr(4))
		if c != null and is_instance_valid(c):
			return str(c.person.get("name", ""))
	return ""


func _boot_model(key: String) -> CarModel:
	if key.begins_with("lot:"):
		var i := int(key.substr(4))
		return world.lot.cars[i] if i < world.lot.cars.size() else null
	if key.begins_with("leaver:"):
		var k := int(key.substr(7))
		return _leavers[k]._model if k < _leavers.size() and is_instance_valid(_leavers[k]) else null
	if key.begins_with("car:"):
		var c = net_cars.get(key.substr(4))
		return c._model if c != null and is_instance_valid(c) else null
	return null


## Click a boot: open it (a closed one), or look down into it (an open one: the camera does that).
func _open_boot(model: CarModel) -> void:
	if roam == null or not roam.outside:
		hud.notify_local("You'd have to go outside for that.", 3.0)
		return
	if model.boot_open:
		return
	if not SaveGame.has_upgrade("boot_wedge"):
		hud.notify_local("Locked. You'd need a boot wedge (buy one at the end of a shift).", 4.0)
		hud.tip("boot_wedge", "Boots can be opened with a boot wedge. Buy one on the end-of-shift screen; it arrives the next night. Owners notice, and they complain to Dale.")
		return
	if guest:
		Net.request("boot_open", [_boot_key(model)])
	else:
		_host_open_boot(model, local_player_id)


## How many guards (anyone, the host included) are standing within r metres of a point outside.
func _guards_at(p: Vector3, r: float) -> int:
	var n := 0
	if roam and roam.outside and Vector2(camera.global_position.x - p.x, camera.global_position.z - p.z).length() < r:
		n += 1
	var coop = get_tree().root.find_child("Coop", true, false)
	if coop:
		n += coop.guards_near(p, r)
	return n


## Host: guard `who` opens a boot.
func _host_open_boot(model: CarModel, who: int) -> void:
	if model == null or model.boot_open:
		return
	# Co-op: a van's back doors need two of you (one keeps watch and holds the doors).
	if Net.active() and model.is_van() and not model.has_meta("opened") and _guards_at(model.global_position, 4.0) < 2:
		_tell(who, "The van's back doors are heavy and right under the lights. You need another guard here with you.", 5.0)
		if who == local_player_id:
			hud.tip("van_two", "Vans carry the best stuff, but in co-op it takes two: get another guard to the back of the van with you.")
		return
	var first := not model.has_meta("opened")
	if journal:
		journal.mark("boot")
	var ids: Array = []
	if first:
		model.set_meta("opened", true)
		model.set_meta("pending", 0)
		model.set_meta("taken", 0)
		if night == 3:   # night three: nobody's noticed yet. Dale brings it up in tomorrow's call.
			SaveGame.set_story("boots_last_night", int(SaveGame.story("boots_last_night", 0)) + 1)
		ids = _boot_contents(model)
		if ids.is_empty():
			_tell(who, "Nothing in here but a spare tyre and a wet blanket.", 3.5)
	_show_boot_open(model, ids, first)
	Net.send("boot_open", [_boot_key(model), ids, first])
	if first:
		_watch_boot(model)


## Everyone: the lid goes up (and the first time, the things inside are laid out, the same on every
## machine).
func _show_boot_open(model: CarModel, ids: Array, first: bool) -> void:
	world.ambience.play_at("boot_open", model.global_position, -8.0, "Outside", 4.0)
	model.open_boot_lid()
	model.boot_interact.zoom_marker = model.boot_view   # click it again to look in
	model.boot_interact.prompt = ("Look in the back" if model.is_van() else "Look in the boot") + "   (E: close it)"
	if first and not ids.is_empty():
		_spawn_boot_items(model, ids)
	_boot_items_enabled(model, true)
	if roam and roam.outside and Vector2(camera.global_position.x - model.global_position.x, camera.global_position.z - model.global_position.z).length() < 4.0:
		hud.tip("boot_look", "Click the open boot to look down into it, and click things to take them. Right click to step back, {use} to close it. Close it and walk away and you might get away clean.")


func _spawn_boot_items(model: CarModel, ids: Array) -> void:
	var models := []
	for id in ids:
		models.append(BootItems.make(id))
	model.place_in_boot(models)
	model.set_meta("items", models)
	var scan: bool = SaveGame.has_upgrade("boot_scanner")
	for i in ids.size():
		var id: String = ids[i]
		var m: Node3D = models[i]
		m.add_to_group("boot_item")
		m.set_meta("id", id)
		var it := Interactable.new()
		it.outdoor = true   # used from the car park
		var d: Array = BootItems.info(id)
		var rk := _item_risk(model, id)
		it.prompt = "Take %s  (+%d%% risk if it's missed)%s" % [_bare(str(d[0])), rk, "  BIG" if BootItems.is_big(id) else ""]
		it.add_box(Vector3(0.6, 0.4, 0.6), Vector3(0, 0.15, 0))
		m.add_child(it)
		it.activated.connect(_on_take.bind(model, i, id))
		if scan:   # the BootScan gadget: a price over everything
			var tag := Label3D.new()
			tag.text = "%dc" % int(d[1])
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.no_depth_test = true
			tag.fixed_size = true
			tag.pixel_size = 0.0012
			tag.font_size = 22
			tag.outline_size = 6
			tag.modulate = Color(0.5, 1.0, 0.55)
			tag.position = Vector3(0, 0.3, 0)
			m.add_child(tag)


## Clicked something in a boot: there must be room in this guard's hands (they're each their own).
func _on_take(model: CarModel, i: int, id: String) -> void:
	if _slots(carrying) + int(BootItems.info(id)[3]) > CARRY_SLOTS:
		hud.notify_local("Your hands are full. Drop things in the storage crate in the hut first.", 4.0)
		return
	if guest:
		Net.request("boot_take", [_boot_key(model), i])
	else:
		_host_take(model, i, local_player_id)


## Host: guard `who` takes item i from a boot (if nobody beat them to it). The risk is the team's.
func _host_take(model: CarModel, i: int, who: int) -> void:
	var items: Array = model.get_meta("items", [])
	if i < 0 or i >= items.size() or not is_instance_valid(items[i]):
		return
	var ids_left := []
	var id := ""
	for k in _boot_ids(model):
		ids_left.append(k)
	id = ids_left[i] if i < ids_left.size() else ""
	if id == "":
		return
	_remove_boot_item(model, i)
	Net.send("boot_item_gone", [_boot_key(model), i])
	if KNOWN_BOOTS.has(model.boot_owner):
		var had: Dictionary = SaveGame.story("taken_from", {})
		had[model.boot_owner] = had.get(model.boot_owner, []) + [id]
		SaveGame.set_story("taken_from", had)
	if journal:
		journal.took(_boot_owner(model), str(BootItems.info(id)[0]))
	if who == local_player_id:
		_took(id)
	else:
		Net.send_to(who, "boot_took", [id])
	if model.get_meta("resolved", false):   # (after the fact: straight on)
		add_risk(_item_risk(model, id))
		return
	model.set_meta("gone", model.get_meta("gone", []) + [id])
	model.set_meta("pending", int(model.get_meta("pending", 0)) + _item_risk(model, id))
	model.set_meta("taken", int(model.get_meta("taken", 0)) + 1)


func _boot_ids(model: CarModel) -> Array:
	var out := []
	for m in model.get_meta("items", []):
		out.append(m.get_meta("id", "") if is_instance_valid(m) else "")
	return out


func _remove_boot_item(model: CarModel, i: int) -> void:
	var items: Array = model.get_meta("items", [])
	if i >= 0 and i < items.size() and is_instance_valid(items[i]):
		items[i].queue_free()
		world.ambience.play_at("item_take", model.global_position, -8.0, "Outside", 2.0)


## This guard now has it in their hands.
func _took(id: String) -> void:
	var d: Array = BootItems.info(id)
	carrying.append(id)
	_update_carry()
	hud.notify_local("You took %s.%s" % [d[0], "  It's big: it takes 2 spaces and won't hide under the desk." if BootItems.is_big(id) else ""], 3.5)


func _item_risk(model: CarModel, id: String) -> int:
	var rk: int = int(BootItems.info(id)[2])
	return int(round(rk * VAN_RISK)) if model.is_van() else rk


func _boot_items_enabled(model: CarModel, on: bool) -> void:
	for c in model.get_children():
		if c.is_in_group("boot_item"):
			for it in c.get_children():
				if it is Interactable:
					it.enabled = on


## E on an open boot: shut it (a clunk when it lands).
func _close_boot(model: CarModel) -> void:
	if not model.boot_open:
		return
	if guest:
		Net.request("boot_close", [_boot_key(model)])
		return
	Net.send("boot_close", [_boot_key(model)])
	_show_boot_close(model)


## Everyone: the lid comes down (anyone looking in steps back first).
func _show_boot_close(model: CarModel) -> void:
	if not model.boot_open:
		return
	if camera.focus == model.boot_interact:
		camera.unzoom()
	_boot_items_enabled(model, false)
	var t := model.close_boot_lid()
	model.boot_interact.zoom_marker = null
	model.boot_interact.prompt = "Open boot"
	await _wait(t)
	world.ambience.play_at("boot_close", model.global_position, -6.0, "Outside", 4.0)


## Keeps an eye on an opened boot: the police catching you looking in, and what happens when you
## walk away from it (left open: the owner rings in; shut: you might get away clean).
func _watch_boot(model: CarModel) -> void:
	while not ending and is_instance_valid(model):
		await _wait(0.25)
		if not is_instance_valid(model) or model.get_meta("resolved", false):   # (the owner's been, or driven off in it)
			return
		if events and events.owners.car == model:     # (they're on their way back to it: it's up to what they see)
			continue
		# Everyone's walked away from it (in co-op, every guard) before it counts.
		if _guards_at(model.global_position, 10.0) > 0:
			continue
		var pending: int = int(model.get_meta("pending", 0))
		var taken: int = int(model.get_meta("taken", 0))
		if model.boot_open:
			model.set_meta("resolved", true)
			add_risk(pending + LEFT_OPEN_RISK)
			_in_the_paper(model, true)
			if night >= 4:
				add_report("You left %s boot wide open." % (model.boot_owner + "'s" if model.boot_owner != "" else "a"))
			_owner_rings(model)
			return
		if taken == 0:
			if model.boot_open == false:   # opened, nothing taken, shut again: nobody will ever know
				model.set_meta("resolved", true)
				return
			continue
		model.set_meta("resolved", true)
		var clean: float = 0.0 if model.is_van() else float(CLEAN_CHANCE.get(taken, 0.0))
		if randf() < clean:
			hud.notify("You got away clean: nobody will miss what you took. (No risk.)", 4.5)
		else:
			add_risk(pending)
			_in_the_paper(model, false)
			hud.notify("Someone's going to miss what you took. (+%d%% risk)" % pending, 4.5)
			if night >= 4:
				add_report("%s will notice someone's been in their boot." % (model.boot_owner if model.boot_owner != "" else "Someone"))
		return


## Somebody noticed: it'll be in tomorrow's Gazette. (Get away clean and it won't.)
func _in_the_paper(model: CarModel, open: bool) -> void:
	Gazette.record({"k": "theft", "who": model.boot_owner, "van": model.is_van(), "ids": model.get_meta("gone", []), "open": open})


## A boot left wide open: its owner comes out, sees it, and rings the booth.
func _owner_rings(model: CarModel) -> void:
	hud.notify("You left a boot wide open...", 4.0)
	await _wait(20.0)
	if ending:
		return
	var who: String = model.boot_owner if model.boot_owner != "" else "a man from Ward 4"
	await _phone_call([["Caller", "Is that the car park? This is %s. My boot's wide open. Somebody's been in it!" % who],
		["Caller", "What are you even there for? I'm ringing the police."]])


## The night after boots were opened: the owners have noticed, and Dale mentions it at the start of his
## call. He doesn't suspect Dave yet.
func _dale_boots_lines() -> Array:
	var n: int = int(SaveGame.story("boots_last_night", 0))
	if n <= 0:
		return []
	SaveGame.set_story("boots_last_night", 0)
	return [["Dale", "Had calls this morning. %s been gone through on your lot last night." % ("Somebody's boot's" if n == 1 else "%d cars' boots have" % n)],
		["Dale", "Keep an eye out for stolen goods, will you? Anyone hanging round the cars, ring me."],
		["Dale", "Not blaming you. Just... eyes open."]]


## (Kept for old test hooks.) Take a thing straight into this guard's hands.
func _take_item(id: String, m: Node3D, model: CarModel = null) -> void:
	var d: Array = BootItems.info(id)
	if _slots(carrying) + int(d[3]) > CARRY_SLOTS:
		hud.notify("Your hands are full. Drop things in the storage crate in the hut first.", 4.0)
		return
	carrying.append(id)
	if is_instance_valid(m):
		m.queue_free()
	world.ambience.play_at("item_take", camera.global_position, -9.0, "Outside", 2.0)
	_update_carry()
	if model == null or model.get_meta("resolved", false):   # (after the fact: straight on)
		add_risk(int(d[2]))
		hud.notify("You took %s. (+%d%% risk)" % [d[0], d[2]], 3.5)
		return
	var rk := _item_risk(model, id)
	model.set_meta("pending", int(model.get_meta("pending", 0)) + rk)
	model.set_meta("taken", int(model.get_meta("taken", 0)) + 1)
	hud.notify("You took %s.%s" % [d[0], "  It's big: it takes 2 spaces and won't hide under the desk." if BootItems.is_big(id) else ""], 3.5)


# ------------------------------------------------------------------ the crate, the buyer, inspections
## The storage crate in the hut (night three on): up to 10 things, kept between nights. Stolen things
## wait in it until the buyer turns up; story things can live there too. Hide it under the desk when
## the area supervisor's van pulls up, or he'll find what's in it.
func _setup_crate() -> void:
	if world.booth.storage_node != null or night < 3:
		return
	world.booth.build_storage()
	world.booth.storage_interact.activated.connect(_open_crate)
	world.booth.set_crate_hidden(SaveGame.crate_hidden(), false)
	world.booth.show_crate(SaveGame.stash())
	_stash_ui = StashPanel.new()
	add_child(_stash_ui)


func _open_crate() -> void:
	if roam and roam.outside:
		return
	await _use_box(false)


## Someone's got the crate open, or Baxter's going through what's in it.
func crate_in_use() -> bool:
	return _crate_busy or (events != null and events._baxter_busy)


## Testing menu: puts things in the crate, on top of whatever's there. Returns the names of what went in.
func fill_crate(ids: Array) -> Array:
	var stash: Array = SaveGame.stash().duplicate()
	var put := []
	for id in ids:
		if not stash.has(id) and _slots(stash) + _slots([id]) <= SaveGame.CRATE_SIZE:
			stash.append(id)
			put.append(_bare(str(BootItems.info(id)[0])))
	SaveGame.set_stash(stash)
	world.booth.show_crate(stash)
	crate_sync()
	return put


## The old hut's box (from the car park, once you're in the hut).
func open_hut_box() -> void:
	if roam == null or not roam.outside:
		return
	await _use_box(true)


## Take things out of / put things in the booth's crate (`hut` false) or the old hut's box.
func _use_box(hut: bool) -> void:
	if _crate_busy or _stash_ui == null:
		return
	_crate_busy = true
	camera.blocked = true
	while true:
		var stash: Array = (SaveGame.hut_stash() if hut else SaveGame.stash()).duplicate()
		var a: Dictionary
		if hut:
			a = await _stash_ui.crate(stash, carrying, false, CARRY_SLOTS - _slots(carrying), "THE OLD HUT'S BOX", false)
		else:
			a = await _stash_ui.crate(stash, carrying, world.booth.crate_hidden, CARRY_SLOTS - _slots(carrying))
		match str(a.act):
			"take":
				carrying.append(stash[a.i])
				stash.remove_at(a.i)
			"put":
				if _slots(stash) + _slots([carrying[a.i]]) <= SaveGame.CRATE_SIZE:
					stash.append(carrying[a.i])
					carrying.remove_at(a.i)
			"put_all":   # everything that fits (big things take two spaces)
				for id in carrying.duplicate():
					if _slots(stash) + _slots([id]) <= SaveGame.CRATE_SIZE:
						stash.append(id)
						carrying.erase(id)
			"hide", "unhide":
				world.booth.set_crate_hidden(a.act == "hide")
				SaveGame.set_crate_hidden(a.act == "hide")
				world.ambience.play_at("crate_slide", world.booth.storage_node.global_position, -6.0)
			_:
				break
		if hut:
			SaveGame.set_hut_stash(stash)
			if events:
				events.show_hut_box(stash)
			hut_box_sync()
		else:
			SaveGame.set_stash(stash)
			world.booth.show_crate(stash)
			crate_sync()
		_update_carry()
		if a.act not in ["hide", "unhide"]:
			world.ambience.play_ui("item_drop" if str(a.act).begins_with("put") else "item_take", -12.0)
	camera.blocked = false
	_crate_busy = false


## Co-op: the hut's box is the team's too (the host's save).
func hut_box_sync() -> void:
	if guest:
		Net.request("hutbox_set", [SaveGame.hut_stash()])
	elif Net.active():
		Net.send("n3_hutbox", [SaveGame.hut_stash()])


func _hut_box_in(stash: Array) -> void:
	SaveGame.set_hut_stash(stash)
	if events:
		events.show_hut_box(stash)


## Co-op: what the team has bought (boot wedge, pick lock, vehicle log...) is the host's; everyone has it.
func send_upgrades() -> void:
	Net.send("upgrades", [SaveGame.data.get("upgrades", {})])


## Co-op: the crate is the team's, kept in the host's save. The host tells everyone what's in it;
## a guest changes their copy and sends it to the host.
func crate_sync() -> void:
	if guest:
		Net.request("crate_set", [SaveGame.stash(), SaveGame.crate_hidden()])
	elif Net.active():
		Net.send("n3_crate", [SaveGame.stash(), SaveGame.crate_hidden()])


func _crate_in(stash: Array, hidden: bool) -> void:
	SaveGame.set_stash(stash)
	if hidden != world.booth.crate_hidden:
		world.booth.set_crate_hidden(hidden)
	SaveGame.set_crate_hidden(hidden)
	world.booth.show_crate(stash)


## A guest haggling with Baxter: draw what the host says is going on, and send back what they press.
func guest_haggle(view: Dictionary) -> void:
	if _stash_ui == null:
		Net.request("n3_haggle_do", ["walk", null])
		return
	camera.blocked = true
	_face_baxter()
	if not _stash_ui.haggled.is_connected(_guest_haggled):
		_stash_ui.haggled.connect(_guest_haggled)
	_stash_ui.haggle(view)
	hud.voice_only("Baxter", view.say)


func _face_baxter() -> void:
	if not _stash_ui.haggling() and is_instance_valid(events.baxter):
		camera.turn_to(events.baxter.global_position, -0.33)


func _guest_haggled(what: String, arg) -> void:
	Net.request("n3_haggle_do", [what, arg])


func guest_haggle_end() -> void:
	if _stash_ui:
		_stash_ui.end_haggle()
	hud.voice_stop()
	camera.blocked = false


## End of the night: anything still in your hands goes in the crate (if there's room).
func _stash_carried() -> void:
	if carrying.is_empty():
		return
	if guest:   # the host puts it in the crate (each guest sending their own copy would undo the others')
		Net.request("crate_add", [carrying.duplicate()])
		carrying.clear()
		return
	var stash: Array = SaveGame.stash().duplicate()
	var lost := 0
	for id in carrying:
		if _slots(stash) + _slots([id]) <= SaveGame.CRATE_SIZE:
			stash.append(id)
		else:
			lost += 1
	carrying.clear()
	SaveGame.set_stash(stash)
	crate_sync()
	if lost > 0:
		_term("%d ITEM(S) LEFT BEHIND - CRATE FULL" % lost)


## The buyer turns up at the payphone some nights (night three on) and waits a few minutes.
func _run_buyer() -> void:
	# Once you've talked to him at the window he's out by the back fence on later nights: selling if
	# you've done a deal, or still waiting to hear you out if you missed him (or told him to forget it).
	var deal: bool = SaveGame.story("baxter_deal")
	if night < 4 or Net.active() and not Net.is_host() or not (deal or SaveGame.story("baxter_met")):
		return
	await _wait(randf_range(150.0, 330.0))
	if ending:
		return
	events.baxter_outside(deal)


## Haggle with Baxter over what's in the crate (scripts/story/haggle.gd). `who` does the talking: in co-op the
## crate is the team's (the host's), and a guest gets the panel on their own screen. Returns the coins made.
signal haggle_reply(from: int, what: String, arg)
const HAGGLE_WAIT := 90.0     ## seconds a guard in a co-op game can stand there saying nothing


func sell_from_crate(speaker: String, who := -1) -> int:
	if who < 0:
		who = local_player_id
	var h = events.haggle
	if SaveGame.stash().filter(func(id): return not BootItems.is_story(id)).is_empty():   # (hidden or not: hiding is for the police)
		await hud.say(speaker, "Nothing? Bring it from your crate, then. I'm not hanging about all night.", 3.5)
		return 0
	if h.stage != "show":
		h.again()
	var last := ""
	while h.stage in ["show", "talk"]:
		var view: Dictionary = h.view(SaveGame.stash())
		if h.say != last:
			_overheard(who, speaker, h.say)
			last = h.say
		var a: Array = await _haggle_turn(who, view)
		match str(a[0]):
			"copper":
				h.stage = "gone"
				h.say = h.COPPER
			"quiet":
				h.stage = "gone"
				h.say = "You've gone quiet. Never mind."
			"show":
				var ids := []
				var stash: Array = SaveGame.stash()
				for i in (a[1] if a[1] is Array else []):
					if int(i) >= 0 and int(i) < stash.size():
						ids.append(stash[int(i)])
				h.act("show", ids)
			_:
				if a[0] == "ask":
					_overheard(who, Net.label(who), "%d." % int(a[1]), true)
				h.act(str(a[0]), a[1])
				if a[0] == "ask" and h.stage == "talk":
					world.ambience.play_ui("item_drop", -22.0)
	_end_haggle(who)
	var total := 0
	if h.stage == "done":
		total = _take_the_goods(h)
	SaveGame.set_story("baxter_trust", h.trust)
	await hud.say(speaker, h.say, 3.5)
	return total


## Host: puts what's going on in front of whoever's haggling, and waits for them. A policeman ends it.
func _haggle_turn(who: int, view: Dictionary) -> Array:
	if events.copper_near():
		return ["copper", null]
	var got: Array = []
	var local: bool = who == local_player_id
	var on_local := func(what, arg): got.assign([what, arg])
	var on_guest := func(from, what, arg):
		if from == who:
			got.assign([what, arg])
	if local:
		_face_baxter()
		_stash_ui.haggled.connect(on_local)
		_stash_ui.haggle(view)
		hud.voice_only("Baxter", view.say)
	else:
		haggle_reply.connect(on_guest)
		Net.send_to(who, "n3_haggle", [view])
	var waited := 0.0
	while got.is_empty():
		await _frame()
		waited += get_process_delta_time()
		if events.copper_near():
			got = ["copper", null]
		elif not local and (waited > HAGGLE_WAIT or not Net.ids().has(who)) or ending:
			got = ["quiet", null]
	if local:
		_stash_ui.haggled.disconnect(on_local)
	else:
		haggle_reply.disconnect(on_guest)
	return got


func _end_haggle(who: int) -> void:
	if who == local_player_id:
		_stash_ui.end_haggle()
		hud.voice_stop()
	else:
		Net.send_to(who, "n3_haggle_end", [])


## Co-op: everybody who isn't in it can follow it in the small feed.
func _overheard(who: int, speaker: String, text: String, player := false) -> void:
	if not Net.active():
		return
	Net.send("n3_overheard", [who, speaker, text, player])
	if who != local_player_id:
		_hear(speaker, text, player)


func _hear(speaker: String, text: String, player: bool) -> void:
	if player:
		hud.overheard(speaker, text, Color(0.5, 0.78, 1.0))
	else:
		hud.overheard(speaker, text)


## Host: he's paid. (By name, not by place: in co-op somebody may have moved things in the crate meanwhile.)
func _take_the_goods(h) -> int:
	var stash: Array = SaveGame.stash().duplicate()
	for id in h.lot:
		if not stash.has(id):
			h.say = "Hang on. Where's it gone? ...Never mind. Sort yourselves out."
			return 0
	for id in h.lot:
		stash.erase(id)
	SaveGame.set_stash(stash)
	world.booth.show_crate(stash)
	crate_sync()
	sales_tonight += h.price
	if journal:
		journal.mark("sold")
	money += h.price
	hud.set_money(money)
	world.ambience.play_ui("ding", -14.0)
	add_risk(5)
	return h.price


## Some nights the area supervisor pops in (spot_check.gd). His van pulls up first: hide the crate.
var spot_check: Node

func _run_inspection(now := false) -> void:
	if night < 4 and not now or Net.active() or (randf() > 0.6 and not now):
		return
	if spot_check == null:
		spot_check = SpotCheck.new()
		spot_check.name = "SpotCheck"
		add_child(spot_check)
		spot_check.setup(self)
	if not now:
		await _wait(randf_range(260.0, 520.0))
	if not ending and not _shift_done:
		spot_check.visit(now)


## Single player: the HUD's survival meters, reports and risk.
## Caught in the act (the police in the hut): tonight starts again for everyone. Reports are kept.
func lose_night(title: String, why: String) -> void:
	if ending:
		return
	ending = true
	camera.blocked = true
	hud.clear_lines()
	await hud.choose(title, why, ["START THE NIGHT AGAIN"])
	SaveGame.undo_night()   # what you took, bought and sold tonight never happened
	if not Net.active():
		SaveGame.data["risk"] = maxi(SaveGame.risk(), 50)
	SaveGame.set_progress(start_money, night)
	if Net.active():
		Net.ready_ids = {1: true}
		Net.send("next_night", [start_money, night])
	_restart()


func _update_status() -> void:
	if Net.active() or hud == null:
		return
	hud.set_status(SaveGame.meters(), SaveGame.reports(), risk)


## A customer complained to Dale. 5 = Dale's suspicious, 7 = last warning, 10 = fired.
func add_report(why: String) -> void:
	if Net.active():
		return
	var n := SaveGame.add_report()
	_update_status()
	var msg := "%s Reported to Dale (%d/10)." % [why, n]
	if n >= SaveGame.REPORTS_FIRED:
		msg += " That's ten. You won't be working here tomorrow."
	elif n >= SaveGame.REPORTS_WARNING:
		msg += " Dale's last warning."
	elif n >= SaveGame.REPORTS_SUSPICIOUS:
		msg += " Dale's getting suspicious."
	hud.notify(msg, 6.0)


## Testing menu: set the coins and night in the current save slot.
func _save_progress(coins: int, next_night: int) -> void:
	SaveGame.set_progress(coins, next_night)


## Start the next night from the top (only night one's story exists so far).
func _restart() -> void:
	Weather.set_profile("rain_mist", 0.0)   # every night starts the same way, whatever tonight turned into
	NightClock.reset()
	Settings.set_fade(0.0)
	get_tree().paused = false
	SaveGame.skip_title = true
	get_tree().reload_current_scene()


# ================================================================== co-op
# The host's story runs the night. These are the entry points for the other guards' actions
# (remote_action, with their player id) and, on a guest's machine, for what the host sends
# (guest_event). See scripts/net/coop.gd and docs/design/coop-notes.md.

var _remote_window := false


## Host: another guard did something.
func remote_action(from: int, what: String, args: Array) -> void:
	if events and events.remote_action(from, what, args):
		return
	if journal and journal.remote_action(from, what, args):
		return
	match what:
		"walkie":
			walkie.call_in(from, str(args[0]), int(args[1]))
		"notes_open":
			if _call_done:
				_notes_opened_since_call = true
		"boot_open":
			_host_open_boot(_boot_model(str(args[0])), from)
		"boot_take":
			var bm := _boot_model(str(args[0]))
			if bm:
				_host_take(bm, int(args[1]), from)
		"boot_close":
			var bm2 := _boot_model(str(args[0]))
			if bm2 and bm2.boot_open:
				Net.send("boot_close", [str(args[0])])
				_show_boot_close(bm2)
		"boot_caught":
			lose_night("CAUGHT AT A CAR BOOT", "The officer walked round the car while %s had their head in a boot. The night starts again." % Net.label(from))
		"test":
			test_requested.emit(str(args[0]), from)
		"crate_set":   # a guest used the crate: it's the team's, so everyone gets the new contents
			_crate_in(args[0], bool(args[1]))
			crate_sync()
		"crate_add":   # the end of the night: what that guard was holding
			var all: Array = SaveGame.stash().duplicate()
			for id in args[0]:
				if _slots(all) + _slots([id]) <= SaveGame.CRATE_SIZE:
					all.append(id)
			_crate_in(all, SaveGame.crate_hidden())
			crate_sync()
		"hutbox_set":
			_hut_box_in(args[0])
			hut_box_sync()
		"phone":
			_on_phone(from)
		"window":
			_remote_window = true
			if bool(args[0]):
				_window_opener = from
			world.booth.set_side_window(bool(args[0]))
			_remote_window = false
		"raise":
			_on_raise(str(args[0]) if args.size() > 0 else "BOOTH")
		"lower":
			_on_lower(str(args[0]) if args.size() > 0 else "BOOTH")
		"card":
			var car = net_cars.get(str(args[0]))
			if car != null and is_instance_valid(car) and car.state == "waiting" and car.card_interact.enabled:
				_claim_talker(car, from)
				_car(car, "take_card")
				car.get_meta("res").checked = true
				Net.send_to(from, "show_id", [car.name])
		"card_choice":
			var car = net_cars.get(str(args[0]))
			if car != null and is_instance_valid(car) and car.card_with_guard:
				_card_choice(car, car.person, car.get_meta("res"), str(args[1]), from)
		"choice":
			dialog.submit_choice(int(args[0]), from)
		"log":
			log_entry(str(args[0]), str(args[1]))
		"pc":
			_set_pc_owner(from if bool(args[0]) else 0, from)
		"chair_pose":   # a guest moved the chair: show it here, and to everyone else
			world.booth.apply_chair(bool(args[0]), str(args[1]), float(args[2]))
			Net.send("chair_pose", args)
		"chair":
			_set_chair(from, bool(args[0]))
			Net.send_to(from, "chair_answer", [chair_owner])
		"br":
			if back_room:
				back_room.remote(from, args)
		"hack":
			if hack == null:
				return
			var r := {}
			match str(args[0]):
				"connect":
					r = hack.connect_to(str(args[1]), from, args.size() > 2 and bool(args[2]))
				"login":
					r = hack.login(str(args[1]), str(args[2]), from, args.size() > 3 and bool(args[3]))
				"search":
					r = hack.search(str(args[1]), from, args.size() > 2 and bool(args[2]))
				"open":
					r = hack.open_record(str(args[1]), from, args.size() > 2 and bool(args[2]))
				"keith":
					r = hack.answer_keith(int(args[1]), from, args.size() > 2 and bool(args[2]))
				"download":
					r = hack.start_download(str(args[1]), from, args.size() > 2 and bool(args[2]))
				"install":
					r = hack.install(from)
				"hang_up":
					var o: int = events.hut_pc_owner if hack.state.via_hut and events else hack.pc_owner
					if o == 0 or o == from:
						hack.hang_up(str(args[1]))
			if r.has("msg"):
				Net.send_to(from, "hack_msg", [r.msg])
			_send_hack()


## Host: a guard who has just loaded the night gets anything that has already changed.
func send_state_to(id: int) -> void:
	Net.send_to(id, "log_list", [log_list])
	Net.send_to(id, "entries", [entries])
	Net.send_to(id, "window", [world.booth.side_is_open])
	Net.send_to(id, "gate", [world.lot.gate.is_open])
	if world.booth.storage_node != null:
		Net.send_to(id, "n3_crate", [SaveGame.stash(), SaveGame.crate_hidden()])
		Net.send_to(id, "n3_hutbox", [SaveGame.hut_stash()])
	Net.send_to(id, "upgrades", [SaveGame.data.get("upgrades", {})])
	Net.send_to(id, "gazette", [SaveGame.story("gazette", {}), bool(SaveGame.story("radio_link"))])
	if journal:
		journal.send_to(id)
	if events:
		events.send_to(id)
	if back_room:
		back_room.send_to(id)


## Host: someone left mid-night. Their guard goes, and whatever they were using is freed.
func player_gone(id: int) -> void:
	player_ids.erase(id)
	if hack and hack.pc_owner == id:
		hack.pc_owner = 0
		Net.send("pc_owner", [0])
	if _phone_owner == id:
		_phone_owner = local_player_id
	if chair_owner == id:
		chair_owner = 0
		Net.send("chair_owner", [0])
	for nm in net_cars:
		var c = net_cars[nm]
		if is_instance_valid(c) and int(c.get_meta("talker", 0)) == id:
			c.remove_meta("talker")
	# Mid-conversation: the safe option is chosen for them, then the conversation is free (the host
	# carries it on).
	if dialog.active and dialog.talker == id:
		if dialog._awaiting:
			for i in dialog._entries.size():
				if dialog._entries[i].safe:
					dialog.submit_choice(i, id)
		dialog.talker = local_player_id


func _send_hack() -> void:
	if hack and not guest:
		_hack_dirty = false
		_hack_sent = 0.0
		_hack_last = var_to_str([hack.state, risk, hack.installed])
		Net.send("hack_state", [hack.state, risk, hack.installed])


var _hack_last := ""


var _caught_tick := 0.0


## The police walk past while this guard has their head in a boot: caught (the host ends the night).
func _boot_caught_check(delta: float) -> void:
	_caught_tick -= delta
	if _caught_tick > 0.0 or ending:
		return
	_caught_tick = 0.25
	var f = camera.focus
	if f == null or not (f.get_parent() is CarModel) or events == null or not is_instance_valid(events.police):
		return
	if events.police.global_position.distance_to((f.get_parent() as Node3D).global_position) < CAUGHT_DIST:
		_caught_tick = 5.0
		camera.unzoom()
		if guest:
			Net.request("boot_caught")
		else:
			lose_night("CAUGHT AT A CAR BOOT", "The officer walked round the car while you had your head in the boot. The night starts again.")


func _process(delta: float) -> void:
	_boot_caught_check(delta)
	_sync_swivel(delta)
	if guest or hack == null or not Net.active():
		return
	_hack_sent += delta
	# The gateway's state changes every frame while a download or a lock-out runs: send it at most
	# four times a second, and only when something is different.
	if _hack_dirty and _hack_sent > 0.25:
		_hack_dirty = false
		if var_to_str([hack.state, risk, hack.installed]) != _hack_last:
			_send_hack()


## Guest: the night starts (the host is running it).
func guest_start() -> void:
	started = true
	hud.set_night(night, date_text.split("  -  ")[0])


## Guest: what the host's game says happened.
## Co-op: tell the other guards how the chair moved (the host sends, a guest asks the host).
func _send_chair(out: bool, where: String) -> void:
	if not Net.active():
		return
	var args := [out, where, world.booth.chair_swivel]
	if Net.is_host():
		Net.send("chair_pose", args)
	else:
		Net.request("chair_pose", args)


## The seated guard's swivel, a few times a second while it changes.
var _swivel_sent := 0.0
var _swivel_t := 0.0


func _sync_swivel(delta: float) -> void:
	if not Net.active() or world.booth.chair_out:
		return
	_swivel_t += delta
	if _swivel_t < 0.2:
		return
	_swivel_t = 0.0
	if camera.state == camera.State.SEATED and absf(world.booth.chair_swivel - _swivel_sent) > 0.05:
		_swivel_sent = world.booth.chair_swivel
		_send_chair(false, world.booth.chair_where)


func guest_event(what: String, a: Array) -> void:
	if events and events.guest_event(what, a):
		return
	if journal and journal.guest_event(what, a):
		return
	match what:
		"note":
			jot(str(a[0]))
		"walkie":
			walkie.hear(int(a[0]), str(a[1]), float(a[2]))
		"n3_crate":
			_crate_in(a[0], bool(a[1]))
		"n3_hutbox":
			_hut_box_in(a[0])
		"boot_open":
			var bm := _boot_model(str(a[0]))
			if bm:
				if bool(a[2]):
					bm.set_meta("opened", true)
				_show_boot_open(bm, a[1], bool(a[2]))
		"boot_close":
			var bm2 := _boot_model(str(a[0]))
			if bm2:
				_show_boot_close(bm2)
		"boot_item_gone":
			var bm3 := _boot_model(str(a[0]))
			if bm3:
				_remove_boot_item(bm3, int(a[1]))
		"boot_took":
			_took(str(a[0]))
		"upgrades":
			SaveGame.data["upgrades"] = (a[0] as Dictionary).duplicate()
		"n3_haggle":
			guest_haggle(a[0])
		"n3_haggle_end":
			guest_haggle_end()
		"n3_overheard":
			if int(a[0]) != local_player_id:
				_hear(str(a[1]), str(a[2]), bool(a[3]))
		"talker":
			hud.overhearing = int(a[0]) != 0 and int(a[0]) != local_player_id
		"chair_pose":
			world.booth.apply_chair(bool(a[0]), str(a[1]), float(a[2]))
		"car_new":
			_guest_car(int(a[0]), a[1], str(a[2]), a[3] if a.size() > 3 else {})
		"car":
			var c = net_cars.get(str(a[0]))
			if c != null and is_instance_valid(c):
				var m := str(a[1])
				if m in ["drive_in", "reverse_out", "offer_card", "take_card"] and c.state == "approach":
					_snap_arrived(c)   # running a little behind the host: catch up first
				c.call(m)
		"car_prompt":
			var c = net_cars.get(str(a[0]))
			if c != null and is_instance_valid(c):
				c.card_interact.prompt = str(a[1])
				c.card_interact.enabled = true
		"gate":
			if bool(a[0]) != world.lot.gate.is_open:
				if bool(a[0]):
					world.lot.gate.open()
				else:
					world.lot.gate.close()
		"window":
			world.booth.set_side_window(bool(a[0]))
		"ring":
			_phone_ringing = bool(a[0])
			if _phone_ringing:
				_ring.play()
			else:
				_ring.stop()
		"handset":
			world.ambience.play_ui("handset_up" if bool(a[0]) else "handset_down", -9.0)
			hud.on_phone = bool(a[0])
			var hs: Node3D = world.props.get_node_or_null("Phone/Handset")
			if hs:
				hs.visible = not bool(a[0])
		"term":
			world.props.terminal.add_log(str(a[0]))
		"knock":
			world.ambience.play_at("knock", world.booth.side_pane.global_position + Vector3(-0.05, 0, 0), -6.0)
		"chime":
			world.ambience.strike(7)
		"leaver":
			var i := int(a[0])
			if i >= 0 and i < _leavers.size() and is_instance_valid(_leavers[i]):
				_leavers[i].go()
		"ghost":
			var c = net_cars.get(str(a[0]))
			if c != null and is_instance_valid(c):
				_ghost_fx(c)
		"entries":
			entries = a[0]
			list_changed.emit()
		"log_list":
			log_list = a[0]
			list_changed.emit()
		"say_player":
			hud.say_player(_player_label(int(a[0])), str(a[1]), bool(a[2]))
		"choices":
			hud.show_choices(a[0], float(a[2]), int(a[1]) == local_player_id, _player_label(int(a[1])))
		"choice_time":
			hud.update_choice_time(float(a[0]), float(a[1]))
		"choices_hide":
			hud.hide_choices()
		"show_id":
			_guest_show_id(str(a[0]))
		"close_inspect":
			if inspect.is_open and inspect.mode == "id":
				inspect.close("ok")
		"pc_owner":
			guest_pc_owner(int(a[0]))
		"pc_taken":
			guest_pc_owner(int(a[0]))
		"chair_owner":
			chair_owner = int(a[0])
		"chair_answer":
			chair_owner = int(a[0])
			if roam:
				roam.chair_answer(chair_owner)
		"hack_state":
			if hack:
				hack.state = a[0]
				risk = int(a[1])
				if a.size() > 2 and bool(a[2]) != hack.installed:
					hack.installed = bool(a[2])
					hack.installed_changed.emit()
				hack.changed.emit()
		"hack_msg":
			if hack:
				hack.message.emit(str(a[0]))
		"br_state":
			if back_room:
				back_room.state_in(a[0])
		"br_files":
			if back_room:
				for side in ["booth", "hut"]:
					back_room.put_files_back(side)
		"br_tidy":
			if back_room:
				back_room.tidy(str(a[0]), a[1], a[2])
		"br_mail":
			if back_room:
				back_room.mail_in()
		"br_msg":
			hud.notify_local(str(a[0]), 3.0)
		"ring_once":
			_ring.play()
			get_tree().create_timer(1.5).timeout.connect(_ring.stop)
		"download":
			if hack:
				_save_download(str(a[0]), a.size() > 1 and bool(a[1]))
		"report":
			_guest_report(a[0], str(a[1]), str(a[2]), str(a[3]))
		"next_night":
			SaveGame.data.coins = int(a[0])
			SaveGame.data.night = int(a[1])
			_restart()
		"ended":
			leave_to_title(str(a[0]))
		"newsletter":
			world.props.show_newsletter()
		"gazette":
			SaveGame.set_story("gazette", a[0])
			SaveGame.set_story("gazette_tv", bool(a[1]))
			world.props.set_paper(Gazette.front().head)


func _guest_car(idx: int, bay: Vector3, nm: String, person := {}) -> void:
	if not person.is_empty() and idx >= 0:
		while arrivals.size() <= idx:
			arrivals.append({})
		arrivals[idx] = person
	if idx < 0 or idx >= arrivals.size() or arrivals[idx].is_empty() or net_cars.has(nm):
		return
	var p: Dictionary = arrivals[idx]
	var car = VisitorCar.new()
	car.setup(world, p, bay)
	car.name = nm
	world.add_child(car)
	current = car
	net_cars[nm] = car
	car.tree_exiting.connect(func():
		net_cars.erase(nm)
		if current == car:
			current = null)
	car.card_interact.activated.connect(func():
		if not inspect.is_open:
			Net.request("card", [nm]))
	car.plate_interact.activated.connect(func(): _on_plate(car, p))
	car.arrived.connect(func():
		if camera.focus != world.booth.side_view:
			hud.notify_local("A car has pulled up at the side window.", 5.0))
	car.parked.connect(func():
		_hook_boot(car._model, str(p.name))   # its boot can be opened (through the host)
		if current == car:
			current = null)


## Running behind the host: put the car at the window now.
func _snap_arrived(c) -> void:
	c._dist = c._stop_dist
	c._target = c._stop_dist
	c.state = "waiting"
	c._place()
	c.arrived.emit()


## Guest: the host says where the cars are. Only big differences are corrected.
func guest_cars(list: Array) -> void:
	for row in list:
		var c = net_cars.get(str(row[0]))
		if c == null or not is_instance_valid(c):
			continue
		var st := str(row[1])
		var d := float(row[2])
		if st == c.state and absf(c._dist - d) > 3.0 and st in ["approach", "entering", "leaving"]:
			c._dist = d
			c._place()
		elif st == "waiting" and c.state == "approach" and absf(c._dist - d) > 1.0:
			_snap_arrived(c)


## Guest: someone else is now using the PC (or nobody is). If it isn't us, sit back from it.
func guest_pc_owner(id: int) -> void:
	if hack == null:
		return
	hack.pc_owner = id
	if id != 0 and id != local_player_id and camera.focus == world.props.crt_interact:
		camera.unzoom()
		hud.notify_local("%s is using the PC." % Net.label(id), 4.0)


## Guest: we took the ID card; look at it, then tell the host what we decided.
func _guest_show_id(nm: String) -> void:
	var car = net_cars.get(nm)
	if car == null or not is_instance_valid(car) or inspect.is_open:
		Net.request("card_choice", [nm, "ok"])
		return
	world.ambience.play_ui("id_card", -13.0)
	var choice: String = await _show_card(car.person)
	Net.request("card_choice", [nm, choice])


## Guest: the end-of-night report. Everyone sees the same one; only the host goes on.
func _guest_report(ev: Dictionary, title: String, date: String, note: String) -> void:
	if world.booth.storage_node != null:
		_stash_carried()   # what this guard is holding goes in the team's crate
	ending = true
	_shift_done = true
	hud.visible = false
	var es = EndScreen.new()
	add_child(es)
	es.show_night(ev, title, date, note)
	es.set_view_only("Only %s (the host) can start the next night." % Net.label(1))


## TITLE on the pause screen. In co-op the night can't go on without its host: the others go back too.
func quit_to_title() -> void:
	if Net.active() and Net.is_host():
		Net.send("ended", ["The host went back to the title screen."])
		await get_tree().create_timer(0.3).timeout
	leave_to_title("")


## Back to the title screen (the host left, or co-op ended). `why` is shown there.
func leave_to_title(why: String) -> void:
	Net.leave()
	Net.last_error = why
	SaveGame.guest = false
	SaveGame.slot = 0
	SaveGame.skip_title = false
	NightClock.reset()
	Weather.set_profile("rain_mist", 0.0)   # a guest's weather was the host's
	Settings.set_fade(0.0)
	get_tree().paused = false
	get_tree().reload_current_scene()


# ------------------------------------------------------------------ the desk chair (one guard at a time)
## This guard sits down (true) or gets up (false). Returns whether they may sit. A guest asks the host.
func chair_use(sit: bool) -> bool:
	if guest:
		Net.request("chair", [sit])
		return false
	return _set_chair(local_player_id, sit)


## Host: `id` wants to sit (or has got up). The chair is whoever got there first's.
func _set_chair(id: int, sit: bool) -> bool:
	var before := chair_owner
	if sit and (chair_owner == 0 or chair_owner == id):
		chair_owner = id
	elif not sit and chair_owner == id:
		chair_owner = 0
	if chair_owner != before:
		Net.send("chair_owner", [chair_owner])
	return chair_owner == id if sit else true


# ------------------------------------------------------------------ the staff newsletter (night three)
## Doris hands it through the side window; it lands on the desk for everyone.
func _hand_newsletter(who: String) -> void:
	if world.props.newsletter.visible:
		return
	world.ambience.play_ui("newspaper", -12.0)
	world.props.show_newsletter()
	Net.send("newsletter")
	hud.notify("%s hands you a newsletter through the window. It's on the desk." % who, 5.0)


## Tonight's Gazette is always on the desk. It knows about last night.
func _read_paper() -> void:
	if inspect.is_open:
		return
	world.ambience.play_ui("newspaper", -14.0)
	var d: Dictionary = NightClock.tonight()
	inspect.show_news(Gazette.front(), "%s %d October 1989" % [["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][d.weekday], d.day])


func _read_newsletter() -> void:
	if inspect.is_open:
		return
	world.ambience.play_ui("newspaper", -14.0)
	var n: Array = Doris.newsletter()
	inspect.show_print(n[0], n[1], n[2])
	if not guest:
		flags["read_newsletter"] = true
