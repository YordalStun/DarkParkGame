extends RefCounted
## Haggling with Baxter, face to face. You show him some things from the crate, he makes an offer, and you
## name your price until one of you gives in.
##
##  * MOODS: he's different every night, and you can see it before he opens his mouth (how he smokes, whether
##    he keeps still) and hear it when he does. The mood sets where he starts, where he stops, how much of it
##    he'll put up with, and what happens if you walk away.
##  * HE WANTS SOMETHING: somebody's asked him for one particular thing, and it's worth a lot more that night.
##    He tells you the night before, so you can go looking for it.
##  * YOUR PRICE: near enough and he takes it. A bit steep and he meets you part way. Silly and he's insulted.
##    What he says is the only sign of how much patience he's got left.
##  * WALKING AWAY: some nights he calls you back. Some nights he doesn't.
##  * HE REMEMBERS: leave him something and he starts higher next time. Wind him up and he starts lower.
##
## CO-OP: only the host has one of these. view() is what the guard doing the haggling sees (plain data), and
## act() takes what they pressed. The most he'd pay is never in view().

## open/most: where he starts and stops, as a share of what the things are worth. left: how often you can push.
const MOODS := {
	"steady": {"open": 0.85, "most": 1.2, "left": 3, "back": false, "smoke": 7.0, "shake": 0.0},
	"greedy": {"open": 0.6, "most": 1.3, "left": 4, "back": true, "smoke": 9.5, "shake": 0.0},
	"jumpy": {"open": 0.9, "most": 1.1, "left": 1, "back": false, "smoke": 3.6, "shake": 0.35},
	"desperate": {"open": 1.0, "most": 1.6, "left": 3, "back": true, "smoke": 4.6, "shake": 0.15},
	"rough": {"open": 0.75, "most": 1.25, "left": 2, "back": true, "smoke": 7.0, "shake": 1.0},
}
const WANT_K := 1.6            ## how much more the thing he's been asked for is worth to him

## Things somebody might have asked him for (all things you'd find in a boot).
const WANTS := ["tv", "vcr", "camcorder", "camera", "boombox", "typewriter", "golf", "records", "guitar", "briefcase", "toolbox", "cigs", "fishing", "radio"]

const SAY := {
	"steady": {
		"hello": ["You again. Go on. What've you got?", "Evening, Dave. Quiet one. Show me, then."],
		"offer": ["%d for that. That's fair, that is.", "Call it %d."],
		"up": ["%d. I'm meeting you halfway.", "Go on. %d."],
		"stuck": ["I've said %d. I meant it.", "%d. That's what it's worth to me."],
		"daft": ["Be serious. %d.", "I'm a records clerk, Dave, not Harrods. %d."],
		"warn": "I'm not doing this all night.",
		"final": "Right, that's enough. %d. Yes or no.",
		"deal": ["%d. Pleasure doing business. You never saw me.", "Done. %d. Mind how you go."],
		"walk": "Suit yourself. Night, then.",
		"ok": "Me? I'm all right. Bit of a cough. ...Nobody ever asks me that.",
	},
	"greedy": {
		"hello": ["Dave! My favourite. Let's see what you're robbing me with tonight.", "Go on, make me laugh. What've you got?"],
		"offer": ["%d. And I'm being kind.", "Look at the state of it. %d."],
		"up": ["%d. You're taking food off my table.", "%d, and that's you putting the boot in."],
		"stuck": ["%d. I'm turning my pockets out here.", "There isn't any more. %d."],
		"daft": ["Ha! No. %d.", "Did you bang your head on the way over? %d."],
		"warn": "One more and I'm shutting up shop.",
		"final": "Shop's shut. %d, and only because I walked all the way out here.",
		"deal": ["%d. You drive a hard bargain, you do.", "%d. My old mum'll go without. You never saw me."],
		"back": "All right, all right, come here. %d. Don't make me shout across a car park.",
		"walk": "Go on, then. See who else is stood out here at this hour.",
		"ok": "Never better. Don't try it on, Dave, I invented that one.",
	},
	"jumpy": {
		"hello": ["Did anyone see you? Anyone? Quick, then. What is it?", "Keep your voice down. What've you got? Be quick."],
		"offer": ["%d. Come on, come on.", "%d. Yes? Can we go?"],
		"up": ["Fine. %d. Now can we go?", "%d. Please. There's somebody by that car."],
		"stuck": ["%d! It's %d, Dave!", "%d. I'm not stood here for the good of my health."],
		"daft": ["What? No! %d. Who's that over there?", "%d. Stop messing about."],
		"warn": "I'm going in a second. I mean it.",
		"final": "",
		"deal": ["%d. There. Go. Don't walk with me.", "%d. You never saw me. I mean it, you never saw me."],
		"walk": "Good. Fine. I'm off.",
		"ok": "Why? Who's asking? Did somebody ask you that?",
		"big": "I'm not being seen carrying that. Not tonight.",
	},
	"desperate": {
		"hello": ["Thank God. Tell me you've got something.", "You're late. No, you're not. Sorry. What've you got?"],
		"offer": ["%d. Is that enough? Say that's enough.", "I can do %d. I can do it now."],
		"up": ["%d. I'll owe somebody else.", "%d. Take it. Please."],
		"stuck": ["%d. That's what's in my pocket, Dave. All of it.", "I've got %d. I haven't got any more to have."],
		"daft": ["I can't. I can't do that. %d.", "Don't do this to me. %d."],
		"warn": "I haven't got time for this. They're not patient people.",
		"final": "%d. That's it. If you want more you'll have to come to the funeral.",
		"deal": ["%d. You've saved my neck. I'm not joking.", "%d. Good. Good. That'll do them till Friday."],
		"back": "No, wait. Wait. Dave. %d. Don't go.",
		"walk": "Dave? ...Dave. Come on.",
		"ok": "I said I'd have something for them tonight. I've not got anything for them, Dave. So. You tell me.",
	},
	"rough": {
		"hello": ["Give me a second. ...Right. What've you got?", "Sorry. Sorry. It's cold, isn't it? Is it cold? Show me."],
		"offer": ["I don't know. %d?", "%d. I think. Is that right?"],
		"up": ["%d. I can't do the sums. %d.", "Go on. %d."],
		"stuck": ["%d. I need to sit down.", "It's %d. I've said, haven't I? I've said."],
		"daft": ["No. No, that's... no. %d.", "I'm ill, Dave, I'm not stupid. %d."],
		"warn": "I can't stand up much longer.",
		"final": "%d. I'm going home in a minute, whatever you say.",
		"deal": ["%d. Ta. You didn't see me like this.", "%d. Thanks, Dave. Mind the wet."],
		"back": "Hang on. Hang on. %d. My head's not right tonight.",
		"walk": "All right. Yes. Night.",
		"ok": "Not really, no. It comes and goes. ...Thanks. Here, %d. For asking.",
	},
}
## His address has got out (somebody sold his file): he's only ever jumpy, and he knows it was somebody.
const SOLD_HELLO := "Somebody's been selling my address. Not you, is it? No. ...Make it quick, then."
const PAID_HELLO := "Somebody's been writing me letters. I'm down three coins this week, so don't start."
const FIRST := "Go on, then. Let's have a look."
const COPPER := "Copper. I don't know you. Walk."

## How he looks, by how much patience is left (nobody says it out loud).
const LOOKS := {
	"steady": ["He's stopped listening.", "He looks at his watch.", "He taps the ash off his cigarette.", "He's in no hurry."],
	"greedy": ["He's buttoned his coat.", "He's stopped smiling.", "He's enjoying himself a bit less.", "He's enjoying himself.", "He's enjoying himself."],
	"jumpy": ["He's half turned to go.", "He keeps looking past you, at the road."],
	"desperate": ["He won't look at you.", "He's rubbing his face.", "He keeps feeling in his pockets.", "He's stood too close to you."],
	"rough": ["He's holding on to the fence.", "He's shivering.", "He's grey, and sweating, and it's not a warm night."],
}

var mood := "steady"
var want := ""                 ## the thing he's been asked for tonight
var trust := 0                 ## -2..4, kept between nights
var left := 3                  ## how often he'll still be pushed
var lot: Array = []            ## what's on the table (item ids)
var offer := 0
var first := 0                 ## what he opened with for this lot
var say := ""
var stage := "show"            ## "show" (you're picking what to show him), "talk", "done", "gone"
var final := false             ## he's had enough: take it or leave it
var asked_ok := false
var called_back := false
var price := 0                 ## what it went for (stage "done")
var _limit := 0
var rng := RandomNumberGenerator.new()


## `seed_hello`: something particular he opens with tonight instead of his usual line.
func setup(p_mood: String, p_want: String, p_trust: int, hello := "") -> void:
	mood = p_mood if MOODS.has(p_mood) else "steady"
	want = p_want
	trust = clampi(p_trust, -2, 4)
	left = MOODS[mood].left
	rng.randomize()
	say = hello if hello != "" else _pick(SAY[mood].hello)


## What a thing's worth to him tonight (before he starts being himself about it).
func worth(id: String) -> int:
	var v := int(BootItems.info(id)[1])
	return int(ceil(v * WANT_K)) if id == want else v


## He won't be seen with a telly under his arm when he's jumpy.
func refuses(id: String) -> bool:
	return BootItems.is_story(id) or (mood == "jumpy" and BootItems.is_big(id))


func value(ids: Array) -> int:
	var t := 0
	for id in ids:
		t += worth(id)
	return t


func act(what: String, arg = null) -> void:
	match what:
		"show":
			_show(arg if arg is Array else [])
		"ask":
			if stage == "talk" and not final:
				_ask(int(arg))
		"shake":
			if stage == "talk":
				_deal(offer)
		"ok":
			if not asked_ok and stage in ["show", "talk"]:
				_are_you_ok()
		"another":           # put it away and show him something else
			if stage == "talk":
				stage = "show"
				lot = []
		"walk":
			_walk()


func _show(ids: Array) -> void:
	lot = ids.filter(func(id): return not refuses(id))
	if lot.is_empty():
		return
	var v := value(lot)
	var m: Dictionary = MOODS[mood]
	first = maxi(1, int(round(v * (float(m.open) + 0.04 * trust))))
	_limit = maxi(first, int(round(v * (float(m.most) + 0.03 * maxi(trust, 0)))))
	if v >= 3:                       # (there's always something in it if you try)
		_limit = maxi(_limit, first + 1)
	offer = first
	stage = "talk"
	called_back = false
	if left < 0 or final:            # you've already worn him out tonight
		final = true
		say = _line("final")
		return
	say = _line("offer")
	if want in lot:
		say = "Is that %s? That's the very thing. " % BootItems.info(want)[0] + say


## You've named your price.
func _ask(a: int) -> void:
	if a <= offer:
		_deal(offer)
		return
	var gap := _limit - offer
	if a <= _limit:
		if a - offer <= maxi(1, int(gap * 0.5)):
			_deal(a)
			return
		offer += int(ceil((a - offer) * 0.5))
		_push(1, "up")
	elif a - _limit > maxi(2, int(value(lot) * 0.5)):
		_push(2, "daft")
	elif gap > 0:
		offer += int(ceil(gap * 0.5))
		_push(1, "up")
	else:
		_push(1, "stuck")


func _push(n: int, line: String) -> void:
	left -= n
	if left < 0:
		trust = maxi(trust - 1, -2)
		if mood == "jumpy":
			stage = "gone"
			say = SAY.jumpy.walk
			return
		final = true
		offer = first                # (what he'd have given you at the start)
		say = _line("final")
		return
	say = _line(line)
	if left == 0:
		say += "  " + str(SAY[mood].warn)


## You start walking. Some nights he calls you back (once). Others he lets you go.
func _walk() -> void:
	if stage == "talk" and not final and not called_back and MOODS[mood].back and offer < _limit:
		called_back = true
		offer += maxi(1, int((_limit - offer) * 0.6))
		say = _line("back")
		return
	if stage == "talk" and not final:
		left = maxi(left - 1, 0)      # (he'll remember if you come back)
	stage = "gone"
	say = SAY[mood].walk


func _are_you_ok() -> void:
	asked_ok = true
	if mood == "rough":
		left = maxi(left, 0) + 2
		final = false
		trust = mini(trust + 1, 4)
		if stage == "talk":
			offer = mini(offer + 1, _limit)
			say = _line("ok")
		else:
			say = "Not really, no. It comes and goes. ...Thanks. Nobody asks."
		return
	if mood == "steady":
		trust = mini(trust + 1, 4)
	elif mood == "jumpy":
		left = maxi(left - 1, 0)
	say = SAY[mood].ok


func _deal(n: int) -> void:
	offer = n
	price = n
	stage = "done"
	if n < _limit and not final:     # you left him something
		trust = mini(trust + 1, 4)
	left = maxi(left, 1)
	say = _line("deal")


func _line(key: String) -> String:
	var l = SAY[mood][key]
	var s: String = _pick(l) if l is Array else l
	return s.replace("%d", str(offer))


func _pick(a: Array) -> String:
	return a[rng.randi() % a.size()]


func looks() -> String:
	var l: Array = LOOKS[mood]
	return l[0] if final else l[clampi(left, 0, l.size() - 1)]


## You've come back to him on the same night: he's in the same mood, and just as tired of you.
func again() -> void:
	stage = "show"
	lot = []
	say = _pick(SAY[mood].hello)


## What the guard doing the talking sees.
func view(stash: Array) -> Dictionary:
	var goods := []
	for i in stash.size():
		if not BootItems.is_story(stash[i]):
			goods.append({"i": i, "id": stash[i], "wants": stash[i] == want, "no": refuses(stash[i])})
	return {"stage": stage, "say": say, "looks": looks(), "offer": offer, "final": final, "goods": goods, "lot": lot.duplicate(),
		"ok": not asked_ok, "back": called_back, "guide": value(lot)}


## What he'd like next time: something, not the same as tonight.
func next_want() -> String:
	var a := WANTS.filter(func(id): return id != want)
	return a[rng.randi() % a.size()]


## Tonight's mood. Selling his file leaves him jumpy; the first time you deal with him he keeps it simple.
static func tonight(r: RandomNumberGenerator, first_time: bool, last := "") -> String:
	if first_time:
		return "steady"
	var bag := ["steady", "steady", "greedy", "greedy", "jumpy", "desperate", "rough"].filter(func(m): return m != last)
	return bag[r.randi() % bag.size()]
