extends Node
## The journal (J): Dave's pocket notebook. Four tabs: Objectives, Visitors, Guards, Mechanics
## (docs/design/journal.md). This is the data; scripts/ui/journal_ui.gd draws the book.
##
## Everything in it comes from what has happened, so nobody writes in it (notes go in the notepad).
## The host (or a solo game) owns `state`, keeps it in the save slot, and sends it to every guest
## whenever it changes, so in co-op it's one shared book: pinning a job pins it for everyone.
##
## Jobs ("missions") are worked out from milestones (`state.ms`): each job has steps, and the first
## step not done yet is the one the hints talk about. If nobody has moved a job on for a while, a
## "Need a nudge?" line shows up under it; each nudge is more direct than the last.

signal changed
signal unlocked(text: String)   ## something new was written in (the HUD says so)

const NUDGE_AFTER := 150.0      ## seconds stuck on a step before the next nudge can be asked for
const SEND_EVERY := 0.25

var story
var remote := false             ## co-op guest: `state` comes from the host
var reading := false            ## this guard has the book up (others see it in their hands)
var state := {
	"pinned": "",               ## the main job (shown in the top-right box for everyone)
	"ms": {},                   ## milestones: id -> true
	"met": {},                  ## visitors: name -> the bits of their arrival dict the book shows
	"facts": {},                ## name -> [things learned]
	"took": {},                 ## name -> [things taken from their car]
	"mech": {},                 ## unlocked mechanics pages: id -> true
	"nudge": {},                ## job -> {"step", "level"}: nudges asked for on the current step
	"ready": {},                ## job -> nudges that can be asked for now (host works it out)
}
var _stuck := {}                ## job -> [step, seconds on it]
var _poll_t := 0.0
var _send_t := 0.0
var _dirty := false

# ------------------------------------------------------------------ what's in it
## Jobs: each step is [milestone that finishes it, what to do, nudge 1, nudge 2].
const JOBS := {
	"hack": {"title": "The hospital computer", "steps": [
		["hack_installed", "Somebody at the hospital is careless. A memo left on a computer, a website for staff working from home... Find a way to reach the hospital from the PC.",
			"The Gazette said a memo was \"left lying around in a temp folder\". And the hospital's website has something for staff working from home.",
			"On the PC: open C:\\WINDOWS\\TEMP\\ITMEMO.TXT. Then in the web browser go to www.ashfordgeneral.org (or /staff), download MCARE95.EXE and run it from C:\\DOWNLOADS."],
		["hack_login", "NightLink is on the PC. Now I need the hospital's dial-in number, and somebody's login.",
			"The number is on anything printed on the ward printers (look at the bottom of Doris's newsletter). User ids are first initial, dot, surname. Passwords are \"something personal\".",
			"Open NightLink and dial 10.113.7.20. Log in as K.PLATT (Kevin Platt, porter). Talk to Kevin at the window: ask how he is. His password is his dog's name."],
		["hack_file", "I'm in, and somebody saw me do it. There's a message in Mail. People pay to know about people, one at a time.",
			"The Night Owls board has a post with no subject. In there they say who they're after: a number plate, a job, half a name. Find that person in the hospital's computer.",
			"In the web browser: bbs.nightowls.net/backroom. Pick somebody, and work out who they mean (tonight's list has names and plates). In NightLink type the surname or the plate, click Find, open the record and download the file. Leave the PC on while it comes over."],
		["file_sold", "I've got somebody's file on the PC. Sell it to whoever asked, or read it and write to the person it's about.",
			"Haggle: hold out for more, but listen for when they've had enough. The postbox carries letters to anybody. Their file says who'd pay up and who'd go to the police.",
			"Open the post on the back room's board and click \"Send\". Then delete the file in My Computer (C:\\DOWNLOADS) and empty the Recycle Bin."],
		["", "There's money in this. More people post every night. Delete what I've sold, empty the bin, and get off the line if it starts clicking.", "", ""]]},
	"side": {"title": "Money on the side", "steps": [
		["boot", "Nobody checks the cars once they're parked. Nobody but me.",
			"Get up (G), go out of the door at the back of the booth, and have a look at the parked cars. They're locked, though: you'd need something to get a boot open.",
			"Buy a boot wedge on the end-of-shift screen (2 coins); it's there the next night. Then walk up to the back of a parked car and click its boot. Click again to look in, click a thing to take it, {use} to shut the boot. Then walk away."],
		["took", "There's stuff in the boots. Bring it back to the crate in the booth before somebody sees.",
			"Click something in an open boot to pick it up. You can carry a couple of things.",
			"Go back in through the booth's back door and click the storage crate under the desk to put it in. (Once the old hut's open, there's a second box in there too.)"],
		["sold", "I need somebody who'll buy it, no questions asked.",
			"When a car alarm goes off, go and look at that car. Somebody's been leaving notes.",
			"Once you've read the note on the alarm car, Tom Baxter (Medical Records) comes to the window later that night: bring the note up. Then he waits by the back fence. Look for the glow of his cigarette, walk up and talk to him."],
		["", "Baxter buys. Keep the crate hidden when the supervisor or the police come round.", "", ""]]},
	"hut": {"title": "The old hut", "steps": [
		["pick_lock", "There's an old hut at the back right of the car park, padlocked. Nobody's been in it for years.",
			"Somebody round here must sell something for padlocks.",
			"Walk over to the Nite Stop and buy a pick lock (2 coins). It's ready to use the night after."],
		["hut_open", "I've got a pick lock. Now for that padlock.",
			"Pick locks can snap. If it does, buy another.",
			"Walk to the hut's door at the back right of the lot and click it."],
		["", "The old hut is open. Nobody comes back here: there's a big box for keeping things in. Shut the door behind me, or the police will notice.", "", ""]]},
	## Co-op: the old hut's PC, and the radio link to the booth (night_events.gd, "the radio link").
	"hut_coop": {"title": "The old hut", "steps": [
		["pick_lock", "There's an old hut at the back right of the car park, padlocked. Something's still plugged in in there.",
			"Somebody round here must sell something for padlocks.",
			"Walk over to the Nite Stop and buy a pick lock (2 coins). It's ready to use the night after."],
		["hut_open", "I've got a pick lock. Now for that padlock.",
			"Pick locks can snap. If it does, buy another.",
			"Walk to the hut's door at the back right of the lot and click it."],
		["masts", "The old PC works, but it's on no network at all: just games. Two huts, no cable between them... a radio link? A CB set and an aerial on each hut.",
			"CB sets aren't cheap new. Has anybody round here got one going spare? Look at the cars' roofs, too.",
			"The Nite Stop has a second-hand CB set (5 coins, from night four), and Baxter sells one for 3 if you don't mind where it came from. From night six one parked car a night has a CB aerial on its roof, and a set in its boot. Carry one to the back of the booth and one to the left side of the old hut, and click the wall."],
		["radio_link", "Both masts are up. The old PC should find the radio.",
			"Turn the old PC on and see what it says.",
			"Turn on the old PC in the hut and click \"Set up link\". It takes a couple of minutes, and it carries on if you walk away. Rain slows it down."],
		["", "The radio link is up. The old PC can get online and use NightLink: slower than the booth's, but it can sit there downloading on its own, and the trace goes back to a hut nobody uses (half the risk). HutNet's on both PCs: it sends files across, logs what the old PC does, and the booth can cut the line. Bad weather slows it all down.", "", ""]]},
	"rowc": {"title": "The car in Row C", "steps": [
		["", "Someone sits in a grey car in Row C every night since the flood, and nobody ever gets out. Keep an eye on it.", "", ""]]},
}
const JOB_ORDER := ["tonight", "hack", "side", "hut", "rowc"]

## What I think of each visitor (shown once I've met them).
const PEOPLE := {
	"Sandra Pike": "Staff nurse on Ward 7. Calls me Dave like we've known each other for years. Always shattered.",
	"Michael Adeyemi": "Porter. Jokes about the flood (\"the swimming pool\"). Plays in a band.",
	"Kevin Platt": "Porter. Covered for Mick Doyle. Talks about his dog a lot.",
	"Dr Helen Marsh": "A&E registrar. Always in a terrible hurry. Drives a nice car.",
	"Tom Baxter": "Medical Records. Grey, sweaty, hands shaking. Sells things on, if you know to ask.",
	"Janet Lowe": "Pharmacy. Been coming here eleven years. Notices things.",
	"Mick Doyle": "Porter. Came back from being off sick, in his brother's car.",
	"Doris Fenn": "Ward 7 clerk, retiring at Christmas. Lovely. Printed two newsletters by mistake.",
	"R. Kessler": "Says he's night security from Booth 2. His card ran out in September. He knew my name.",
}

## What I write before I know better: Kevin's dog, Michael's band and Baxter's sideline aren't in the book
## until I've found out.
const PEOPLE_FIRST := {
	"Michael Adeyemi": "Porter. Jokes about the flood (\"the swimming pool\").",
	"Kevin Platt": "Porter. Says he's covering for Mick Doyle.",
	"Tom Baxter": "Medical Records. Friendly enough. His card was a fortnight out of date.",
}

## Mechanics pages: id -> [title, text, what unlocks it ("night:N", "ms:id", "coop", "up:id")].
const MECH := {
	"journal": ["This journal", "{journal} opens it, any time. It tells me what I'm meant to be doing, who I've met and how things work.\n\nTap a job to see what to do next, and make one my main job: it stays in the corner of my eye.\n\nStuck? After a while a \"Need a nudge?\" line turns up under the job.\n\nMy own notes go in the notepad ({notes}).", "night:1"],
	"window": ["The side window", "Cars stop at the side window. Open it, take their ID card and check it against tonight's list: the name, the staff number, the date on the card.\n\nRight person: raise the barrier. Wrong: refuse them.", "night:1"],
	"barrier": ["The barrier", "The two buttons under the side window: green raises the barrier, red lowers it. Let a car through, then lower it again before the next one.", "night:1"],
	"logbook": ["Clocking out", "At 07:00 the shift is over. Turn the PC off and sign the logbook to go home.", "night:1"],
	"notepad": ["My notepad", "{notes} opens the notepad. Write anything: names, numbers, what people said. Some things get written in for me.", "night:1"],
	"plates": ["Number plates", "Click the car's plate to read it. From night two the car has to be the one on the list, too.", "night:2"],
	"pc": ["The PC", "NightWin 95. Click the monitor to lean in, and click it again to use it. There's a web browser, files, and whatever I install.", "night:2"],
	"vehicle_log": ["The vehicle log", "The clipboard under the side window. Type the plate, pick the name, LOG ENTRY.", "up:vehicle_log"],
	"roam": ["Getting up", "{chair} (or the button) gets me out of the chair. {move} to walk, the mouse to look. The door at the back goes out into the car park. {chair} sits back down.\n\nThe keys can be changed: pause, then CONTROLS.", "night:3"],
	"risk": ["Risk", "Everything dodgy I do pushes the risk up: the hospital computer, the boots, what I say to people. Too much and somebody notices.", "ms:risk"],
	"boots": ["Car boots", "Click a boot to open it, click again to look in, click a thing to take it, {use} to shut it. Then walk away and see if I get away clean.\n\nThe more I take, the less likely. A boot left open: the owner rings in. Vans carry the best stuff, and in co-op they need two of us.", "ms:boot"],
	"hutbox": ["The old hut's box", "A second box, in the old hut. The police don't search it... unless they see the door standing open. Then they look, and anything stolen in there is the end of the night. Baxter only buys from the booth's crate.", "ms:hut_open"],
	"crate": ["The crate", "The storage crate under the desk in the booth. Put what I've taken in it, and hide it before anybody checks. Big things (2 spaces) won't hide.", "ms:took"],
	"selling": ["Selling", "Baxter buys what's in the crate, at the back fence. Show him, hear his offer, then name a price. Close enough and he'll take it, silly and he's insulted. What he says tells me how much more of it he'll stand for.\n\nHe's different every night, and you can see it from the booth: how he smokes, whether he keeps still. Some nights he calls me back if I walk away. When he's jumpy he won't touch anything big.\n\nHe tells me what somebody's asked him for. It's worth finding one. And he won't know me if there's a policeman about.", "ms:sold"],
	"nitestop": ["The Nite Stop", "The little shop across the lot. Pick locks for padlocks, and a BootScan that shows what's worth taking in a boot.", "ms:nitestop"],
	"picklock": ["The pick lock", "Opens padlocks, the night after I buy it. It can snap (3 in 10). Then I buy another.", "up:pick_lock"],
	"scanner": ["BootScan", "Shows a price tag over everything in an open boot.", "up:boot_scanner"],
	"nightlink": ["NightLink", "Dial a number, log in, then look somebody up: surname, staff number, number plate or department. Open their record and download it. It only downloads while the PC's on, but if I have to hang up it carries on from where it got to. Still going at 07:00? Leave the PC on and it's there tomorrow.", "ms:hack_installed"],
	"backroom": ["The back room", "bbs.nightowls.net/backroom. People say who they're after and what they'll pay. Find that person's file, haggle, send it. Sending takes a few minutes (longer from the old hut), and the file has to stay on that PC with the PC on until it's gone. If it's still going at 07:00 I can leave the PC on and get paid tomorrow.\n\nOr use the postbox: write to the person instead and ask for money. Read the file first, it says what they're like.\n\nNobody real asks for my name or where I work. New here, no deals, very polite and paying too much: that's the police.", "ms:hack_login"],
	"foundout": ["Being found out", "The signs, in order:\n\nNotices on the hospital's login page. \"2 users on this line\". Dale ringing about it. Keith from I.T. asking questions (I'm meant to be Kevin). The phone ringing once and stopping. Then noise and clicks on the line: hang up before it's all noise.\n\nIf they trace it, the police come and look at the PC a minute later. Delete the files and empty the bin. In the old hut they'd only take the files.", "ms:noticed"],
	"police": ["The police", "A copper walks the lot some nights with a torch. Don't let him find an open boot, or me in one.", "ms:police"],
	"walkie": ["The walkie-talkies", "Co-op: we've each got a radio on our shoulder. {radio}, then a number, and everybody hears it.\n\nWhoever isn't at the window can keep a lookout: call the police in as soon as they show, and whoever's in a boot has time to shut it.\n\nHeavy rain gets into it, and some of the words don't get through.", "coop"],
	"quota": ["The team quota", "In co-op we don't pay bills: there's a target for the night, and we hit it together. Miss it and we do the night again.", "coop"],
}


func setup(p_story) -> void:
	story = p_story
	remote = story.guest
	if not remote:
		var saved = SaveGame.story("journal", {})
		if saved is Dictionary:
			for k in saved:
				if state.has(k) and k != "ready":
					state[k] = saved[k]
	_poll()


# ------------------------------------------------------------------ the host's side
func _process(delta: float) -> void:
	if remote:
		return
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = 1.0
		_poll()
		_tick_nudges(1.0)
	if _dirty:
		_send_t -= delta
		if _send_t <= 0.0:
			_send_t = SEND_EVERY
			_dirty = false
			Net.send("journal", [state])


## Things that are easier to look at than to hook in: upgrades, the PC, the hack, the night's events.
func _poll() -> void:
	if remote or story == null:
		return
	var n: int = story.night
	if SaveGame.has_upgrade("pick_lock"):
		mark("pick_lock")
	if SaveGame.story("hut_open"):
		mark("hut_open")
	if story.events and Net.active():
		if story.events.radio.booth and story.events.radio.hut:
			mark("masts")
		if story.events.radio.linked:
			mark("radio_link")
	if story.hack:
		if story.hack.installed:
			mark("hack_installed")
		if story.hack.state.get("logged_in", false):
			mark("hack_login")
		if not (story.hack.state.get("downloaded", []) as Array).is_empty():
			mark("hack_file")
	if n >= 3 and int(story.risk) > 0:
		mark("risk")
	if story.events:
		if is_instance_valid(story.events.police):
			mark("police")
	for p in (story.notes as String).split("\n"):
		if p.begins_with("Sandra: grey car in Row C"):
			mark("rowc")
	# Mechanics pages.
	for id in MECH:
		if not state.mech.has(id) and _mech_open(str(MECH[id][2])):
			state.mech[id] = true
			_changed()
			if id != "journal" and n >= 1:
				unlocked.emit("New page in your journal: %s" % MECH[id][0])


func _mech_open(rule: String) -> bool:
	var n: int = story.night
	if rule.begins_with("night:"):
		return n >= int(rule.substr(6))
	if rule.begins_with("ms:"):
		return state.ms.has(rule.substr(3))
	if rule.begins_with("up:"):
		return SaveGame.has_upgrade(rule.substr(3))
	if rule == "coop":
		return Net.active() and n >= 3
	return false


## A milestone: something that moves a job on (or opens a page).
func mark(id: String) -> void:
	if remote or state.ms.has(id):
		return
	state.ms[id] = true
	_changed()


## A visitor has been met at the window (or out in the car park).
func met(p: Dictionary) -> void:
	if remote:
		return
	var nm: String = p.get("name", "")
	if nm == "" or state.met.has(nm):
		return
	var keep := {"night": story.night}
	for k in ["role", "dept", "reg", "style", "paint", "skin", "hair", "hair_style", "glasses", "moustache", "shirt", "ghost"]:
		if p.has(k):
			keep[k] = p[k]
	state.met[nm] = keep
	if nm == "R. Kessler":
		mark("kessler")
	_changed()
	unlocked.emit("Journal: %s" % nm)


## A note from a conversation ("Kevin Platt: dog = Biscuit"): it goes on that visitor's page too.
func learn(note: String) -> void:
	if remote:
		return
	var i := note.find(":")
	if i <= 0:
		return
	var who := note.substr(0, i).strip_edges()
	var what := note.substr(i + 1).strip_edges()
	var nm := _match_name(who)
	if nm == "":
		return
	var list: Array = state.facts.get(nm, [])
	if list.has(what):
		return
	list.append(what)
	state.facts[nm] = list
	if nm == "Sandra Pike" and what.contains("Row C"):
		mark("rowc")
	_changed()


## "Dr Marsh" -> "Dr Helen Marsh": the visitor whose name has every word of it.
func _match_name(who: String) -> String:
	var words := who.split(" ", false)
	for nm in PEOPLE:
		var ok := true
		for w in words:
			if not (nm as String).contains(w):
				ok = false
				break
		if ok:
			return nm
	return ""


## Something was taken from a visitor's car.
func took(owner: String, item: String) -> void:
	mark("took")
	if remote or owner == "":
		return
	var list: Array = state.took.get(owner, [])
	list.append(item)
	state.took[owner] = list
	_changed()


func _changed() -> void:
	if not remote:
		var keep := state.duplicate(true)
		keep.erase("ready")
		SaveGame.set_story("journal", keep)
		_dirty = true
	_update_hud()
	changed.emit()


## Nudges: the longer a job sits on the same step, the more help can be asked for.
func _tick_nudges(dt: float) -> void:
	if story.ending:
		return
	for j in jobs():
		var id: String = j.id
		if j.done or (j.nudges as Array).is_empty():
			continue
		var st: Array = _stuck.get(id, ["", 0.0])
		if st[0] != j.step_id:
			st = [j.step_id, 0.0]
			var nd: Dictionary = state.nudge.get(id, {})
			if nd.get("step", "") != j.step_id:
				state.nudge[id] = {"step": j.step_id, "level": 0}
		st[1] = float(st[1]) + dt
		_stuck[id] = st
		var ready := mini((j.nudges as Array).size(), int(float(st[1]) / NUDGE_AFTER))
		if int(state.ready.get(id, 0)) != ready:
			var was := int(state.ready.get(id, 0))
			state.ready[id] = ready
			_changed()
			if ready > was and ready > int(state.nudge.get(id, {}).get("level", 0)) and state.pinned == id:
				unlocked.emit("Stuck? There's a nudge in your journal ({journal}).")


## Asks for the next nudge on a job.
func nudge(id: String) -> void:
	if remote:
		Net.request("j_nudge", [id])
		return
	var nd: Dictionary = state.nudge.get(id, {"step": "", "level": 0})
	var lvl := int(nd.get("level", 0))
	if lvl >= int(state.ready.get(id, 0)):
		return
	nd.level = lvl + 1
	state.nudge[id] = nd
	_changed()


## Makes a job the main one (or unpins it). Co-op: for everyone.
func pin(id: String) -> void:
	if remote:
		Net.request("j_pin", [id])
		return
	state.pinned = "" if state.pinned == id else id
	_changed()


# ------------------------------------------------------------------ co-op
func remote_action(_from: int, what: String, args: Array) -> bool:
	match what:
		"j_pin":
			pin(str(args[0]))
		"j_nudge":
			nudge(str(args[0]))
		_:
			return false
	return true


func guest_event(what: String, a: Array) -> bool:
	if what != "journal":
		return false
	var old: Dictionary = state
	state = a[0]
	if remote:
		for id in state.mech:
			if not old.mech.has(id) and MECH.has(id) and id != "journal":
				unlocked.emit("New page in your journal: %s" % MECH[id][0])
	_update_hud()
	changed.emit()
	return true


## A guest that has just joined gets the whole book.
func send_to(id: int) -> void:
	Net.send_to(id, "journal", [state])


# ------------------------------------------------------------------ reading it
## Every job that has started, in order: {id, title, step_id, text, done_steps, nudges, shown, ready, done, pinned}.
func jobs() -> Array:
	var out := []
	var n: int = story.night
	for id in JOB_ORDER:
		if id == "tonight":
			out.append(_tonight())
			continue
		var d: Dictionary = JOBS["hut_coop" if id == "hut" and Net.active() else id]
		if d.get("coop", false) and not Net.active():
			continue
		match id:
			"hack", "side", "hut":
				if n < 3:
					continue
			"rowc":
				if not state.ms.has("rowc") and not state.ms.has("kessler"):
					continue
		var steps: Array = d.steps
		var at := steps.size() - 1
		var done_steps := []
		for i in steps.size():
			var ms: String = steps[i][0]
			if ms == "" or not state.ms.has(ms):
				at = i
				break
			done_steps.append(_short(steps[i][1]))
		var s: Array = steps[at]
		var nudges := []
		for k in [2, 3]:
			if str(s[k]) != "":
				nudges.append(Settings.keyed(s[k]))
		var step_id := "%s:%d" % [id, at]
		var nd: Dictionary = state.nudge.get(id, {})
		var shown := int(nd.get("level", 0)) if nd.get("step", "") == step_id else 0
		var text: String = s[1]
		if id == "rowc" and state.ms.has("kessler"):
			text = "Someone sits in a grey car in Row C every night, and nobody gets out. Then a man called Kessler came to the window and said \"Row C. Like always.\"\nThe man on the MISSING poster by the door is Roy Kessler."
		out.append({"id": id, "title": d.title, "step_id": step_id, "text": text, "done_steps": done_steps,
			"nudges": nudges, "shown": shown, "ready": int(state.ready.get(id, 0)) if nd.get("step", "") == step_id or shown == 0 else 0,
			"done": s[0] == "" and steps.size() > 1, "open_ended": s[0] == "", "pinned": state.pinned == id})
	return out


func _short(t: String) -> String:
	var i := t.find(".")
	return t.substr(0, i + 1) if i > 0 else t


## Tonight's shift: the objectives box, as a job of its own.
func _tonight() -> Dictionary:
	var hud = story.hud
	var lines := []
	var left := 0
	for o in hud._objectives:
		lines.append([o.text, o.done])
		if not o.done:
			left += 1
	var t := "Get through the night." if lines.is_empty() else ""
	return {"id": "tonight", "title": "Tonight's shift", "step_id": "tonight", "text": t, "list": lines, "done_steps": [],
		"nudges": [], "shown": 0, "ready": 0, "done": false, "open_ended": true, "pinned": state.pinned == "tonight"}


func job(id: String) -> Dictionary:
	for j in jobs():
		if j.id == id:
			return j
	return {}


## Visitors I've met, in the order I met them (night, then name).
func visitors() -> Array:
	var out := []
	for nm in state.met:
		var m: Dictionary = state.met[nm]
		var p := m.duplicate()
		p["name"] = nm
		p["blurb"] = _blurb(nm)
		p["facts"] = state.facts.get(nm, [])
		p["took"] = state.took.get(nm, [])
		out.append(p)
	return out


func _blurb(nm: String) -> String:
	var known: bool = story.flags.get("dealer_note", false) if nm == "Tom Baxter" else state.facts.has(nm)
	if PEOPLE_FIRST.has(nm) and not known:
		return PEOPLE_FIRST[nm]
	return PEOPLE.get(nm, "")


## How many of tonight's regulars I haven't met yet (for the "and N I haven't met" line).
func unmet_count() -> int:
	var n := 0
	for nm in PEOPLE:
		if not state.met.has(nm) and nm != "R. Kessler":
			n += 1
	return n


func guards() -> Array:
	var out := []
	var me: int = story.local_player_id
	var ids: Array = Net.ids() if Net.active() else [me]
	for id in ids:
		var gi: int = Net.guard_of(id) if Net.active() else 0
		var nm: String = Net.label(id) if Net.active() else "Dave"
		var who := ("Dave (me)" if not Net.active() else "Me") if id == me else nm
		var txt := "Night guard, Booth 2, Lot C. On nights since Tuesday the 10th. The hospital flooded the night before, so I got their cars as well. Nobody told me about that." if id == me \
			else "On nights with me: the %s armband. One of us on the window, one out on the lot." % _colour(gi)
		out.append({"key": "guard_%d" % gi, "name": who if id != me or not Net.active() else "Me (%s)" % nm, "guard": gi, "text": txt})
	var roy := "The guard before me, on the MISSING poster by the door. Last seen 29 September, Lot C. His coat's still on the hook."
	if state.ms.has("kessler"):
		roy += "\n\nHe came to the window. Grey, soaked through, card ran out the day he went missing. \"I used to sit where you're sitting.\" He drove into Row C."
	out.append({"key": "roy", "name": "Roy Kessler", "guard": -1, "text": roy})
	return out


func _colour(gi: int) -> String:
	var designs: Array = load("res://scripts/world/player_model.gd").DESIGNS
	return str(designs[gi % designs.size()].colour).to_lower()


func mechanics() -> Array:
	var out := []
	for id in MECH:
		if state.mech.has(id):
			out.append({"id": id, "title": MECH[id][0], "text": Settings.keyed(MECH[id][1])})
	return out


func locked_mechanics() -> int:
	return MECH.size() - mechanics().size()


# ------------------------------------------------------------------ the HUD
## The main job sits at the top of the objectives box.
func _update_hud() -> void:
	if story == null or story.hud == null:
		return
	var id: String = state.pinned
	if id == "":
		story.hud.set_main("")
		return
	var j := job(id)
	if j.is_empty():
		story.hud.set_main("")
		return
	var t: String = j.title
	if id != "tonight":
		t += ": " + _short(str(j.text))
	story.hud.set_main(t)
