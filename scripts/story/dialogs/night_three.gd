extends RefCounted
## Night three (Sunday 15th October 1989) and on: the regulars, each with their own conversation at the
## side window (dialog format: ../dialog.gd). The ward rings to add Doris. Kevin Platt is on the printed
## list now, and Mick Doyle finally turns up, in the wrong car.
##
## Night four on uses the same people, but they know Dave by now: `arrivals(.., night)` swaps in their
## "again" lines (LATER), Dale's call changes (dale_call(night)), and each night has its own date.
##
## NPC knowledge for the boots: Michael has a guitar in his (a gig the next evening), Dr Marsh's husband's
## camera bag is in hers. The hacking clue: Kevin's dog is called Biscuit (the hospital password).
##
## About six cars a night, from a rotating pool (docs/design/night-three-lore.md): Kevin always comes
## (the Biscuit clue), Doris comes after the ward rings to add her (the printed newsletter), and four
## more are drawn from POOL. Tom Baxter (Medical Records, the "dealer") is held back: he only turns
## up once the player has found the dealer note on the alarm car.

## The printed list (night two's, plus Kevin).
const LIST := [
	{"name": "ADEYEMI, Michael", "staff_no": "40388", "dept": "Porter", "reg": "C771 PFM"},
	{"name": "BAXTER, Tom", "staff_no": "40562", "dept": "Medical Records (Admin)", "reg": "A456 GNB"},
	{"name": "DOYLE, Mick", "staff_no": "40391", "dept": "Porter", "reg": "D501 NKA"},
	{"name": "LOWE, Janet", "staff_no": "40115", "dept": "Pharmacy", "reg": "D310 YXE"},
	{"name": "MARSH, Dr Helen", "staff_no": "31105", "dept": "Registrar - A&E", "reg": "F23 HLM"},
	{"name": "PIKE, Sandra", "staff_no": "40217", "dept": "Staff Nurse - Ward 7", "reg": "E412 KTV"},
	{"name": "PLATT, Kevin", "staff_no": "40612", "dept": "Porter", "reg": "B908 RWD"},
]

## Mick Doyle: on the list, but not in the car on it. Turn him away.
const MICK := {"name": "Mick Doyle", "role": "Porter", "dept": "Portering Services", "staff_no": "40391", "expires": "02 / 1991",
	"reg": "F882 LCV", "paint": Color(0.3, 0.32, 0.2), "style": "4x4", "skin": Color(0.86, 0.68, 0.56), "hair": Color(0.35, 0.22, 0.12),
	"shirt": Color(0.6, 0.6, 0.62), "moustache": true, "admit": false, "delay": 30.0,
	"greet": ["Evening. Mick Doyle. Back from the dead."],
	"ok": "Champion.", "drive": "Ta, pal.", "refused": "You're joking. It's my brother's! ...Fine. I'll walk.",
	"why": "His car (F882 LCV) wasn't the one on the list (D501 NKA). A different car doesn't come in."}


const POOL := ["Sandra Pike", "Michael Adeyemi", "Dr Helen Marsh", "Janet Lowe", "Mick Doyle"]
const FROM_POOL := 4


## What they say as they pull up (their night-one lines are about Friday the 13th, and Kevin "hadn't met"
## Dave). Night three, then night four on.
const GREET := {
	"Sandra Pike": [["Evening, Dave. Sunday night. The ward's already heaving, and I'm not even in."],
		["Evening, Dave. Another one. I've forgotten what daylight looks like."]],
	"Michael Adeyemi": [["Alright Dave? Night six of the swimming pool. They'll give us gondolas soon."],
		["Alright Dave? Same face, same car. Still raining, in case you hadn't noticed."]],
	"Kevin Platt": [["Evening, Dave. Me again. Kevin."],
		["Evening, Dave."]],
	"Dr Helen Marsh": [["Hello again. Marsh, A&E."],
		["Evening. Marsh. Before you ask: my own car."]],
	"Janet Lowe": [["Hiya Dave. Only me."],
		["Hiya Dave. Only me again."]],
}
## Kessler: a little worse every night (night three first).
const KESSLER := [
	["...", "It's raining in here, Dave.", "You know me. I used to sit where you're sitting."],
	["...", "Still here, Dave. Still cold.", "Did Margaret ring you? Don't tell her where I am."],
	["...", "You can't see the lines in Row C any more. The water's come up.", "Let me in. Just to get warm."],
	["...", "They took my coat off the hook, didn't they? No. It's still there.", "Row C, Dave. You know the way."],
]
## Night four on: their opening line at the window (and any reply that only made sense the first time).
## "a/1" swaps the text of node a's second option.
const LATER := {
	"n3_sandra": {"a": "Another night on Ward 7. Nobody wants it, Dave. Nobody.",
		"c": "Three off sick now. I'll be lucky to sit down before six."},
	"n3_michael": {"a": "Alright Dave. Still somebody going through boots in here, you know. It's all anyone talks about at break.",
		"a/3": "You're cheerful tonight.",
		"e": "Another gig tomorrow! Guitar's in the boot again. Seven o'clock, the Red Lion. You never come."},
	"n3_kevin": {"a": "Me again. Biscuit had me up at five again, before you ask.",
		"c": "Dog. Biscuit. Spaniel. Up at five, every day. Daft as a brush.",
		"d": "Mick's back on, so it's two of us now. Thank God."},
	"n3_helen": {"a": "My own car again, you'll be pleased to hear.",
		"c": "It's fine now. And my husband's camera bag is still in the boot. He'll never learn."},
	"n3_janet": {"a": "Me again. Pharmacy's still open, before you ask.",
		"a/1": "Still raining, then.",
		"c": "Water under the bridge, love. Lots of water."},
	"n3_mick": {"a": "Mick Doyle. Still my brother's car, before you start. Mine's still off the road."},
	"doris_window": {"a": "Hello again, Dave love! Still raining, I see. Did you read my newsletter?",
		"b": "Here's my card. And have another newsletter, they keep printing two. Don't ask me why.",
		"c": "Everyone and their dog, love. Here, another newsletter. The printer keeps doing two.",
		"d": "Christmas, I'm finished! Not long now. Here, another newsletter, the printer keeps doing two."},
}


## A night's date: night three is Sunday 15th October 1989, and every night after is the next day.
## Returns [long text with the shift times, short "MON 16 OCT 1989"].
static func date_for(night: int) -> Array:
	var t := Time.get_unix_time_from_datetime_dict({"year": 1989, "month": 10, "day": 15, "hour": 12}) + (night - 3) * 86400
	var d := Time.get_datetime_dict_from_unix_time(t)
	var days := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
	var months := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	var day: int = d.day
	var th := "th"
	if day % 100 < 11 or day % 100 > 13:
		th = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][day % 10]
	var wd: String = days[d.weekday]
	var mo: String = months[d.month - 1]
	return ["%s %d%s %s %d  -  23:00 to 07:00" % [wd, day, th, mo, d.year],
		"%s %d %s %d" % [wd.substr(0, 3).to_upper(), day, mo.substr(0, 3).to_upper(), d.year]]


## Night four on: what changed in a conversation now they all know Dave.
static func later(convo: Dictionary) -> Dictionary:
	var c: Dictionary = convo.duplicate(true)
	var swap: Dictionary = LATER.get(c.id, {})
	for k in swap:
		var at: PackedStringArray = str(k).split("/")
		if not c.nodes.has(at[0]):
			continue
		if at.size() > 1:
			c.nodes[at[0]].options[int(at[1])].text = swap[k]
		else:
			c.nodes[k].text = swap[k]
	return c


## `taken`: what's been stolen from whose boot on other nights (they've noticed).
static func arrivals(night_one: Array, night := 3, taken := {}) -> Array:
	var pool := POOL.duplicate()
	pool.shuffle()
	var tonight: Array = pool.slice(0, FROM_POOL) + ["Kevin Platt", "R. Kessler"]
	var out := []
	for p in night_one:
		var d: Dictionary = p.duplicate(true)
		if not tonight.has(d.name):
			continue
		match d.name:
			"Sandra Pike":
				d.admit = true
				d.convo = sandra()
			"Michael Adeyemi":
				d.admit = true
				d.convo = michael_robbed() if "guitar" in taken.get(d.name, []) else michael()
			"Kevin Platt":
				d.admit = true
				d.erase("why")
				d.convo = kevin()
			"Dr Helen Marsh":
				d.admit = true
				d.convo = helen_robbed() if "camera" in taken.get(d.name, []) else helen()
			"Janet Lowe":
				d.admit = true
				d.convo = janet()
			"R. Kessler":
				d.greet = KESSLER[mini(night - 3, KESSLER.size() - 1)].duplicate()
		if GREET.has(d.name):
			d.greet = GREET[d.name][0 if night <= 3 else 1].duplicate()
		if d.has("convo") and night >= 4:
			d.convo = later(d.convo)
		out.append(d)
	if tonight.has("Mick Doyle"):
		var m: Dictionary = MICK.duplicate(true)
		m.convo = mick() if night <= 3 else later(mick())
		if night >= 4:
			m.greet = ["Evening, Dave. Mick. Don't start."]
		out.insert(out.size() - 1, m)   # before the 3am car
	return out


## Tom Baxter, the dealer: Medical Records (non-clinical admin), and clearly unwell. He comes in later
## in the night, once the dealer note has been found. Card in date, right car.
static func baxter(night_one: Array) -> Dictionary:
	for p in night_one:
		if p.name == "Tom Baxter":
			var d: Dictionary = p.duplicate(true)
			d.admit = true
			d.expires = "09 / 1990"
			d.erase("why")
			d.skin = Color(0.86, 0.8, 0.72)   # grey and sweaty
			d.greet = ["...Evening.", "Don't mind me. Bit under the weather."]
			d.ok = "Ta."
			d.drive = "...Yeah. Night."
			d.refused = "Fine. Fine. I'm not well anyway."
			d.convo = tom()
			d.baxter = true
			return d
	return {}


## The ward rings (night three on) to add Doris Fenn to tonight's list.
const ADDED := {"name": "FENN, Doris", "staff_no": "40021", "dept": "Ward Clerk - Ward 7", "reg": "B377 OWF"}


static func ward_call(night := 3) -> Array:
	if night >= 4:
		return [
			["Ward 7", "Hello, car park? Ward Seven, Sister Okafor again."],
			["Ward 7", "Doris Fenn's covering for us again tonight. FENN, Doris, four-oh-oh-two-one. Same little blue Metro."],
			["Ward 7", "I know, I know. Put her on your list, love. Thank you."],
		]
	return [
		["Ward 7", "Hello? Is that the car park? Ward Seven here, Sister Okafor."],
		["Ward 7", "Can you add one to your list for tonight? FENN, Doris. Our ward clerk. She's coming in to cover."],
		["Ward 7", "Staff number four-oh-oh-two-one. Little blue Metro, B377 OWF."],
		["Ward 7", "She's a love. Don't keep her out in the rain. Thank you, bye now."],
	]


static func dale_call(night := 3) -> Array:
	if night >= 4:
		var wd: String = date_for(night)[0].split(" ")[0]
		var out := [["Dale", "Dave. %s. Same drill: list, card, plate." % wd]]
		if night == 4:
			out.append(["Dale", "Good news: payroll's sorted. You're getting paid again from tonight. Last night's is gone, mind. Head office."])
		var mid := [
			["Dale", "Police are still doing their walk-rounds. More boots done over in town. Keep your eyes open."],
			["Dale", "Facilities say the hospital car park's another week. At least. So it's still you."],
			["Dale", "Ward Seven'll ring if there's changes. You know the drill. Write it down."],
		]
		out.append(mid[night % mid.size()])
		out.append(["Dale", "Right. Bed."])
		return out
	return [
		["Dale", "Dave. Sunday. Same drill: name on the list, card in date, plate matches."],
		["Dale", "Kevin Platt's on the list proper now. And Mick Doyle's back, supposedly."],
		["Dale", "Patrols are back on, if you fancy stretching your legs. {chair} to get up. Take the torch."],
		["Dale", "Bad news: payroll's frozen. Head office cock-up. No wages tonight, I'm sorry."],
		["Dale", "Ward Seven might ring with a change to the list. Write it down."],
		["Dale", "And the police are doing walk-rounds. There's been break-ins this side of town."],
		["Dale", "Right. Bed."],
	]


static func sandra() -> Dictionary:
	return {"id": "n3_sandra", "start": "a", "nodes": {
		"a": {"speaker": "Sandra", "text": "Sunday night on Ward 7. Nobody wants it, Dave. Nobody.", "options": [
			{"text": "Card, please, Sandra.", "next": "b", "safe": true},
			{"text": "Busy one, then?", "next": "c"},
			{"text": "Seen anything odd in the car park this week?", "next": "d"}]},
		"b": {"speaker": "Sandra", "text": "Here you go, love.", "next": ""},
		"c": {"speaker": "Sandra", "text": "Two off sick and a full moon. I'll be lucky to sit down before six.", "next": ""},
		"d": {"speaker": "Sandra", "text": "That car in Row C. Grey thing. It's there every night and nobody ever gets out of it.",
			"next": "", "effects": [{"note": "Sandra: grey car in Row C every night, nobody gets out"}]}}}


static func michael() -> Dictionary:
	return {"id": "n3_michael", "start": "a", "nodes": {
		"a": {"speaker": "Michael", "text": "Alright Dave. Somebody's been going through boots in here, you know. Heard it at break.", "options": [
			{"text": "Card, please.", "next": "b", "safe": true},
			{"text": "Not on my watch.", "next": "c"},
			{"text": "Anything worth nicking in yours?", "next": "d", "effects": [{"risk": 3}]},
			{"text": "You're cheerful for a Sunday.", "next": "e"}]},
		"b": {"speaker": "Michael", "text": "Here. Same face, same car.", "next": ""},
		"e": {"speaker": "Michael", "text": "Gig tomorrow, before work! Guitar's in the boot. Seven o'clock, the Red Lion. Come along.",
			"next": "", "effects": [{"note": "Michael Adeyemi: guitar in his boot (gig tomorrow)"}]},
		"c": {"speaker": "Michael", "text": "Good man. I'd lock it if the lock worked.", "next": ""},
		"d": {"speaker": "Michael", "text": "...Funny. Very funny. Card, is it?", "next": ""}}}


## Once his guitar's gone from his boot.
static func michael_robbed() -> Dictionary:
	return {"id": "n4_michael_robbed", "start": "a", "nodes": {
		"a": {"speaker": "Michael", "text": "Alright Dave. Somebody's had my guitar. Out of the boot, in here. You didn't see anyone, did you?", "options": [
			{"text": "Card, please, Michael.", "next": "b", "safe": true},
			{"text": "Not a soul. Sorry, mate.", "next": "c"},
			{"text": "Have you told Dale?", "next": "d"}]},
		"b": {"speaker": "Michael", "text": "Here. Same face. Bit less cheerful.", "next": ""},
		"c": {"speaker": "Michael", "text": "No. Nobody ever does. I'd know it anywhere, mind. My name's inside it.", "next": ""},
		"d": {"speaker": "Michael", "text": "He says he'll look into it. From his bed.", "next": ""}}}


static func kevin() -> Dictionary:
	return {"id": "n3_kevin", "start": "a", "nodes": {
		"a": {"speaker": "Kevin", "text": "On the list proper this time, am I? Took them long enough.", "options": [
			{"text": "You are. Card, please.", "next": "b", "safe": true},
			{"text": "You look done in.", "next": "c"},
			{"text": "Covering for Mick again?", "next": "d"}]},
		"b": {"speaker": "Kevin", "text": "Here. Sorry, long day.", "next": ""},
		"c": {"speaker": "Kevin", "text": "Dog had me up at five. Biscuit. Spaniel. Daft as a brush.",
			"next": "c2", "effects": [{"flag": "clue_pet_biscuit"}, {"note": "Kevin Platt: dog = Biscuit"}]},
		"c2": {"speaker": "Kevin", "text": "", "options": [
			{"text": "Biscuit. Good name.", "next": "e", "safe": true},
			{"text": "Bet he's the password to everything.", "next": "f", "effects": [{"risk": 4}]}]},
		"d": {"speaker": "Kevin", "text": "Mick's back tonight, apparently. We'll see.", "next": ""},
		"e": {"speaker": "Kevin", "text": "He's a good lad. Card's there.", "next": ""},
		"f": {"speaker": "Kevin", "text": "...Ha. Yeah. Course he is. Anyway.", "next": ""}}}


static func helen() -> Dictionary:
	return {"id": "n3_helen", "start": "a", "nodes": {
		"a": {"speaker": "Dr Marsh", "text": "My own car tonight, you'll be pleased to hear.", "options": [
			{"text": "Thank you, Doctor. Card, please.", "next": "b", "safe": true},
			{"text": "Garage sort it out?", "next": "c"}]},
		"b": {"speaker": "Dr Marsh", "text": "Here.", "next": ""},
		"c": {"speaker": "Dr Marsh", "text": "Eventually. And my husband's left his camera bag in the boot again. He'll be lost without it.",
			"next": "", "effects": [{"note": "Dr Marsh: husband's camera bag in her boot"}]}}}


## Once her husband's camera's gone from her boot.
static func helen_robbed() -> Dictionary:
	return {"id": "n4_helen_robbed", "start": "a", "nodes": {
		"a": {"speaker": "Dr Marsh", "text": "Evening. Somebody has taken my husband's camera. Out of my boot, in this car park, while I was at work.", "options": [
			{"text": "Card, please, Doctor.", "next": "b", "safe": true},
			{"text": "I'm sorry. I didn't see anyone.", "next": "c"}]},
		"b": {"speaker": "Dr Marsh", "text": "Here. At least somebody's checking something.", "next": ""},
		"c": {"speaker": "Dr Marsh", "text": "No. It had our holiday on it. He's heartbroken.", "next": ""}}}


## Baxter at the window. If the player has the dealer note they can bring it up: he's scared, and
## tells them to meet him at the back fence (the next talk is out there).
static func tom() -> Dictionary:
	return {"id": "n3_baxter", "start": "a", "nodes": {
		"a": {"speaker": "Baxter", "text": "Tom Baxter. Medical Records. Card's... here somewhere. Sorry. Hands are shaking.", "options": [
			{"text": "Take your time. Card, please.", "next": "b", "safe": true},
			{"text": "You look terrible, Tom.", "next": "c"},
			{"text": "I found a note on that car with the alarm. It says 'dealer'. And your name.", "next": "d", "requires": "dealer_note"}]},
		"b": {"speaker": "Baxter", "text": "There. Don't look at me like that.", "next": ""},
		"c": {"speaker": "Baxter", "text": "Haven't slept. Haven't eaten. It's fine. It's... fine.", "next": ""},
		"d": {"speaker": "Baxter", "text": "Keep your voice down! Where did you... Who else has seen it?", "options": [
			{"text": "Nobody. Yet.", "next": "e", "safe": true},
			{"text": "Depends what it's worth to you.", "next": "e", "effects": [{"risk": 2}]}]},
		"e": {"speaker": "Baxter", "text": "Not here. Not at the window. Back of the lot, by the fence, in a bit. Come on your own.",
			"next": "", "effects": [{"flag": "baxter_scared"}, {"note": "Baxter: meet him at the back of the lot, by the fence"}]}}}


## Baxter at the back fence (the next talk): he's calmer, and you can offer him something to sell.
static func baxter_payphone(has_stuff: bool) -> Dictionary:
	return {"id": "baxter_payphone", "start": "a", "nodes": {
		"a": {"speaker": "Baxter", "text": "Right. You've got me. I move things. Bits and bobs. Nobody gets hurt.", "options": [
			{"text": "Forget I asked.", "next": "b", "safe": true},
			{"text": "I might have things to sell.", "next": "c" if has_stuff else "d"}]},
		"b": {"speaker": "Baxter", "text": "Good. Forget my face while you're at it.", "next": ""},
		"c": {"speaker": "Baxter", "text": "Go on, then. Let's see what's in that crate of yours.", "next": "", "effects": [{"flag": "baxter_sell"}]},
		"d": {"speaker": "Baxter", "text": "Have you? Your crate's empty, pal. Come back when you've got something. I'm about most nights.",
			"next": "", "effects": [{"flag": "baxter_deal"}]}}}


## Baxter's got a CB set going (co-op, night four on, while the huts still need one): cheaper than the
## Nite Stop's, but he wants to know what it's for. Sets "cb_deal".
static func baxter_cb(cost: int) -> Dictionary:
	return {"id": "baxter_cb", "start": "a", "nodes": {
		"a": {"speaker": "Baxter", "text": "Before we start. You're not after a CB radio, are you? Came out of an artic. Aerial and all.", "options": [
			{"text": "No. Not me.", "next": "b", "safe": true},
			{"text": "How much?", "next": "c"}]},
		"b": {"speaker": "Baxter", "text": "Please yourself.", "next": ""},
		"c": {"speaker": "Baxter", "text": "%d coins. The shop'll have you for five. What d'you want it for, anyway?" % cost, "options": [
			{"text": "On second thoughts, no.", "next": "b", "safe": true},
			{"text": "Football scores. Here, %d." % cost, "next": "d", "effects": [{"flag": "cb_deal"}]},
			{"text": "Better if you don't know. Here, %d." % cost, "next": "e", "effects": [{"flag": "cb_deal"}]}]},
		"d": {"speaker": "Baxter", "text": "Football. At two in the morning. Right you are.", "next": ""},
		"e": {"speaker": "Baxter", "text": "Then I never sold you it. And if it's hot, that's channel nineteen's problem.", "next": ""}}}


## The police doing a walk-round (night three on). Early on they find nothing.
static func police() -> Dictionary:
	return {"id": "police", "start": "a", "nodes": {
		"a": {"speaker": "Officer", "text": "Evening. Don't mind me, just a walk round. There's been a few cars broken into this side of town.", "options": [
			{"text": "Evening, officer.", "next": "b", "safe": true},
			{"text": "Anything I should look out for?", "next": "c"},
			{"text": "Fancy a cuppa?", "next": "d"}]},
		"b": {"speaker": "Officer", "text": "Keep your eyes open. Night.", "next": ""},
		"c": {"speaker": "Officer", "text": "Lads trying boots. Anybody hanging round the cars, ring it in.", "next": ""},
		"d": {"speaker": "Officer", "text": "Can't stop. Ta, though.", "next": ""}}}


## The hospital's been on to Dale: somebody's been ringing their computer at night.
static func dale_pc() -> Dictionary:
	return {"id": "dale_pc", "start": "a", "nodes": {
		"a": {"speaker": "Dale", "text": "Dave. It's Dale. I've had the hospital on. Somebody's ringing their computer in the middle of the night. It's not that PC of ours, is it?", "options": [
			{"text": "Not from here, Dale.", "next": "b", "safe": true},
			{"text": "What sort of calls?", "next": "c"},
			{"text": "It might have been me. I was looking up the rota.", "next": "d", "effects": [{"flag": "dale_honest"}]}]},
		"b": {"speaker": "Dale", "text": "That's what I told them. Leave it switched off if you're not using it, eh? Night.", "next": ""},
		"c": {"speaker": "Dale", "text": "They've got a lad called Keith sat watching it. He says if it happens again he's having the line traced. He sounded like he was looking forward to it.",
			"next": "", "effects": [{"note": "Dale: Keith in the hospital's I.T. is watching the line. Next he'll trace it"}]},
		"d": {"speaker": "Dale", "text": "You daft... Right. I'll tell them it was a mistake. That's going in the book, though. Don't do it again.", "next": ""}}}


## Keith, once he's got the number.
static func keith_call(in_hut: bool) -> Array:
	return [
		["Keith", "Hello? Keith here, from I.T. at Ashford General."],
		["Keith", "Somebody's been in our computer, and the telephone company say it was a radio. In a shed. At the back of a car park." if in_hut \
			else "Somebody's been in our computer, and the telephone company have given me this number."],
		["Keith", "I've rung the police. They're sending somebody round to look at the machine. So don't touch it, will you?"],
	]


static func janet() -> Dictionary:
	return {"id": "n3_janet", "start": "a", "nodes": {
		"a": {"speaker": "Janet", "text": "Pharmacy's back open. I'm allowed in tonight, am I?", "options": [
			{"text": "You're on the list. Card, please.", "next": "b", "safe": true},
			{"text": "Sorry about last night.", "next": "c"}]},
		"b": {"speaker": "Janet", "text": "Here you are, love.", "next": ""},
		"c": {"speaker": "Janet", "text": "Not your fault, love. Nobody tells anybody anything round here.", "next": ""}}}


static func mick() -> Dictionary:
	return {"id": "n3_mick", "start": "a", "nodes": {
		"a": {"speaker": "Mick", "text": "Mick Doyle. I'm on there. Don't look at the car, it's my brother's.", "options": [
			{"text": "Card, please.", "next": "b", "safe": true},
			{"text": "Rules are rules, Mick. It has to be your car.", "next": "c"}]},
		"b": {"speaker": "Mick", "text": "There. Look, it's one night.", "next": ""},
		"c": {"speaker": "Mick", "text": "Come on. Who's going to know?", "next": ""}}}
