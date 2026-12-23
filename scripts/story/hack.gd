extends Node
## The hospital side hustle (night three on): connect to Ashford General's remote gateway from the PC,
## log in with a password guessed from what the visitors told you, look somebody up (records.gd) and
## download that one person's file. back_room.gd is who wants it.
##
## CO-OP RULES (docs/design/coop-notes.md): this runs on the HOST only. Every action takes the id of the
## player who did it and goes through one function (connect_to / login / start_download); the PC's
## owner (whoever started using it first) is the only one allowed to act, everyone else just watches the
## screen. All state is plain data in `state`, so clients can be sent it.
##
## Risk: every action raises story.risk (0-100). At 100 the session is cut and the gateway is locked for the
## night.
##
## BEING FOUND OUT: the hospital has its own idea of how odd things are getting: `heat` (0-100, kept between
## nights). The player never sees the number, only what it does:
##   NOTICED (25)  the login page carries a notice, and now and then there's a second user on the line
##   WATCHED (50)  Dale rings about it; Keith in I.T. comes on the line and asks "Kevin" a question
##   TRACED (75)   the phone rings once and stops; while you're connected the line gets noisy and clicks. Hang
##                 up before it's drowned out and they lose you. Don't, and they've got the number: the police
##                 come and look at the computer (night_events.gd).
## It goes up with everything you do and while you're on the line, and down slowly once you've hung up.

signal changed                      ## anything in `state` changed (the app redraws)
signal download_finished(file_id: String)
signal message(msg: String)         ## co-op guest: the host's answer to what we asked
signal installed_changed             ## the install state changed (the desktop shows or hides NightLink)
signal warned(stage: int)           ## host: the hospital's just got more suspicious (1 noticed, 2 watched, 3 traced)
signal found(hut: bool)             ## host: they've traced the call, to the booth or the old hut

const Records := preload("res://scripts/story/records.gd")

const GATEWAY_IP := "10.113.7.20"
const USER_ID := "K.PLATT"          ## the porter whose account is easy to guess
const PASSWORD := "BISCUIT"         ## his dog's name (the clue is learned from him at the window)
const MAX_WRONG := 3
const LOCK_SECONDS := 60.0

## What each clue flag says (shown in the login window's "what you know" box).
const CLUES := {
	"clue_pet_biscuit": "Kevin Platt (porter): his dog is called Biscuit.",
}

const NOTICED := 25.0
const WATCHED := 50.0
const TRACED := 75.0
const TRACE_SECONDS := 45.0         ## from the first noise on the line to having the number (the hut's takes longer)
const KEITH_SECONDS := 18.0         ## to answer Keith

const BANNERS := ["",
	"NOTICE: Somebody has been ringing this computer late at night. If it isn't you, tell Keith (ext. 3318).",
	"NOTICE: Dial-in calls are being watched tonight.   Keith, I.T.",
	"NOTICE: ALL DIAL-IN CALLS ARE BEING TRACED BY THE TELEPHONE COMPANY."]

## What Keith asks "Kevin". The first answer is the right one (they're shuffled before anybody sees them).
## You know them from talking to Kevin at the window, or from his file.
const KEITH := [
	["Kevin? What are you doing on at this hour?", ["Checking the rota. Sorry, Keith.", "Who's this?", "Just looking somebody up."]],
	["How's the dog? Still getting you up at five?", ["Every day. Biscuit doesn't do lie-ins.", "What dog?", "Rex is fine, thanks."]],
	["Somebody's parked in my space. What is it you drive?", ["White van. I'm over in Lot C.", "The red one.", "The estate."]],
	["Is it you or Mick Doyle portering tonight?", ["Both of us, if Mick turns up.", "Who's Mick?", "Neither. I'm a doctor."]],
	["Where was it you were before us? I've got to fill a form in.", ["Wolverton.", "Watford.", "I've always been here."]],
	["We still on for lunch on Thursday?", ["Course. Your turn to pay.", "I don't know you.", "Which Thursday?"]],
]

var story
var state := {
	"connected": false, "logged_in": false, "wrong": 0, "lock_left": 0.0, "dead": false,
	"downloading": "", "progress": 0.0, "downloaded": [], "log": [], "via_hut": false,
	"query": "", "results": [], "open": "", "partial": {},     # looking people up; files cut off half way
	"users": 1, "noise": 0.0, "banner": "", "last": "",        # the signs that somebody's noticed
	"keith": {},                                               # what Keith's asking: {text, options, left}
	"say": "",                                                 # something to put up that nobody asked for
}
## Host only (a guest sees what it does, not what it is).
var heat := 0.0
var keith_off := false              ## Keith's looking the other way tonight (somebody wrote to him)
var _stage := 0
var _suspect := false               ## Keith didn't like the answer: the trace is on whatever the heat
var _on_line := 0.0                 ## seconds logged in, this call
var _keith_t := 0.0
var _keith_right := -1
var _asked: Array = []
var _peek := 0.0                    ## the second user, having a look
var pc_owner := 0                   ## the player using the PC (0 = nobody); set by the story
## Co-op guest: the host runs the real gateway. Actions are sent to it, and `state` is what it sends back.
var remote := false


func _ask_host(args: Array, waiting: String) -> Dictionary:
	Net.request("hack", args)
	return {"ok": false, "msg": waiting, "pending": true}


var persist := false                ## save the install to the player's save slot (off in tests)
var installed := false              ## the MediCare Remote client has been downloaded and installed


## Runs the MediCare setup. Like every action it takes the id of the player who did it and only the
## PC's owner may do it. Installed for good: it carries over to later nights in the save slot.
func install(player_id: int) -> Dictionary:
	if remote:
		return _ask_host(["install"], "Installing...")
	var why := _allowed(player_id)
	if why != "":
		return {"ok": false, "msg": why}
	if installed:
		return {"ok": true, "msg": "MediCare Remote is already installed."}
	installed = true
	if persist:
		SaveGame.add_upgrade("medicare")
		SaveGame._write()
	_log("MEDICARE REMOTE INSTALLED")
	installed_changed.emit()
	return {"ok": true, "msg": "MediCare Remote installed."}


func setup(p_story) -> void:
	story = p_story


func _log(text: String) -> void:
	state.log.append("%s  %s" % [NightClock.time_text(), text])
	if state.log.size() > 12:
		state.log.pop_front()
	changed.emit()


## Checks that this player may use the PC right now.
## The old hut's PC (co-op), over the radio link: slower, but the trace goes back to a hut nobody
## uses, so every action adds about half the risk. It has its own owner, so it doesn't fight the booth's.
const HUT_SPEED := 0.5
const SHARED := 0.75               ## ...and with something being sent down the same phone line


func _allowed(player_id: int, hut := false) -> String:
	if state.dead:
		return "The gateway is not answering. Try again tomorrow."
	if hut:
		if story.events == null or not story.events.radio_linked():
			return "No connection. This PC isn't on any network."
		if not story.events.link.online():
			return "No dial tone: BOOTH2-PC isn't sharing its phone line."
		var ho: int = story.events.hut_pc_owner
		if ho != 0 and player_id != ho:
			return "The old PC is being used by P%d." % ho
		return ""
	if pc_owner != 0 and player_id != pc_owner:
		return "The PC is being used by P%d." % pc_owner
	return ""


## HutNet's log (the booth can read it): what the old PC's been up to.
func _hut_note(hut: bool, text: String) -> void:
	if hut and story.events and story.events.link:
		story.events.link.add_log(text)


## How fast a transfer runs: over the radio it's slower, and slower still in the rain.
func speed() -> float:
	var br = story.get("back_room")
	var k := SHARED if br != null and br.any_sending() else 1.0
	if not state.get("via_hut", false):
		return k
	var link = story.events.link if story.events else null
	return k * HUT_SPEED * (link.download_rate() if link else 1.0)


func connect_to(ip: String, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["connect", ip, hut], "Dialling %s..." % ip.strip_edges())
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	state.via_hut = hut
	_hut_note(hut, "CALL %s" % ip.strip_edges())
	story.add_risk(1 if hut else 2)
	add_heat(1)
	if ip.strip_edges() != GATEWAY_IP:
		_log("DIAL %s - NO ANSWER" % ip.strip_edges())
		return {"ok": false, "msg": "No answer from %s." % ip.strip_edges()}
	state.connected = true
	state.banner = BANNERS[stage()]
	_log("CONNECTED %s" % GATEWAY_IP)
	return {"ok": true, "msg": "CONNECT 2400. Ashford General Hospital remote gateway."}


func login(user: String, password: String, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["login", user, password, hut], "Checking...")
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	if not state.connected:
		return {"ok": false, "msg": "Not connected."}
	if state.lock_left > 0.0:
		return {"ok": false, "msg": "Too many tries. Locked for %d seconds." % int(ceil(state.lock_left))}
	if user.strip_edges().to_upper() == USER_ID and password.strip_edges().to_upper() == PASSWORD:
		state.logged_in = true
		state.wrong = 0
		state.query = ""
		state.results = []
		state.open = ""
		_on_line = 0.0
		_keith_t = randf_range(16.0, 28.0)
		story.add_risk(3)
		add_heat(3)
		_log("LOGIN %s" % USER_ID)
		var was: String = state.last
		state.last = NightClock.time_text()
		return {"ok": true, "msg": "Welcome, %s.%s" % [USER_ID, "  Last login: %s, by telephone." % was if was != "" else ""]}
	state.wrong += 1
	story.add_risk(6)
	add_heat(8)
	_log("LOGIN FAILED (%s)" % user.strip_edges().to_upper())
	if state.wrong >= MAX_WRONG:
		state.lock_left = LOCK_SECONDS
		state.wrong = 0
		return {"ok": false, "msg": "ACCESS DENIED. Account locked for %d seconds." % int(LOCK_SECONDS)}
	return {"ok": false, "msg": "ACCESS DENIED. %d tries left." % (MAX_WRONG - state.wrong)}


## Look somebody up: a surname, staff number, number plate or department.
func search(query: String, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["search", query, hut], "Searching...")
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	if not state.logged_in:
		return {"ok": false, "msg": "Not logged in."}
	var q := query.strip_edges().left(30)
	if Records.norm(q) == "":
		return {"ok": false, "msg": "Type a surname, staff number, number plate or department."}
	add_heat(1)
	_log("FIND %s" % q.to_upper())
	var hits: Array = Records.search(q)
	state.query = q
	state.open = ""
	if hits.size() > Records.MAX_HITS:
		state.results = []
		changed.emit()
		return {"ok": false, "msg": "%d records. That's too many to list. Be more exact." % hits.size()}
	state.results = hits
	changed.emit()
	if hits.is_empty():
		return {"ok": false, "msg": "No record found for \"%s\"." % q}
	return {"ok": true, "msg": "%d record%s found." % [hits.size(), "" if hits.size() == 1 else "s"]}


## Open a record from the list: who they are and how big the file is. What it says is in the file.
func open_record(id: String, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["open", id, hut], "Opening...")
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	if not state.logged_in or not id in state.results:
		return {"ok": false, "msg": "Find somebody first."}
	if state.open != id:
		state.open = id
		add_heat(1)
		_log("OPEN AGH-%s" % Records.info(id).no)
	return {"ok": true, "msg": ""}


func start_download(file_id: String, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["download", file_id, hut], "Requesting the file...")
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	if not state.logged_in or Records.info(file_id).is_empty():
		return {"ok": false, "msg": "Not logged in."}
	if state.downloading != "":
		return {"ok": false, "msg": "A transfer is already running."}
	if state.open != file_id:
		return {"ok": false, "msg": "Open the record first."}
	if file_id in state.downloaded and _still_have(file_id):
		return {"ok": false, "msg": "You already have that file."}
	var before: float = float(state.partial.get(file_id, 0.0))
	state.downloading = file_id
	state.progress = before
	state.via_hut = hut
	var sens: int = int(Records.info(file_id).sens)
	if before <= 0.0:
		story.add_risk(int(ceil(sens * 4 * (0.5 if hut else 1.0))))
		add_heat(sens * 4)
	_log("%s %s" % ["RESUME" if before > 0.0 else "DOWNLOAD", Records.file_name(file_id)])
	_hut_note(hut, "DOWNLOADING %s" % Records.file_name(file_id))
	if before > 0.0:
		return {"ok": true, "msg": "Carrying on from %d%%." % int(before * 100.0)}
	return {"ok": true, "msg": "Transfer started."}


## It's still on one of the PCs (so there's no need to fetch it again).
func _still_have(id: String) -> bool:
	var br = story.get("back_room")
	return br == null or br.has_file("booth", id) or br.has_file("hut", id)


## The reply to Keith (an option's number), as Kevin.
func answer_keith(i: int, player_id: int, hut := false) -> Dictionary:
	if remote:
		return _ask_host(["keith", i, hut], "")
	var why := _allowed(player_id, hut)
	if why != "":
		return {"ok": false, "msg": why}
	if (state.keith as Dictionary).is_empty():
		return {"ok": false, "msg": ""}
	return _keith_done(i == _keith_right, false)


func _keith_done(right: bool, silent: bool) -> Dictionary:
	state.keith = {}
	state.users = 1
	_keith_t = randf_range(70.0, 110.0)
	if right:
		add_heat(-6)
		_log("KEITH HAS LEFT THE LINE")
		return {"ok": true, "msg": "KEITH: Right you are. Night, Kev."}
	add_heat(10)
	_suspect = true
	_log("KEITH HAS LEFT THE LINE")
	var m := "KEITH: Kevin?  ...That's not Kevin, is it." if silent else "KEITH: ...That's not Kevin."
	state.say = m
	return {"ok": false, "msg": m}


# ------------------------------------------------------------------ being found out (the host's side)
func stage() -> int:
	return 3 if heat >= TRACED else (2 if heat >= WATCHED else (1 if heat >= NOTICED else 0))


## The hospital gets more (or less) suspicious. Over the hut's radio it's half as bad: the calls look like they
## come from a hut nobody uses.
func add_heat(n: float) -> void:
	if n > 0.0:
		n *= (0.5 if state.via_hut else 1.0) * (0.5 if keith_off else 1.0)
	heat = clampf(heat + n, 0.0, 99.0)
	var now := stage()
	if now > _stage:
		_stage = now
		if state.connected:
			state.banner = BANNERS[now]
		warned.emit(now)
	elif now < _stage and heat < [0.0, NOTICED, WATCHED, TRACED][_stage] - 8.0:   # (it has to drop well below to warn again)
		_stage = now


## A new night: they've calmed down a bit since.
func cool_off(saved: float) -> void:
	heat = clampf(saved - 30.0, 0.0, 99.0)
	_stage = stage()


## Host, every frame: the hospital's end of the line.
func _watch(delta: float) -> void:
	if not state.connected:
		heat = maxf(0.0, heat - delta * 0.06)
		return
	if not state.logged_in:
		return
	_on_line += delta
	add_heat(delta * 0.07)
	var at := stage()
	if keith_off:
		return
	# Somebody else on the line: just looking (noticed), or Keith with a question (watched).
	if not (state.keith as Dictionary).is_empty():
		state.keith.left = maxf(0.0, float(state.keith.left) - delta)
		if state.keith.left <= 0.0:
			_keith_done(false, true)
	elif at >= 1:
		_keith_t -= delta
		if _keith_t <= 5.0 and state.users == 1:
			state.users = 2
			_log("2 USERS ON THIS LINE")
		if _keith_t <= 0.0:
			if at == 1:
				state.users = 1
				_keith_t = randf_range(45.0, 80.0)
			else:
				_ask_keith()
	# The trace: noise on the line, clicks, and then they've got the number.
	if at >= 3 and _on_line > 6.0 or _suspect:
		var before: float = state.noise
		state.noise = minf(1.0, before + delta / (TRACE_SECONDS * (1.8 if state.via_hut else 1.0)))
		for mark in [0.04, 0.4, 0.75]:
			if before < mark and state.noise >= mark:
				_log("LINE NOISE" if mark < 0.1 else "*CLICK*" if mark < 0.5 else "*CLICK*  *CLICK*")
		if state.noise >= 1.0:
			_found()


func _ask_keith() -> void:
	if _asked.size() >= KEITH.size():
		_asked.clear()
	var i := randi() % KEITH.size()
	while i in _asked:
		i = (i + 1) % KEITH.size()
	_asked.append(i)
	var opts: Array = (KEITH[i][1] as Array).duplicate()
	opts.shuffle()
	_keith_right = opts.find(KEITH[i][1][0])
	state.keith = {"text": KEITH[i][0], "options": opts, "left": KEITH_SECONDS}
	state.users = 2
	_log("KEITH IS ON THE LINE")


func _found() -> void:
	var hut: bool = state.via_hut
	heat = 60.0
	_stage = 2
	state.dead = true
	hang_up("CALL TRACED - DISCONNECTED")
	found.emit(hut)


## Drops the session (the player closes the window, or the risk meter fills up).
func hang_up(reason := "") -> void:
	if remote:
		Net.request("hack", ["hang_up", reason])
		return
	if state.downloading != "":   # what's come over so far is kept: it carries on from there next time
		state.partial[state.downloading] = state.progress
	if state.noise > 0.0 and not state.dead:   # got off in time: they've lost the call
		heat = minf(heat, TRACED - 5.0)
		if state.noise > 0.3:
			state.say = "You hung up just in time." if state.noise > 0.75 else "You hung up, and the noise stopped."
	state.connected = false
	state.logged_in = false
	state.downloading = ""
	state.progress = 0.0
	state.noise = 0.0
	state.users = 1
	state.keith = {}
	state.results = []
	state.open = ""
	state.query = ""
	_suspect = false
	if reason != "":
		_log(reason)
	changed.emit()


## Called by the story when the risk reaches 100: the session is cut and the gateway is shut for the night.
func caught() -> void:
	state.dead = true
	hang_up("SECURITY ALERT - SESSION TERMINATED")


func _process(delta: float) -> void:
	if remote or (is_inside_tree() and get_tree().paused):
		return
	if state.lock_left > 0.0:
		state.lock_left = maxf(0.0, state.lock_left - delta)
	_watch(delta)
	if state.downloading != "":
		state.progress = minf(1.0, state.progress + delta * speed() / Records.seconds(state.downloading))
		if state.progress >= 1.0:
			var id: String = state.downloading
			if not id in state.downloaded:
				state.downloaded.append(id)
			state.partial.erase(id)
			state.downloading = ""
			state.progress = 0.0
			_log("GOT %s" % Records.file_name(id))
			download_finished.emit(id)
	changed.emit()


## The text of a downloaded file.
func file_text(file_id: String) -> String:
	return Records.text(file_id)
