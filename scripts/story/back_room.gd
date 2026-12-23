extends Node
## The back room: a board you won't find a link to in the paper, where people pay for what's in the hospital's
## computer (night three on). It's a set of pages in the PC's web browser (bbs.nightowls.net/backroom/).
##
##  * THE BOARD: a few people a night want to know about somebody. They say what they know (a number plate, a
##    job, half a name) and you work out who that is, find their record with NightLink and download it.
##  * HAGGLING: they make an offer. Hold out for more, show them a line of the file, or tell them somebody else
##    wants it. Everybody has a limit and only so much patience, and you can hear both in what they say.
##  * SENDING: a file takes a few minutes to go over (longer from the old hut), and it has to stay on that PC, with
##    the PC on, until it's gone. That's when you get caught with it. It carries on by itself; still going at
##    07:00, the PC can be left on to finish (and so can a download), and you're paid the next night. Switch it
##    off and it carries on from there next time it's on.
##  * THE POSTBOX: or write to the person in the file instead, and see what they'll pay to keep it quiet. Their
##    file says what sort of person they are, if you read it.
##  * NOT EVERYBODY'S A BUYER: from night five some are the police. Brand new, no deals, too polite, too keen,
##    and they want to know where you are.
##  * THE EVIDENCE: a file on a PC is what gets you caught when somebody comes to look at it (night_events.gd).
##    Deleting it only puts it in the Recycle Bin. A file found in the old hut costs you the file, not the night.
##
## CO-OP RULES (docs/design/coop-notes.md): the HOST owns `state` (plain data) and sends it out. Every action
## goes through act(), with the player's id and which PC they're at ("booth" or "hut").

signal changed                 ## the pages want drawing again
signal posted                  ## somebody's answered, or there's a new post
signal plant_sold(hut: bool)   ## host: that was the police

const Records := preload("res://scripts/story/records.gd")
const Gazette := preload("res://scripts/story/gazette.gd")
const HOST := "bbs.nightowls.net"
const ROOT := "/backroom"
const URL := "http://bbs.nightowls.net/backroom/"
const FIRST_NIGHT := 3
const PLANT_NIGHT := 5
const POST_AT := [0.0, 0.0, 200.0, 420.0]     ## seconds into the night each of tonight's posts goes up
## Sending a file: how long the smallest and the biggest take from the booth, and the longest any ever does.
const SEND_MIN := 180.0
const SEND_MAX := 300.0
const SEND_LONGEST := 600.0
const SEND_KB := [44.0, 120.0]
const HUT_SEND := 0.5                         ## the old PC's speed at full signal
const SHARED := 0.75                          ## with something else on the phone line
const MORNING := 6.0                          ## seconds into the next night you find out how it went

## What they say when it stops half way: you changed your mind, or the file's gone from the PC.
const STOPPED := {"steady": "Make your mind up.", "greedy": "Don't mess me about.", "nervous": "Why did you stop? Is somebody there?",
	"desperate": "No, please. Don't stop.", "odd": "you stopped", "plant": "That is no problem. Please try again."}
const HALF := {"steady": "It's stopped. Half a file's no good to me.", "greedy": "Oi. Where's the rest of it?", "nervous": "It's just stopped. What's happened?",
	"desperate": "It's stopped. Is that all there is? Please.", "odd": "the end is missing", "plant": "The file is not complete. Please send it again."}

## Who wants what: who they are on the board, how long they've been on it, how many deals they've done, their
## temper, what they start at and stop at, and what they know.
const JOBS := {
	"lowe": {"from": "grey_man", "since": "1987", "deals": 31, "mood": "steady", "base": 4, "most": 6, "min": 3,
		"ask": "Woman in the hospital chemist's. Eleven years she's been there. Drives a silver hatchback, D310 something. I want whatever they've got on her."},
	"doyle": {"from": "claims_desk", "since": "1988", "deals": 58, "mood": "steady", "base": 3, "most": 5, "min": 3,
		"ask": "Porter by the name of Doyle. Off all last week with his back, he says. We're the ones paying. Was he?"},
	"marsh": {"from": "tuesdays_child", "since": "Sept", "deals": 1, "mood": "desperate", "base": 5, "most": 8, "min": 3,
		"ask": "There was a woman doctor on casualty the night of the 14th of August. Dark green car, F23. She saw my brother. I want to know what she wrote down."},
	"pike": {"from": "matron_f", "since": "1989", "deals": 4, "mood": "steady", "base": 3, "most": 5, "min": 4,
		"ask": "Red car, plate E412 KTV. A nurse of yours by night. I believe she's a nurse of mine by day."},
	"whitcombe": {"from": "nightowl_77", "since": "1986", "deals": 12, "mood": "nervous", "base": 5, "most": 7, "min": 4,
		"ask": "Area supervisor for the car parks. Has a van. Somebody told me he's not supposed to be driving it. He'll be down as a patient."},
	"fenn": {"from": "ruth_49", "since": "Aug", "deals": 2, "mood": "greedy", "base": 2, "most": 4, "min": 4,
		"ask": "My aunt Doris clerks on Ward 7. Says she's 64. There's a house. I'd like to see something official."},
	"hargreaves": {"from": "quiet_life", "since": "this week", "deals": 0, "mood": "desperate", "base": 2, "most": 3, "min": 4,
		"ask": "Big man called Vic. Broke his hand on Saturday. I need to know if they've let him out and where he's gone. I can't pay much. Please."},
	"kessler": {"from": "margaret_k", "since": "this week", "deals": 0, "mood": "desperate", "base": 1, "most": 2, "min": 4,
		"ask": "My neighbour's boy is typing this for me. I only want to know where my husband is. His name is Roy."},
	"prescott": {"from": "inkwell", "since": "1985", "deals": 77, "mood": "greedy", "base": 6, "most": 10, "min": 4,
		"ask": "Councillor Prescott tells us he fell down some steps. What did he tell the doctors? Him, not his wife. Everybody sends me his wife."},
	"adeyemi": {"from": "red_lion", "since": "1988", "deals": 9, "mood": "steady", "base": 3, "most": 4, "min": 4,
		"ask": "Porter with a cream estate, C771. Plays the guitar. Owes me for an amplifier and says he can't lift it. What's up with him?"},
	"platt": {"from": "infirmary_w", "since": "1988", "deals": 15, "mood": "nervous", "base": 4, "most": 6, "min": 5,
		"ask": "Agency porter. White van, talks about his dog. Where did he say he was before you, and what did he say about why he left?"},
	"baxter": {"from": "slowburn", "since": "1987", "deals": 40, "mood": "greedy", "base": 6, "most": 9, "min": 5,
		"ask": "Clerk in Medical Records. Has the shakes. Keeps moving house on me."},
	"okafor": {"from": "copperplate", "since": "1984", "deals": 3, "mood": "nervous", "base": 7, "most": 10, "min": 5,
		"ask": "The Sister on Ward 7 has written to the hospital board twice. I should like to know what about before the rest of the board does."},
	"bed9": {"from": "00217", "since": "29 Sep", "deals": 0, "mood": "odd", "base": 9, "most": 13, "min": 6,
		"ask": "bed 9"},
}

## The police, pretending. "%s" is whoever they've been told to ask for.
const PLANTS := [
	{"from": "j.harris", "offer": 14, "ask": "Good evening. I would like to buy the hospital record of %s. I can pay 14 coins tonight. May I ask where you are based?"},
	{"from": "records_wanted", "offer": 15, "ask": "Hello. I am a genuine buyer. I am looking for the confidential file of %s from Ashford General Hospital. I will pay 15 coins. Do you work near the hospital?"},
	{"from": "a_friend_89", "offer": 13, "ask": "Good evening to you. I require the medical record of %s and will pay 13 coins. Could we meet in person? What is your name?"},
]

## What they say, by temper. "up": a better offer. "top": that's all there is. "last": patience has run out.
const SAY := {
	"steady": {"up": ["%d.", "All right. %d.", "I can go to %d."], "top": ["%d is the price. It doesn't move."], "warn": "Don't push it.",
		"walk": "I'll get it somewhere cheaper. Good night.", "bluff": "No, they don't. Nobody else has asked. Don't be silly.", "peek": "That's the one. %d.",
		"wrong": "That's not who I asked for. Look again.", "bye": "Got it. You've been paid. Don't keep a copy."},
	"greedy": {"up": ["%d, and that's robbery.", "You're having a laugh. %d.", "%d. My children will go hungry."], "top": ["%d. I'm turning my pockets out here."], "warn": "One more and I'm off.",
		"walk": "No. I've gone off it. Keep your file.", "bluff": "Who? ...Never mind who. %d. Not a penny more to anybody.", "peek": "Oh, that is good. That's very good. I mean, it's all right. %d.",
		"wrong": "Who's this? I'm not paying for this. Try again.", "bye": "Lovely. Worth twice that, you know. Too late now."},
	"nervous": {"up": ["Fine. %d. Can we be quick?", "%d. Please don't make this take all night."], "top": ["%d. I shouldn't even be on here."], "warn": "I don't like this. I'm going in a minute.",
		"walk": "No. Forget it. I was never here.", "bluff": "Somebody else knows about this? No. No, no. Goodbye.", "peek": "Don't put it on the board! ...%d.",
		"wrong": "This isn't the right person. Why have I got this? Take it back.", "bye": "Thank you. Please don't write to me again."},
	"desperate": {"up": ["I can find %d.", "%d. I'll borrow it."], "top": ["%d. That's everything. I'm not haggling, I haven't got it."], "warn": "Please don't do this to me.",
		"walk": "I can't. I'll have to find some other way.", "bluff": "Don't sell it to them. Please. %d, I'll find it somehow.", "peek": "Oh God. Yes. That's it. %d.",
		"wrong": "This isn't them. Please. You must be able to find them.", "bye": "Thank you. You don't know what this means."},
	"odd": {"up": ["%d", "%d. it is raining"], "top": ["%d. there is no more here"], "warn": "do not be long",
		"walk": "i will come and ask you myself", "bluff": "there is nobody else here", "peek": "yes. he talks about you. %d",
		"wrong": "no. the wet one", "bye": "thank you dave"},
	"plant": {"up": ["Yes, of course. %d coins. What is your name, please?", "That is no problem at all. %d coins. Which part of Ashford are you in?", "Certainly. %d coins. Are you there now?"],
		"top": ["%d coins."], "warn": "", "walk": "", "bluff": "I understand. I will pay %d coins. Please tell me who the other buyer is.", "peek": "Excellent. That is exactly the kind of thing. %d coins.",
		"wrong": "Any record will do. Thank you.", "bye": "Thank you very much. That is most helpful. Please stay where you are."},
}
const PATIENCE := {"steady": 3, "greedy": 4, "nervous": 2, "desperate": 3, "odd": 4, "plant": 99}

## Letters: what comes back. (Who does what is in records.gd.)
const LETTER := {
	"pay": ["It's in the envelope. Please don't write to me again.", "There. That's what you asked for. Now leave me alone."],
	"short": "I haven't got %d. I've got %d. That's the truth.",
	"half": "%d. That's my lot. You can whistle for the rest.",
	"rest": "...All right. %d. But that's the last you'll get from me.",
	"pushed": "I told you what I'd got. Do what you like. I'm ringing the hospital.",
	"tells": "I've thought about it. No. I've given your letter to the hospital, and they've given it to the police.",
	"boss": "Whoever this is: I've had a tidy up in the office. Some reports about one of my lads have gone in the bin. That's what I can do. We're even.",
	"boss_coop": "Whoever this is: petty cash. %d. We're even.",
	"keith": "Fair enough. I've got a crossword here. I won't be looking at the phone line tonight. One night.",
	"bites": "I know where this was posted. I had a look round your hut while you were busy.",
}

## What they say at the side window afterwards: once each.
const HEARD := {
	"pike": {"sold": "Fairlawns have let me go. Somebody sent them my file. Who'd do that, Dave?", "paid": "I had a letter. Never mind. I'm short this week, that's all.", "told": "Somebody's got hold of my file. If anyone asks about me, you ring the ward."},
	"adeyemi": {"sold": "They've had me in about my back. Somebody told somebody.", "paid": "Skint. Don't ask. Some letter.", "told": "Somebody's writing letters about people's files. You heard anything?"},
	"platt": {"sold": "Wolverton rang me. At home. How'd they get my number?", "paid": "", "told": "I had a letter about my file. Took it straight to Keith. He's going to find out who it was."},
	"marsh": {"sold": "A family have got hold of something they shouldn't have. There'll be a tribunal. It's been a long day.", "paid": "", "told": "I've had a letter, about a patient. My husband has it now. I'd not want to be whoever sent it."},
	"lowe": {"sold": "They're counting my shelves, love. Eleven years, and they're counting my shelves.", "paid": "Hiya, Dave. ...Sorry. Not sleeping. It's nothing.", "told": "Somebody's been in the hospital's computer, Dave. They've got my file."},
	"baxter": {"sold": "Two fellas outside mine this morning. Nobody's got that address. Nobody.", "paid": "Somebody's been writing to me. As if I had anything left.", "told": "There's letters going about. Watch yourself."},
	"doyle": {"sold": "The insurance have stopped my money. They'd got it in writing. From where, eh?", "paid": "Had a bill I wasn't expecting. Don't ask.", "told": "Somebody's got my file off the hospital. I've told them."},
	"fenn": {"sold": "I'm finishing on Friday, love. Not Christmas. Something about my birthday. Never mind.", "paid": "I had ever such a horrid letter, Dave. I sent them what I had.", "told": "I had ever such a horrid letter, Dave. I gave it to Sister."},
}

const MAIL := {"from": "(no name)", "subj": "you were seen", "unread": true, "body":
"You rang the hospital's computer tonight and it let you in.\n\nDon't worry. We're not them.\n\nThere are people who'd pay to know what's in there. Not all of\nit. One person at a time. They post in the back room:\n\n     bbs.nightowls.net/backroom\n\nRead the rules first. And don't tell anybody on there your name.\nNobody real will ask."}

var story
var state := {
	"jobs": [],                       # tonight's posts: {id, who, status, offer, left, thread, busy, what, peeked, bluffed, plant?}
	"letters": {},                    # record id -> {status, ask, offer, thread, busy}
	"files": {"booth": {}, "hut": {}},# whose records are on which PC: id -> "disk" or "bin"
	"deals": 0,
	"uploads": {"booth": {}, "hut": {}},   # what each PC's sending: {job, rec, free, p (0..1), secs, left, why, night?}
	"power": {"booth": false, "hut": false},   # which PCs are on
}
## Host only.
var _clock := 0.0
var _queue: Array = []                ## tonight's posts that aren't up yet
var _next := {}                       ## job id / "@record" -> what happens when they've finished typing
var _done: Array = []                 ## jobs sold on other nights
var _marks := {}                      ## record id -> "sold" / "paid" / "told" (what they'll say at the window)
var _heard: Array = []
var _dirty := false
var _sent_t := 0.0
var _scan_t := 0.0
var _last_owner := {"booth": 1, "hut": 1}
var _mailed := false
var _closed := false                  ## everybody's gone home: whatever happens now happens overnight
var left_on := false                  ## the booth's PC was left on when everybody went home
var _night_get := {}                  ## a download left running last night: {rec, side, p, cut}
var _news: Array = []                 ## what happened on the PCs while everybody was off
var _tick := 0.0
var rng := RandomNumberGenerator.new()
var persist := true                   ## off in tests


func setup(p_story) -> void:
	story = p_story
	rng.randomize()
	if story.has_signal("pc_added"):
		story.pc_added.connect(func(_station): put_files_back("hut"))
	if story.guest:
		return
	var saved: Dictionary = SaveGame.story("back_room", {}) if persist and SaveGame.story("back_room", {}) is Dictionary else {}
	state.deals = int(saved.get("deals", 0))
	_done = (saved.get("done", []) as Array).duplicate()
	_marks = (saved.get("marks", {}) as Dictionary).duplicate()
	_heard = (saved.get("heard", []) as Array).duplicate()
	_mailed = bool(saved.get("mailed", false))
	for r in saved.get("letters", {}):
		state.letters[r] = {"status": saved.letters[r], "ask": 0, "offer": 0, "thread": [], "busy": 0.0}
	for side in ["booth", "hut"]:
		state.files[side] = (saved.get("files", {}).get(side, {}) as Dictionary).duplicate()
	_from_last_night(saved)
	left_on = bool(saved.get("left_on", false))
	_pick_jobs(story.night)
	if story.hack:
		story.hack.cool_off(float(saved.get("heat", 0.0)))


## Whatever was still coming or going at the end of last night. If the PC was left on it's finished by now.
func _from_last_night(saved: Dictionary) -> void:
	if story.hack:
		story.hack.state.partial = (saved.get("partial", {}) as Dictionary).duplicate()
	for side in saved.get("uploads", {}):
		var u: Dictionary = (saved.uploads[side] as Dictionary).duplicate(true)
		if u.is_empty():
			continue
		var j: Dictionary = u.post
		u.erase("post")
		j.at = "last night"
		state.jobs.append(j)
		state.uploads[side] = u
	var g: Dictionary = saved.get("get", {})
	if g.is_empty() or story.hack == null:
		return
	var nm := Records.file_name(g.rec)
	if g.cut:
		_news.append("The hospital hung up on the PC in the night. What there is of %s will keep." % nm)
		return
	state.files[g.side][g.rec] = "disk"
	story.hack.state.partial.erase(g.rec)
	story.hack.state.downloaded.append(g.rec)
	_news.append("%s finished downloading while you were off%s." % [nm, ". It's on the old PC" if g.side == "hut" else ""])


## Host, as the night ends: anything still running on a PC that's been left on goes on all day.
func overnight() -> void:
	for side in state.uploads:
		if not (state.uploads[side] as Dictionary).is_empty():
			state.uploads[side]["night"] = can_send(side)
	_night_get = {}
	left_on = bool(state.power.booth)
	if story.hack and story.hack.state.downloading != "":
		var side: String = "hut" if story.hack.state.via_hut else "booth"
		if bool(state.power[side]):
			_night_get = {"rec": story.hack.state.downloading, "side": side,
				"cut": story.hack.stage() >= 3 or float(story.hack.state.noise) > 0.0}
	save()
	_closed = true


## What the PC's in the middle of ("" = nothing): "sending LOWE_J.TXT".
func running(side: String) -> String:
	if not (state.uploads[side] as Dictionary).is_empty() and bool(state.power[side]):
		return "sending %s" % Records.file_name(state.uploads[side].rec)
	if story.hack and story.hack.state.downloading != "" and bool(story.hack.state.via_hut) == (side == "hut"):
		return "downloading %s" % Records.file_name(story.hack.state.downloading)
	return ""


## Everything worth keeping for the next night (it's undone with the rest if the night's lost).
func save() -> void:
	if not persist or story.guest:
		return
	var letters := {}
	for r in state.letters:
		if state.letters[r].status in ["paid", "told"]:
			letters[r] = state.letters[r].status
	var ups := {}
	for side in state.uploads:
		var u: Dictionary = state.uploads[side]
		if not u.is_empty():
			ups[side] = u.duplicate(true)
			ups[side]["post"] = job(u.job).duplicate(true)
	var part := {}
	if story.hack:
		part = story.hack.state.partial.duplicate()
		if story.hack.state.downloading != "":
			part[story.hack.state.downloading] = story.hack.state.progress
	SaveGame.set_story("back_room", {"uploads": ups, "partial": part, "get": _night_get.duplicate(), "left_on": left_on, "deals": state.deals, "done": _done.duplicate(), "marks": _marks.duplicate(), "heard": _heard.duplicate(),
		"letters": letters, "files": state.files.duplicate(true), "heat": story.hack.heat if story.hack else 0.0, "mailed": _mailed})


## Tonight's posts: people whose job hasn't been done yet, the easier ones first, and maybe a policeman.
func _pick_jobs(night: int) -> void:
	_queue.clear()
	var can := []
	for id in JOBS:
		if night >= int(JOBS[id].min) and not id in _done and job(id).is_empty():   # (or they're waiting since last night)
			can.append(id)
	if can.size() < 2:                    # everybody's been served: they come back with more questions
		_done.clear()
		for id in JOBS:
			if night >= int(JOBS[id].min) and not id in can and job(id).is_empty():
				can.append(id)
	for i in range(can.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = can[i]
		can[i] = can[j]
		can[j] = t
	var tonight: Array = can.slice(0, POST_AT.size())
	if night >= PLANT_NIGHT and tonight.size() > 1 and job("plant").is_empty() and (night == PLANT_NIGHT or rng.randf() < 0.5):
		tonight[rng.randi_range(1, tonight.size() - 1)] = "plant"
	for i in tonight.size():
		_queue.append([POST_AT[i], tonight[i]])


func _post(id: String) -> void:
	var j: Dictionary
	if id == "plant":
		var p: Dictionary = PLANTS[rng.randi() % PLANTS.size()]
		var whos := ["lowe", "prescott", "marsh", "okafor", "baxter"]
		var who: String = whos[rng.randi() % whos.size()]
		j = {"id": id, "who": who, "from": p.from, "since": "today", "deals": 0, "mood": "plant", "ask": str(p.ask) % Records.plain_name(who), "offer": int(p.offer)}
	else:
		var d: Dictionary = JOBS[id]
		j = {"id": id, "who": id, "from": d.from, "since": d.since, "deals": d.deals, "mood": d.mood, "ask": d.ask, "offer": int(d.base)}
	j.merge({"status": "open", "left": PATIENCE[j.mood], "thread": [], "busy": 0.0, "what": "", "sending": "", "peeked": false, "bluffed": false, "at": NightClock.time_text()})
	state.jobs.append(j)
	posted.emit()
	_touch()


func job(id: String) -> Dictionary:
	for j in state.jobs:
		if j.id == id:
			return j
	return {}


## The most they'd ever pay: a bit more once you're known, and once they've seen a line of it.
func _most(j: Dictionary) -> int:
	if j.id == "plant":
		return int(j.offer) + 2
	return int(JOBS[j.id].most) + (1 if int(state.deals) >= 4 else 0) + (1 if j.peeked else 0) + (1 if j.bluffed and j.mood == "desperate" else 0)


# ------------------------------------------------------------------ actions
## The one way in: what = "more" / "bluff" / "peek" / "send" / "free" (args: job id, and for the last three a
## record id), "letter" (record id, coins) and "take" / "insist" (record id).
func act(what: String, args: Array, player_id: int, side: String) -> Dictionary:
	if story.guest:
		Net.request("br", ["act", what, args, side])
		return {"ok": true, "msg": ""}
	var why := _allowed(player_id, side)
	if why != "":
		return {"ok": false, "msg": why}
	var a := str(args[0]) if args.size() > 0 else ""
	if what in ["letter", "take", "insist"]:
		return _letter(what, a, int(args[1]) if args.size() > 1 else 0, side)
	var j := job(a)
	if j.is_empty() or j.status != "open" or float(j.busy) > 0.0:
		return {"ok": false, "msg": "They're not answering."}
	if what == "stop":
		return _stop(j, side)
	if j.sending != "":
		return {"ok": false, "msg": "It's on its way to them."}
	var rec := str(args[1]) if args.size() > 1 else ""
	if what in ["send", "free"] and not (state.uploads[side] as Dictionary).is_empty():
		return {"ok": false, "msg": "This computer's still sending %s. One at a time." % Records.file_name(state.uploads[side].rec)}
	if what in ["peek", "send", "free"] and not state.files[side].get(rec, "") == "disk":
		return {"ok": false, "msg": "That file isn't on this computer."}
	var say: Dictionary = SAY[j.mood]
	match what:
		"more":
			_me(j, ["More than that.", "It cost me to get this. More.", "You can do better."][mini(PATIENCE[j.mood] - int(j.left), 2) if j.mood != "plant" else 0])
			_haggle(j, say)
		"bluff":
			if j.bluffed:
				return {"ok": false, "msg": "You've tried that."}
			j.bluffed = true
			_me(j, "Somebody else is asking after them too.")
			match j.mood:
				"nervous":
					_after(j, {"text": say.bluff, "status": "gone"})
				"steady", "odd":
					j.left = int(j.left) - 1
					_after(j, _patience(j, say, say.bluff))
				_:
					var up := mini(int(j.offer) + 2, _most(j))
					_after(j, {"text": say.bluff % up, "offer": up})
		"peek":
			if j.peeked:
				return {"ok": false, "msg": "They've seen it."}
			_me(j, "\"%s...\"" % str(Records.info(rec).text).split("\n")[0].left(34))
			if rec != j.who and j.mood != "plant":
				j.left = int(j.left) - 1
				_after(j, _patience(j, say, say.wrong))
			else:
				j.peeked = true
				var up := mini(int(j.offer) + 1, _most(j))
				_after(j, {"text": say.peek % up, "offer": up})
		"send", "free":
			_me(j, "It's on its way. %s." % ("For %d" % j.offer if what == "send" else "Keep your money"))
			j.sending = side
			var secs := send_secs(rec)
			state.uploads[side] = {"job": j.id, "rec": rec, "free": what == "free", "p": 0.0, "secs": secs, "left": secs / maxf(_send_rate(side, secs), 0.1), "why": ""}
			story.hud.tip("sending", "Sending a file takes a few minutes, and it has to stay on that PC until it's gone. It carries on by itself while the PC's on. Still going at 07:00? The PC can be left on to finish.")
			if side == "hut" and story.events and story.events.link:
				story.events.link.add_log("SENDING %s OUT" % Records.file_name(rec))
		_:
			return {"ok": false, "msg": ""}
	_touch()
	return {"ok": true, "msg": ""}


func _haggle(j: Dictionary, say: Dictionary) -> void:
	if j.mood == "plant":                # (always a yes. That's how you can tell.)
		var more := mini(int(j.offer) + 3, 30)
		_after(j, {"text": (_pick(say.up) if more > int(j.offer) else _pick(say.top)) % more, "offer": more})
		return
	var most := _most(j)
	j.left = int(j.left) - 1
	if int(j.offer) >= most:
		if int(j.left) > 0:              # (they've told you: the next one may be the last)
			j.left = int(j.left) - 1
		_after(j, _patience(j, say, _pick(say.top) % j.offer))
		return
	if int(j.left) < 0:
		_after(j, {"text": say.walk, "status": "gone"})
		return
	var up := int(j.offer) + maxi(1, int(ceil((most - int(j.offer)) / 2.0)))
	_after(j, _patience(j, say, _pick(say.up) % up, up))


## Their answer, with how close they are to walking out added to it. That's the only warning there is.
func _patience(j: Dictionary, say: Dictionary, text: String, offer := -1) -> Dictionary:
	if int(j.left) < 0:
		return {"text": say.walk, "status": "gone"}
	var out := {"text": text + ("  " + str(say.warn) if int(j.left) == 0 and say.warn != "" else "")}
	if offer >= 0:
		out["offer"] = offer
	return out


func _pick(a: Array) -> String:
	return a[rng.randi() % a.size()]


func _me(j: Dictionary, text: String) -> void:
	j.thread.append(["you", text])


## They answer in a few seconds.
func _after(j: Dictionary, what: Dictionary) -> void:
	j.busy = rng.randf_range(2.5, 5.0)
	j.what = "typing"
	_next[j.id] = what


# ------------------------------------------------------------------ sending a file
## Seconds a file takes to send from the booth.
static func send_secs(rec: String) -> float:
	return lerpf(SEND_MIN, SEND_MAX, clampf((float(Records.info(rec).get("kb", 40)) - SEND_KB[0]) / (SEND_KB[1] - SEND_KB[0]), 0.0, 1.0))


## How fast it goes from here (times the booth's speed; 0 = not at all). Never so slow that it'd take all night.
func _send_rate(side: String, secs: float) -> float:
	var k := 1.0
	if side == "hut":
		var link = story.events.link if story.events else null
		if link == null or not link.online() or link.lost():
			return 0.0
		k = HUT_SEND * link.rate()
	var lines := 0                         # (one phone line between the lot)
	for s in state.uploads:
		if s != side and not (state.uploads[s] as Dictionary).is_empty() and bool(state.power[s]):
			lines += 1
	if story.hack and story.hack.state.downloading != "":
		lines += 1
	return maxf(k * (SHARED if lines > 0 else 1.0), secs / SEND_LONGEST)


func any_sending() -> bool:
	for side in state.uploads:
		if not (state.uploads[side] as Dictionary).is_empty() and bool(state.power[side]):
			return true
	return false


func can_send(side: String) -> bool:
	return bool(state.power[side]) and (side == "booth" or (story.events != null and story.events.link != null and story.events.link.online()))


func _send_frame(delta: float) -> void:
	_tick -= delta
	for side in state.uploads:
		var u: Dictionary = state.uploads[side]
		if u.is_empty():
			continue
		if u.get("night", false):          # (left on last night)
			if _clock >= MORNING:
				_arrived(side)
			continue
		var j := job(u.job)
		if state.files[side].get(u.rec, "") != "disk":
			_cut_short(j, side, HALF)
			continue
		var rate := _send_rate(side, u.secs)
		var why := "" if can_send(side) and rate > 0.0 else ("The computer's off." if not bool(state.power[side]) else "There's no line.")
		if why == "":
			u.p = minf(1.0, float(u.p) + delta * rate / float(u.secs))
			u.left = float(u.secs) * (1.0 - float(u.p)) / rate
			if u.p >= 1.0:
				_arrived(side)
				continue
		if _tick <= 0.0 or why != u.why:
			u.why = why
			_touch(false)
	if _tick <= 0.0:
		_tick = 1.0


func _arrived(side: String) -> void:
	var u: Dictionary = state.uploads[side]
	var j := job(u.job)
	state.uploads[side] = {}
	j.sending = ""
	_sold(j, {"sent": u.rec, "free": u.free, "side": side})
	var text := "%s has got %s. " % [j.from, Records.file_name(u.rec)]
	if j.status != "sold":
		text += "It's the wrong person."
	elif int(j.price) > 0:
		text += "They've paid %s." % _coins(int(j.price))
	else:
		text += "Nothing's been paid in." if not u.free else "You let them have it."
	story.hud.notify(("It finished sending while you were off: " if u.get("night", false) else "") + text, 6.0)
	posted.emit()
	_touch()


## Stop sending (their choice of when: it's all got to go again).
func _stop(j: Dictionary, side: String) -> Dictionary:
	if j.sending == "":
		return {"ok": false, "msg": "Nothing's being sent."}
	if j.sending != side:
		return {"ok": false, "msg": "It's going from the other computer."}
	_me(j, "Hold on. I've stopped it.")
	_cut_short(j, side, STOPPED)
	return {"ok": true, "msg": ""}


func _cut_short(j: Dictionary, side: String, lines: Dictionary) -> void:
	state.uploads[side] = {}
	j.sending = ""
	j.left = int(j.left) - 1
	_after(j, _patience(j, SAY[j.mood], lines[j.mood]))
	_touch()


func _allowed(player_id: int, side: String) -> String:
	if side == "hut":
		if story.events == null or story.events.link == null or not story.events.link.online():
			return "No connection."
		var ho: int = story.events.hut_pc_owner
		return "%s is using the old PC." % Net.label(ho) if ho != 0 and ho != player_id else ""
	var bo: int = story.hack.pc_owner if story.hack else 0
	return "%s is using this PC." % Net.label(bo) if bo != 0 and bo != player_id else ""


# ------------------------------------------------------------------ letters
func _letter(what: String, rec: String, ask: int, side: String) -> Dictionary:
	var p := Records.info(rec)
	if not p.has("nerve"):
		return {"ok": false, "msg": "There's nothing in that to write about."}
	if what == "letter":
		if state.files[side].get(rec, "") != "disk":
			return {"ok": false, "msg": "That file isn't on this computer."}
		if state.letters.has(rec):
			return {"ok": false, "msg": "They've had one letter. That's enough."}
		ask = clampi(ask, 1, 20)
		var l := {"status": "sent", "ask": ask, "offer": 0, "busy": rng.randf_range(20.0, 35.0), "thread": [["you", "I've read your file. %d coins and nobody else does." % ask]]}
		state.letters[rec] = l
		_risk(4, side)
		match str(p.nerve):
			"tells":
				_next["@" + rec] = {"text": LETTER.tells, "status": "told"}
			"boss":
				_next["@" + rec] = {"text": LETTER.boss if not Net.active() else LETTER.boss_coop % 3, "status": "paid", "do": "boss"}
			"keith":
				_next["@" + rec] = {"text": LETTER.keith, "status": "paid", "do": "keith"}
			"bites":
				_next["@" + rec] = {"text": LETTER.bites, "status": "told", "do": "bites"}
			"haggles":
				var half := maxi(1, int(p.most) / 2)
				if ask <= half:
					_next["@" + rec] = {"text": _pick(LETTER.pay), "status": "paid", "coins": ask}
				else:
					_next["@" + rec] = {"text": LETTER.half % half, "status": "answered", "offer": half}
			_:
				if ask <= int(p.most):
					_next["@" + rec] = {"text": _pick(LETTER.pay), "status": "paid", "coins": ask}
				else:
					_next["@" + rec] = {"text": LETTER.short % [ask, int(p.most)], "status": "answered", "offer": int(p.most)}
		_touch()
		return {"ok": true, "msg": ""}
	var l2: Dictionary = state.letters.get(rec, {})
	if l2.is_empty() or l2.status != "answered" or float(l2.busy) > 0.0:
		return {"ok": false, "msg": ""}
	l2.busy = rng.randf_range(8.0, 14.0)
	if what == "take":
		l2.thread.append(["you", "That'll do."])
		_next["@" + rec] = {"text": _pick(LETTER.pay), "status": "paid", "coins": int(l2.offer)}
	else:
		l2.thread.append(["you", "Not enough."])
		if p.nerve == "haggles":
			var all := mini(int(p.most), int(l2.ask))
			_next["@" + rec] = {"text": LETTER.rest % all, "status": "paid", "coins": all}
		else:
			_next["@" + rec] = {"text": LETTER.pushed, "status": "told"}
	_touch()
	return {"ok": true, "msg": ""}


func _letter_back(rec: String, r: Dictionary) -> void:
	var l: Dictionary = state.letters[rec]
	l.thread.append(["them", r.text])
	l.status = r.status
	l.offer = int(r.get("offer", l.offer))
	if r.has("coins"):
		l["got"] = int(r.coins)
		story.paid_for_file(int(r.coins))
	match str(r.get("do", "")):
		"boss":
			if Net.active():
				story.paid_for_file(3)
			else:
				SaveGame.data["reports"] = maxi(0, SaveGame.reports() - 2)
				story._update_status()
		"keith":
			if story.hack:
				story.hack.add_heat(-40.0)
				story.hack.keith_off = true
		"bites":
			var n := mini(3, story.money)
			if n > 0:
				story.paid_for_file(-n)
				story.hud.notify("Three coins have gone from the drawer." if n == 3 else "Somebody's been in the drawer.", 5.0)
	if r.status == "told" and not r.has("do"):
		_heat(25.0)
		_risk(10, "booth")
	elif r.status == "paid" and not r.has("do"):
		_heat(3.0)
	if r.status in ["paid", "told"]:
		_mark(rec, r.status)


# ------------------------------------------------------------------ the host's side
func _process(delta: float) -> void:
	if story == null or _closed:
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.7
		_scan()
	if story.guest:
		return
	_run(delta)
	_sent_t -= delta
	if _dirty and _sent_t <= 0.0:
		_sent_t = 0.2
		_dirty = false
		changed.emit()
		Net.send("br_state", [state])


func _run(delta: float) -> void:
	if story.started:
		_clock += delta
	while not _queue.is_empty() and _clock >= float(_queue[0][0]):
		_post(str(_queue.pop_front()[1]))
	if not _mailed and story.hack and story.hack.state.logged_in:   # the first time in: somebody noticed
		_mailed = true
		get_tree().create_timer(12.0).timeout.connect(func():
			mail_in()
			Net.send("br_mail", []))
	if _clock >= MORNING and not _news.is_empty():
		story.hud.notify(str(_news.pop_front()), 7.0)
	_send_frame(delta)
	for j in state.jobs:
		if float(j.busy) <= 0.0:
			continue
		j.busy = maxf(0.0, float(j.busy) - delta)
		if j.busy > 0.0:
			continue
		var r: Dictionary = _next.get(j.id, {})
		_next.erase(j.id)
		j.what = ""
		j.thread.append(["them", r.get("text", "...")])
		j.offer = int(r.get("offer", j.offer))
		j.status = r.get("status", j.status)
		posted.emit()
		_touch()
	for rec in state.letters:
		var l: Dictionary = state.letters[rec]
		if float(l.busy) <= 0.0:
			continue
		l.busy = maxf(0.0, float(l.busy) - delta)
		if l.busy <= 0.0:
			var r2: Dictionary = _next.get("@" + str(rec), {})
			_next.erase("@" + str(rec))
			if not r2.is_empty():
				_letter_back(rec, r2)
			posted.emit()
			_touch()


## The file's gone across. Is it who they asked for?
func _sold(j: Dictionary, r: Dictionary) -> void:
	var say: Dictionary = SAY[j.mood]
	var rec: String = r.sent
	if rec != j.who and j.mood != "plant":
		j.left = int(j.left) - 1
		var back := _patience(j, say, say.wrong)
		j.thread.append(["them", back.text])
		j.status = back.get("status", j.status)
		return
	j.thread.append(["them", say.bye])
	j.status = "sold"
	j["price"] = 0 if r.free or j.id == "plant" else int(j.offer)
	state.deals = int(state.deals) + 1
	if j.price > 0:
		story.paid_for_file(j.price)
	if j.id == "plant":
		_risk(25, r.side)
		plant_sold.emit(r.side == "hut")
		return
	if not r.free:
		_risk(3, r.side)
	_heat(4.0 if not state.letters.has(rec) else 15.0)   # (they were promised nobody else would see it)
	_done.append(j.id)
	Gazette.record({"k": "files"})       # (somebody at the hospital will wonder, and tell the paper)
	_mark(rec, "sold")


func _mark(rec: String, what: String) -> void:
	_marks[rec] = what
	_heard.erase(rec)


func _heat(n: float) -> void:
	if story.hack:
		story.hack.add_heat(n)


func _risk(n: int, side: String) -> void:
	story.add_risk(int(ceil(n * (0.5 if side == "hut" else 1.0))))


func _touch(keep := true) -> void:
	_dirty = true
	if keep and not story.guest:
		save()


## Something extra for a visitor to say at the side window (once), if this has touched them.
func heard(person: String) -> String:
	for rec in _marks:
		var p := Records.info(rec)
		if p.get("who", "") == person and not rec in _heard:
			var line: String = HEARD.get(rec, {}).get(_marks[rec], "")
			if line != "":
				_heard.append(rec)
				save()
				return line
	if person == "Kevin Platt" and story.hack and story.hack.stage() >= 2 and not "@kevin" in _heard:
		_heard.append("@kevin")
		return "Funny thing. Keith says I was on the hospital's computer at three this morning. I was asleep. Biscuit'll tell you."
	return ""


# ------------------------------------------------------------------ whose files are on which PC
func has_file(side: String, rec: String) -> bool:
	return state.files[side].has(rec)


func _os(side: String) -> Node:
	if side == "hut":
		return story.events.hut_pc.desktop if story.events and story.events.hut_pc else null
	return story.world.props.desktop if story.world else null


## The machine that says what's on a PC: whoever's at it, or was last (their copy is the one that's changed).
func _mine(side: String) -> bool:
	var owner: int = (story.events.hut_pc_owner if story.events else 0) if side == "hut" else (story.hack.pc_owner if story.hack else 0)
	if owner != 0:
		_last_owner[side] = owner
	var who: int = _last_owner[side]
	if Net.active() and not Net.ids().has(who):
		who = 1
	return who == story.local_player_id


func _scan() -> void:
	for side in ["booth", "hut"]:
		var os := _os(side)
		if os == null or not _mine(side):
			continue
		var on: bool = os.state == "running"
		if on != bool(state.power[side]):
			if on and not (state.uploads[side] as Dictionary).is_empty():
				os.open_app("upload")          # (it carries on from where it was)
			if story.guest:
				Net.request("br", ["power", side, on])
			else:
				state.power[side] = on
				_touch()
		var now := on_disk(os.vfs)
		if now == state.files[side]:
			continue
		if story.guest:
			Net.request("br", ["files", side, now])
		else:
			set_files(side, now)


## Host: what's on a PC has changed.
func set_files(side: String, now: Dictionary, from := 1) -> void:
	var gone := []
	var bin := []
	for rec in state.files[side]:
		if not now.has(rec):
			gone.append(rec)
	for rec in now:
		if now[rec] == "bin" and state.files[side].get(rec, "") != "bin":
			bin.append(rec)
	state.files[side] = now
	if from != story.local_player_id:
		tidy(side, gone, bin)
	if not gone.is_empty() or not bin.is_empty():
		Net.send("br_tidy", [side, gone, bin])
	_touch()


## Host: everything on that PC's gone (the police have had it).
func wipe(side: String) -> void:
	var all: Array = state.files[side].keys()
	tidy(side, all, [])
	state.files[side] = {}
	Net.send("br_tidy", [side, all, []])
	_touch()


## Everyone else's copy of that PC follows.
func tidy(side: String, gone: Array, bin: Array) -> void:
	var os := _os(side)
	if os == null:
		return
	for path in _paths(os.vfs.root, ""):
		var rec: String = Records.whose(os.vfs.read(path))
		if rec in gone:
			os.vfs.delete(path)
		elif rec in bin and not path.to_upper().begins_with("C:\\RECYCLED"):
			os.vfs.to_bin(path)


## The records on a PC's disk: id -> "disk", or "bin" if the Recycle Bin's the only place it is.
static func on_disk(vfs) -> Dictionary:
	var out := {}
	for path in _paths(vfs.root, ""):
		var rec: String = Records.whose(vfs.read(path))
		if rec == "":
			continue
		if not path.to_upper().begins_with("C:\\RECYCLED"):
			out[rec] = "disk"
		elif not out.has(rec):
			out[rec] = "bin"
	return out


static func _paths(node: Dictionary, at: String) -> Array:
	var out := []
	for k in node.kids:
		var n: Dictionary = node.kids[k]
		var p: String = n.name if at == "" else at + "\\" + n.name
		if n.type == "dir":
			out.append_array(_paths(n, p))
		else:
			out.append(p)
	return out


## The start of a night: what was left on the PCs last night is still there.
func put_files_back(side: String) -> void:
	var os := _os(side)
	if os == null:
		return
	for rec in state.files[side]:
		var dir := "C:\\RECYCLED" if state.files[side][rec] == "bin" else "C:\\DOWNLOADS"
		os.vfs.make_dir(dir)
		os.vfs.write(dir + "\\" + Records.file_name(rec), Records.text(rec))


func mail_in() -> void:
	var os := _os("booth")
	if os:
		var m: Dictionary = MAIL.duplicate()
		m["date"] = "Tonight"
		os.deliver(m)


# ------------------------------------------------------------------ co-op
func remote(from: int, args: Array) -> void:
	match str(args[0]):
		"act":
			var r := act(str(args[1]), args[2], from, str(args[3]))
			if r.msg != "":
				Net.send_to(from, "br_msg", [r.msg])
		"power":
			state.power[str(args[1])] = bool(args[2])
			_touch()
		"files":
			_last_owner[str(args[1])] = from
			set_files(str(args[1]), args[2], from)


func state_in(s: Dictionary) -> void:
	var before := _count(state)
	state = s
	if _count(s) > before:
		posted.emit()
	changed.emit()


static func _count(s: Dictionary) -> int:
	var n: int = s.jobs.size()
	for j in s.jobs:
		n += j.thread.size()
	for r in s.letters:
		n += s.letters[r].thread.size()
	return n


func send_to(id: int) -> void:
	Net.send_to(id, "br_state", [state])
	Net.send_to(id, "br_files", [])


# ------------------------------------------------------------------ the pages
## Is this address ours?
static func is_ours(host: String, path: String) -> bool:
	return host == HOST and (path.to_lower() + "/").begins_with(ROOT + "/") and SaveGame.night() >= FIRST_NIGHT


const HEAD := "<html><head><title>%s</title></head><body bgcolor=#0a0a0a text=#b8b8b8 link=#d8b040 vlink=#d8b040>"
const FOOT := "<hr><p><font size=2><a href=\"%s\">The board</a> &nbsp;|&nbsp; <a href=\"%spost\">The postbox</a> &nbsp;|&nbsp; <a href=\"%srules\">Rules</a> &nbsp;|&nbsp; {{TIME}}</font></p></body></html>"


func page(path: String, query: String, side: String) -> String:
	var p := path.to_lower().trim_suffix("/").substr(ROOT.length()).trim_prefix("/")
	var foot := FOOT % [URL, URL, URL]
	match p:
		"":
			return HEAD % "the back room" + _board_page() + foot
		"job":
			return HEAD % "the back room" + _job_page(query, side) + foot
		"post":
			return HEAD % "the postbox" + _post_page(side) + foot
		"rules":
			return HEAD % "the back room - rules" + RULES + foot
	return ""


const RULES := """<h2>Rules</h2>
<p>One person at a time. Nobody buys the whole hospital.</p>
<p><b>Nobody here will ask who you are.</b> Not your name, not where you work, not to meet. If somebody does, they're not one of us. Look how long they've been here and how many deals they've done.</p>
<p><b>Haggle, but listen.</b> People tell you when they've had enough. Once they've gone they've gone.</p>
<p><b>Don't keep it.</b> When it's sold, delete it, and then empty the bin. The bin's the first place they look.</p>
<p><b>Sending takes a while.</b> A few minutes, more over a bad line. It has to stay on your computer till it's gone, and so does the computer. You can walk away from it. Plenty of people leave it going all night.</p>
<h3>When the hospital's on to you</h3>
<ul><li>The login page starts putting up notices. Read them.
<li>It says 2 users on your line, and you're only one.
<li>Somebody comes on and asks you a question. Know who you're meant to be.
<li>Your phone rings once and stops. That's them checking the number.
<li>The line goes noisy, then it clicks. <b>Hang up.</b> Leave it a while. What you'd got so far will keep.</ul>
<p>If they get your number, somebody will come and look at your computer. You'll have about a minute.</p>
<h3>The postbox</h3>
<p>We'll carry a letter to anybody in Ashford and they won't know who it's from. Read their file first. It'll tell you who pays and who goes straight to the police.</p>"""


func _coins(n: int) -> String:
	return "%d coin%s" % [n, "" if n == 1 else "s"]


func _board_page() -> String:
	var t := "<h2>the back room</h2><p><font size=2>If you were given this address, you know what it's for. %s done.</font></p>" % ("You've no deals" if int(state.deals) == 0 else "%d deal%s" % [state.deals, "" if int(state.deals) == 1 else "s"])
	if state.jobs.is_empty():
		return t + "<p>Nobody's about yet. It's early.</p>"
	t += "<p>"
	for i in range(state.jobs.size() - 1, -1, -1):
		var j: Dictionary = state.jobs[i]
		var pay := "<b><font color=#8fd08f>%s</font></b>" % _coins(int(j.offer))
		if j.status == "sold":
			pay = "<font color=#707070>sold</font>"
		elif j.status == "gone":
			pay = "<font color=#707070>gone</font>"
		elif j.sending != "":
			pay += " <font color=#707070>(sending)</font>"
		t += "<a href=\"%sjob?id=%s\"><b>%s</b></a> &nbsp; %s &nbsp; <font size=2>here since %s, %d deals</font><br>%s<br><br>" % [URL, j.id, j.from, pay, j.since, int(j.deals), _start_of(str(j.ask))]
	return t.trim_suffix("<br><br>") + "</p>"


## The first line or so of a post, cut at a word.
static func _start_of(ask: String) -> String:
	if ask.length() <= 96:
		return ask
	return ask.left(96).rsplit(" ", true, 1)[0].trim_suffix(".") + "..."


func _do(what: String, args: Array) -> String:
	return "%sdo?%s=%s" % [URL, what, "/".join(args)]


func _thread(t: Array, them: String) -> String:
	var out := ""
	for l in t:
		out += "<br><b><font color=%s>%s</font></b>: %s" % ["#d8d8d8" if l[0] == "you" else "#d8b040", "you" if l[0] == "you" else them, l[1]]
	return out


func _job_page(query: String, side: String) -> String:
	var j := job(query.get_slice("=", 1).get_slice("&", 0))
	if j.is_empty():
		return "<h2>gone</h2><p>That post isn't here any more.</p>"
	var t := "<p><font size=2>%s has been here since %s. %d deals. Posted %s.</font></p>" % [j.from, j.since, int(j.deals), j.at]
	t += "<p><b><font color=#d8b040>%s</font></b>: %s<br><b><font color=#d8b040>%s</font></b>: I'll pay %s." % [j.from, j.ask, j.from, _coins(PLANT_FIRST(j) if j.id == "plant" else int(JOBS[j.id].base))]
	t += _thread(j.thread, j.from) + "</p>"
	if j.status == "sold":
		t += "<hr><p>%s" % ("Nothing's been paid in." if j.id == "plant" else ("Paid: %s." % _coins(int(j.price)) if int(j.price) > 0 else "You let them have it."))
		if not (state.files[side] as Dictionary).is_empty():
			t += " <b>There's still hospital files on this computer.</b>"
		return t + "</p>"
	if j.status == "gone":
		return t + "<hr><p><i>%s has left.</i></p>" % j.from
	if float(j.busy) > 0.0:
		return t + "<p><i>%s is typing...</i></p>" % j.from
	if j.sending != "":
		var u: Dictionary = state.uploads[j.sending]
		if u.is_empty():
			return t
		var n := int(float(u.p) * 20.0)
		t += "<p>Sending %s%s<br><font color=#8fd08f>%s</font><font color=#404040>%s</font> %d%%<br><i>%s</i></p>" % [Records.file_name(u.rec), "" if j.sending == side else " from the other computer",
			"#".repeat(n), "#".repeat(20 - n), n * 5, u.why + " It'll carry on when it can." if u.why != "" else "Sending: %s left." % Records.how_long(float(u.left))]
		t += "<p><font size=2>Leave the file where it is until it's gone. It carries on by itself while the computer's on.</font></p>"
		return t + ("<ul><li><a href=\"%s\">Stop sending it</a></ul>" % _do("stop", [j.id]) if j.sending == side else "")
	t += "<p>On the table: <b><font color=#8fd08f>%s</font></b></p><ul>" % _coins(int(j.offer))
	t += "<li><a href=\"%s\">Hold out for more</a>" % _do("more", [j.id])
	if not j.bluffed:
		t += "<li><a href=\"%s\">Say somebody else wants it too</a>" % _do("bluff", [j.id])
	var here := _files_here(side)
	var busy: Dictionary = state.uploads[side]
	for rec in here:
		if not j.peeked:
			t += "<li><a href=\"%s\">Show them one line of %s</a>" % [_do("peek", [j.id, rec]), Records.file_name(rec)]
		if not busy.is_empty():
			continue
		var secs := send_secs(rec)
		t += "<li><a href=\"%s\"><b>Send %s for %s</b></a> <font size=2>(%s)</font>" % [_do("send", [j.id, rec]), Records.file_name(rec), _coins(int(j.offer)), Records.how_long(secs / maxf(_send_rate(side, secs), 0.1))]
		if j.id in ["kessler", "hargreaves"] and rec == j.who:
			t += "<li><a href=\"%s\">Send %s and tell them to keep their money</a>" % [_do("free", [j.id, rec]), Records.file_name(rec)]
	t += "</ul>"
	if not busy.is_empty():
		t += "<p><font size=2>This computer's still sending %s. One at a time.</font></p>" % Records.file_name(busy.rec)
	if here.is_empty():
		t += "<p><font size=2>You've got nothing on this computer to send. Work out who they mean, find them in the hospital's computer and download their file.</font></p>"
	return t


## What the policeman first offered (his offers only ever go up).
static func PLANT_FIRST(j: Dictionary) -> int:
	for p in PLANTS:
		if p.from == j.from:
			return int(p.offer)
	return int(j.offer)


func _files_here(side: String) -> Array:
	var out := []
	for rec in state.files[side]:
		if state.files[side][rec] == "disk":
			out.append(rec)
	out.sort()
	return out


func _post_page(side: String) -> String:
	var t := "<h2>the postbox</h2><p>We'll take a letter to anybody. They won't know it's from you. Whether they pay is up to them.</p>"
	var none := true
	var seen := []
	for rec in _files_here(side) + state.letters.keys():
		if rec in seen or not Records.info(rec).has("nerve"):
			continue
		seen.append(rec)
		none = false
		var nm := Records.plain_name(rec)
		t += "<hr><h3>%s</h3>" % nm
		if not state.letters.has(rec):
			t += "<p>You have their file. Read it before you write. Ask for:</p><p>"
			for n in [2, 4, 6, 10]:
				t += "<a href=\"%s\"><b>%d coins</b></a> &nbsp;&nbsp; " % [_do("letter", [rec, n]), n]
			t += "</p>"
			continue
		var l: Dictionary = state.letters[rec]
		t += "<p>" + _thread(l.thread, nm).trim_prefix("<br>") + "</p>"
		if float(l.busy) > 0.0:
			t += "<p><i>The letter's on its way. Give them a minute.</i></p>"
		elif l.status == "answered":
			t += "<p><a href=\"%s\"><b>Take the %s</b></a> &nbsp;&nbsp; <a href=\"%s\">Tell them it's not enough</a></p>" % [_do("take", [rec]), _coins(int(l.offer)), _do("insist", [rec])]
		elif l.status == "paid":
			t += "<p><font color=#8fd08f>%s</font></p>" % ("They paid %s." % _coins(int(l.got)) if l.has("got") else "Settled.")
		else:
			t += "<p><font color=#e07060>They told somebody.</font></p>"
	if none:
		t += "<hr><p>You haven't got anything on anybody. You need their file on this computer first.</p>"
	return t
