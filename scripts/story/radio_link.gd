extends Node
## HutNet: what the two PCs can do once the radio link between the huts is up (co-op, night_events.gd
## puts the masts up and does the first set-up). The app is scripts/desktop/apps/hutnet.gd.
##
##  * SIGNAL: the rain weakens it (a storm leaves about a third) and a close lightning strike knocks it
##    out for a few seconds. Everything over the link goes at the speed of the signal.
##  * THE LINE: the old PC goes online through the booth's phone line. The booth can switch that on and
##    off. With somebody at each PC the line's shared, so both are slower.
##  * FILES: either PC can send the other a file, one at a time. Much quicker than the internet, but not
##    instant. It lands in C:\RECEIVED.
##  * THE LOG: what the old PC does (on, off, sites, calls, files) is written down, and the booth can read it.
##
## CO-OP RULES (docs/design/coop-notes.md): the HOST owns `state` (plain data) and sends it out. Actions go
## through set_share() and send_file(), which take the player's id; a guest's go to the host as requests.

signal changed

const NAMES := {"booth": "BOOTH2-PC", "hut": "OLD-PC"}
const RECEIVED := "C:\\RECEIVED"
const LOG_MAX := 60
const MAX_TEXT := 20000              ## longest file (characters) that can go over the air
const SEND_KB_S := 30.0              ## KB a second at full signal, for files with a size
const HUT_SLOW := 2.2                ## web pages on the old PC take this many times longer at full signal
const SHARED_SLOW := 1.6             ## ...and this much longer again, on both PCs, with somebody at each

var state := {
	"share": true, "signal": 1.0, "drop": 0.0, "send": {}, "log": [], "shared": false,
}
var story
var events
var _sent_t := 0.0
var _dirty := false
var _was_lost := false
var _wobble := 0.0


func setup(p_events) -> void:
	events = p_events
	story = events.story
	if not story.guest:
		state.share = bool(SaveGame.story("link_share", true))
		Weather.lightning_struck.connect(_on_lightning)


func pc(which: String) -> Node:
	if which == "hut":
		return events.hut_pc.desktop if events.hut_pc else null
	return story.world.props.desktop


## Which end a desktop is: "hut" for the old PC, "booth" for the booth's.
func side_of(os: Node) -> String:
	return "hut" if events.hut_pc != null and os == events.hut_pc.desktop else "booth"


static func other(which: String) -> String:
	return "booth" if which == "hut" else "hut"


func up() -> bool:
	return bool(events.radio.linked)


func lost() -> bool:
	return float(state.drop) > 0.0


## 0..1: how fast things go over the air right now.
func rate() -> float:
	return 0.0 if lost() else clampf(float(state.signal), 0.0, 1.0)


## The old PC can get to the internet: linked, and the booth's sharing its line.
func online() -> bool:
	return up() and bool(state.share)


## How fast the old PC's hospital downloads go (times the booth's speed): nothing without a carrier.
func download_rate() -> float:
	return rate() if online() else 0.0


## The signal the weather leaves us with: 1 on a clear night, about 0.35 in the thick of a storm.
static func signal_for(rain: float, wind: float) -> float:
	return clampf(1.0 - 0.55 * smoothstep(0.25, 1.0, rain) - 0.1 * clampf(wind, 0.0, 1.0), 0.2, 1.0)


## Seconds a file takes at full signal.
static func seconds_for(file: Dictionary) -> float:
	var kb := float(file.get("bytes", str(file.get("text", "")).length())) / 1024.0
	return clampf(5.0 + kb / SEND_KB_S, 5.0, 45.0)


# ------------------------------------------------------------------ actions (one entry point each)
## The booth's switch: whether the old PC may use the phone line. Only from the booth's PC.
func set_share(share: bool, player_id: int, from := "booth") -> String:
	if story.guest:
		Net.request("link_share", [share, from])
		return ""
	var why := _allowed(player_id, from)
	if why != "":
		return why
	if from != "booth":
		return "Only BOOTH2-PC can switch the line on and off."
	if bool(state.share) == share:
		return ""
	state.share = share
	SaveGame.set_story("link_share", share)
	add_log("LINE SHARED WITH OLD-PC" if share else "LINE CUT OFF FROM OLD-PC")
	if not share and story.hack != null and story.hack.state.via_hut and story.hack.state.connected:
		story.hack.hang_up("LINE CUT OFF BY BOOTH2-PC")
	_touch()
	return ""


## Send a file to the other PC. `file` = {name, text, bytes (optional)}.
func send_file(from: String, file: Dictionary, player_id: int) -> String:
	if story.guest:
		Net.request("link_send", [from, file])
		return ""
	var why := _allowed(player_id, from)
	if why != "":
		return why
	if not (state.send as Dictionary).is_empty():
		return "The channel's busy. One file at a time."
	var text := str(file.get("text", ""))
	if text.length() > MAX_TEXT:
		return "That file's too big for the radio."
	var f := {"name": str(file.get("name", "FILE.TXT")).get_file().left(40), "text": text}
	if file.has("bytes"):
		f["bytes"] = clampi(int(file.bytes), 0, 100000000)
	state.send = {"from": from, "file": f, "progress": 0.0, "seconds": seconds_for(f)}
	add_log("%s SENDS %s" % [NAMES[from], f.name])
	_touch()
	return ""


## The sender can call it off.
func cancel_send(from: String, player_id: int) -> void:
	if story.guest:
		Net.request("link_cancel", [from])
		return
	if _allowed(player_id, from) != "" or (state.send as Dictionary).is_empty():
		return
	add_log("%s CANCELLED" % state.send.file.name)
	state.send = {}
	_touch()


## Something the old PC did (a web site, a phone call...): it goes in the log the booth can read.
func note(text: String) -> void:
	if not up():
		return
	if story.guest:
		Net.request("link_note", [text])
	else:
		add_log(text)


func _allowed(player_id: int, which: String) -> String:
	if not up():
		return "The radio link isn't set up."
	var who: int = events.hut_pc_owner if which == "hut" else (story.hack.pc_owner if story.hack else 0)
	if who != 0 and who != player_id:
		return "%s is using this PC." % Net.label(who)
	return ""


# ------------------------------------------------------------------ the host's side
func add_log(text: String) -> void:
	var log: Array = state.log
	var line := "%s  %s" % [NightClock.time_text(), text.to_upper().left(44)]
	if not log.is_empty() and log[-1] == line:
		return
	log.append(line)
	while log.size() > LOG_MAX:
		log.pop_front()
	_touch()


func _touch() -> void:
	_dirty = true
	changed.emit()


func _on_lightning(strength: float, distance: float) -> void:
	if not up() or distance > 0.6:
		return
	state.drop = maxf(float(state.drop), 2.5 + strength * 4.0 * (1.0 - distance))
	_touch()


func _process(delta: float) -> void:
	if events == null:
		return
	if not story.guest:
		_run(delta)
	_apply()


func _run(delta: float) -> void:
	if not up():
		return
	_wobble += delta
	var want := signal_for(Weather.rain, Weather.wind) + sin(_wobble * 0.9) * 0.025 + sin(_wobble * 2.7) * 0.015
	state.signal = move_toward(float(state.signal), clampf(want, 0.0, 1.0), delta * 0.25)
	state.drop = maxf(0.0, float(state.drop) - delta)
	if lost() != _was_lost:
		_was_lost = lost()
		add_log("NO CARRIER (LIGHTNING)" if _was_lost else "CARRIER BACK")
	var both: bool = events.hut_pc_owner != 0 and story.hack != null and story.hack.pc_owner != 0 and online()
	if both != bool(state.shared):
		state.shared = both
		_dirty = true
	var s: Dictionary = state.send
	if not s.is_empty():
		s.progress = minf(1.0, float(s.progress) + delta * rate() / float(s.seconds))
		if s.progress >= 1.0:
			var to := other(s.from)
			state.send = {}
			add_log("%s GOT %s" % [NAMES[to], s.file.name])
			receive(to, s.file)
			Net.send("n3_link_file", [to, s.file])
	_sent_t -= delta
	if _dirty or _sent_t <= 0.0:   # (at most five times a second; once a second when nothing's happening)
		if _sent_t <= 0.8:
			_sent_t = 1.0
			_dirty = false
			_send_state()


func _send_state() -> void:
	if not Net.active():
		return
	var out := state.duplicate(true)
	if not (out.send as Dictionary).is_empty():   # (the file itself only goes across once, when it's through)
		out.send.file.erase("text")
	Net.send("n3_link", [out])


# ------------------------------------------------------------------ everyone
func state_in(s: Dictionary) -> void:
	state = s
	changed.emit()


## The file's through: it's on the other PC now (every machine keeps its own copy of both PCs).
func receive(which: String, file: Dictionary) -> void:
	var os := pc(which)
	if os == null:
		return
	os.vfs.make_dir(RECEIVED)
	if file.has("bytes"):
		os.vfs._file(RECEIVED + "\\" + str(file.name), str(file.text), int(file.bytes))
	else:
		os.vfs.write(RECEIVED + "\\" + str(file.name), str(file.text))
	if os.is_running():
		os.play("ding", -10.0)
		os.Dialogs.msgbox(os, "HutNet", "%s has come over from %s.\n\nIt's in C:\\RECEIVED." % [file.name, NAMES[other(which)]], "info")
	changed.emit()


## The files on a PC that can be sent: [{path, name, text, bytes?}], from the folders people keep things in.
func files_on(os: Node) -> Array:
	var out := []
	for dir in ["C:\\DOWNLOADS", "C:\\MY DOCUMENTS", RECEIVED]:
		for n in os.vfs.list(dir):
			if n.type != "file":
				continue
			var f := {"path": dir + "\\" + n.name, "name": n.name, "text": n.text}
			if n.has("bytes"):
				f["bytes"] = n.bytes
			out.append(f)
	return out


## What the link means for each PC's network, and the lamps on the two masts.
func _apply() -> void:
	var hut := pc("hut")
	if hut != null:
		hut.offline = not online()
		hut.over_radio = up()
		var k := 1.0 / maxf(rate(), 0.15)
		hut.link_slow = HUT_SLOW * k * (SHARED_SLOW if state.shared else 1.0) if online() else 1.0
		if not online() and hut.net_connected:
			hut.net_connected = false
			hut.set_modem_icon(false)
	pc("booth").link_slow = SHARED_SLOW if state.shared and online() else 1.0
	var sending: bool = not (state.send as Dictionary).is_empty()
	var setting_up: bool = events.radio.started and not events.radio.linked
	var via: bool = story.hack != null and story.hack.state.via_hut and str(story.hack.state.downloading) != ""
	for which in events._masts:
		var m = events._masts[which]
		if is_instance_valid(m):
			m.lost = up() and lost()
			m.busy = sending or setting_up or via
