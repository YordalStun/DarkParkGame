extends RefCounted
## The Ashford Gazette: a copy is on the desk every night, and it's on the web. It prints whatever got
## noticed on your last shift: boots gone through (not the ones you got away with clean), files that left
## the hospital's computer, funny noises on people's tellies. On a quiet night it prints the town's news.
##
## The host's story calls record() as things are noticed; it's kept in the save as "gazette"
## ({night: [items]}), so losing the night un-prints it. CO-OP: a guest is sent it (send_state_to).

const PAPER := "The Ashford Gazette"

## What the owner says about it. "They" are out of pocket and mostly out of patience.
const QUOTES := {
	"guitar": "I'd only just put new strings on it.",
	"radio": "They left the wires. What am I meant to do with the wires?",
	"camera": "There's a christening on that film. Somebody else's christening.",
	"briefcase": "There was nothing in it but my sandwiches.",
	"toolbox": "I'd fix the lock myself, only guess where my screwdrivers are.",
	"shopping": "Who steals fish fingers?",
	"camcorder": "I've got eleven payments left on that.",
	"boombox": "It was my lad's. The street's a lot quieter, I'll say that.",
	"records": "They took the lot and left me the Val Doonican.",
	"golf": "I was thinking of giving it up anyway.",
	"fishing": "There were maggots in that box. I hope they open it indoors.",
	"beer": "It was for the darts team. There'll be questions asked.",
	"petrol": "Half a gallon of two-star. They must be desperate.",
	"battery": "It was flat. That's why it was in the boot.",
	"holdall": "It was my gym kit. They're welcome to it.",
	"suitcase": "I was off to my sister's. I still am, in these clothes.",
	"typewriter": "The E sticks. Look for somebody who can't write a letter without one.",
	"vcr": "It had the snooker in it.",
	"tv": "It only got the one channel.",
	"cigs": "My wife didn't know I smoked. She does now.",
	"radio_kit": "Ten-four, wherever you are.",
}
const OWNER_QUOTES := {"Michael Adeyemi": "I'd know it anywhere. My name's inside it.", "Dr Helen Marsh": "It had our holiday on it. My husband's heartbroken."}
const NUMBER := ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

## The town's own news, for nights when nobody noticed anything.
const TOWN := [
	["MILL ROAD BRIDGE TO BE REPAIRED, SAYS COUNCIL", "Work on the Mill Road bridge will begin \"after the autumn rains\", the council said yesterday. It was asked when that would be. It said it was not a weather forecaster.\n\nDrivers should expect delays. Drivers who already have delays should expect more of them.",
		"It's a bridge. It goes over the water. At the moment the water would like to go over the bridge."],
	["SHEEP ESCAPE ON THE A41", "Traffic was held up for two hours after forty sheep left a farm by a gap in the hedge and set off towards Ashford at a walk.\n\nThey were turned round at the ring road by a milkman. All forty are home. Nobody knows what they wanted.",
		"They weren't running. That's what bothered me. They were just going."],
	["TREE COMES DOWN ON CHURCH LANE", "A sixty-foot elm fell on a garage in Church Lane in the early hours. Nobody was hurt. The car inside was, the owner says, \"never going to pass its MOT anyway\".\n\nThe council is asking people not to park under trees, or near them, or, if they can help it, on Church Lane.",
		"I thought it was the bins."],
	["LIBRARY FINES FROZEN", "Ashford Library will not put its fines up this year. The librarian said she would settle for the books.\n\nThe longest overdue is a guide to getting organised.",
		"We know who they are. We've got their cards."],
]
const BRIEFS := ["Fete cancelled due to rain", "Library fines frozen", "Sheep escape from farm on A41", "Tree falls on garage on Church Lane",
	"Sandbags: council has run out", "Lost: one ginger cat, Mill Road", "Bus shelter on Station Road blows away", "Bell ringers wanted, own ear plugs"]

const ADS := [
	["NIGHT ATTENDANT WANTED", "Lot C. Good pay. Previous experience not required. Apply Nightwatch Security."],
	["FOR SALE", "Ford Sierra, 1986. One careful owner. Never parked in Lot C."],
	["WELLINGTON BOOTS", "One pair, size 9. Bought before the rain. Offers over what I paid."],
	["INFORMATION WANTED", "About a dark saloon car, no plates. Ring after dark. Not after 2am."],
	["NITE STOP", "Open all night. Pies, petrol cans, batteries. We don't ask."],
]


# ------------------------------------------------------------------ what gets noticed
## Host: something tomorrow's paper will know about. {"k": "theft", "who", "van", "ids", "open"} or {"k": "files"}.
static func record(item: Dictionary) -> void:
	var all: Dictionary = (SaveGame.story("gazette", {}) as Dictionary).duplicate(true)
	var n := SaveGame.night()
	for k in all.keys():            # (tonight's paper is about last night; tomorrow's is about tonight)
		if int(k) < n - 1:
			all.erase(k)
	if item.k == "theft":           # the first, the second...: the paper's keeping count
		item["count"] = int(SaveGame.story("gazette_thefts", 0)) + 1
		SaveGame.set_story("gazette_thefts", item.count)
	all[n] = all.get(n, []) + [item]
	SaveGame.set_story("gazette", all)


## Last night's, as noticed. (A saved game's keys may come back as text.)
static func last_night() -> Array:
	var all: Dictionary = SaveGame.story("gazette", {})
	var n := SaveGame.night() - 1
	return all.get(n, all.get(str(n), []))


static func thefts() -> Array:
	return last_night().filter(func(i): return i.k == "theft")


# ------------------------------------------------------------------ the front page
## {head, body, quote, photo, second: [head, body], briefs: [...]}: tonight's paper.
static func front() -> Dictionary:
	var night := SaveGame.night()
	var t := thefts()
	var p := {}
	if not t.is_empty():
		p = _theft_story(t)
	elif night <= 1:
		p = {"head": "HOSPITAL CAR PARK UNDER WATER", "quote": "It came up through the drain. Then it came up through the other drain.",
			"body": "A burst culvert has put the staff car park at Ashford General under two feet of water.\n\nUntil it goes down, night staff will be parking in Lot C, behind the old depot. The hospital asked everybody to be patient, and to bring boots.\n\nThe Parking Authority said Lot C is \"perfectly safe\"."}
	elif night in [2, 3]:
		p = {"head": "HACKER \"EARNED MILLIONS\" FROM HOSPITAL RECORDS", "quote": "The hardest part was how easy it was.",
			"body": "A computer expert broke into three hospital networks from his bedroom, Ashford Crown Court heard yesterday.\n\nHe is said to have sold visitor lists and patients' files \"the way a greengrocer sells potatoes\". Most of the systems were guarded by nothing more than the name of somebody's dog.\n\nThe trial continues."}
	else:
		var n: Array = TOWN[(night - 4) % TOWN.size()]
		p = {"head": n[0], "body": n[1], "quote": n[2]}
	p["photo"] = "lot_photo" if not t.is_empty() else ""
	p["second"] = _second(night)
	p["briefs"] = _briefs(night)
	p["ads"] = [ADS[night % ADS.size()], ADS[(night + 2) % ADS.size()], ADS[(night + 3) % ADS.size()]]
	return p


static func _second(night: int) -> Array:
	if last_night().any(func(i): return i.k == "files"):
		return ["WHO'S BEEN READING YOUR FILE?", "Ashford General is \"looking into\" how papers about its own people came to be in the hands of somebody who wasn't a doctor. It would not say how many. It said not to worry, twice."]
	match night:
		1:
			return ["LOT C TO CLOSE EARLY", "Ashford's Lot C will shut its barrier at 23:00 from the 20th. The Authority gave no reason beyond \"operational concerns\"."]
		2, 3:
			return ["THE RAIN: NO END YET", "The low that arrived on Friday the 13th has stopped over the valley. The weather centre cannot say why it isn't moving."]
	return ["STILL NO SIGN OF NIGHT ATTENDANT", "The case of the man who vanished from his booth in Lot C in 1987 remains open, police said, when asked. Nobody else had asked."]


static func _briefs(night: int) -> Array:
	var out := []
	if SaveGame.story("radio_link") or SaveGame.story("gazette_tv"):
		out.append("Mill Road: tellies all talking to each other, says resident")
	for k in 3:
		out.append(BRIEFS[(night * 3 + k) % BRIEFS.size()])
	return out.slice(0, 3)


## "a guitar in a hard case, a toolbox and a video recorder"
static func _list(ids: Array) -> String:
	var names: Array = ids.map(func(id): return str(BootItems.info(id)[0]))
	if names.size() <= 1:
		return "" if names.is_empty() else names[0]
	return ", ".join(names.slice(0, -1)) + " and " + str(names[-1])


## The thing worth putting in a headline.
static func _best(ids: Array) -> String:
	var best := ""
	for id in ids:
		if best == "" or int(BootItems.info(id)[1]) > int(BootItems.info(best)[1]):
			best = id
	return best


static func _theft_story(t: Array) -> Dictionary:
	var all_ids := []
	for i in t:
		all_ids.append_array(i.ids)
	var total := int(t[-1].get("count", t.size()))      # every one that's ever been in the paper
	var best := _best(all_ids)
	var head := ""
	if t.size() >= 2:
		head = "%s CARS ROBBED IN ONE NIGHT AT LOT C" % (NUMBER[t.size()] if t.size() < NUMBER.size() else str(t.size())).to_upper()
	elif best == "":
		head = "BOOT FOUND WIDE OPEN AT LOT C"
	elif t[0].get("van", false):
		head = "VAN EMPTIED AT LOT C"
	elif total >= 5:
		head = "LOT C THIEF STRIKES AGAIN"
	else:
		head = "THIEF TAKES %s FROM LOT C CAR" % str(BootItems.info(best)[0]).trim_prefix("a ").trim_prefix("an ").get_slice(" in a ", 0).to_upper()
	var paras := []
	for i in t.slice(0, 3):
		var owner := "%s, who works at the hospital" % i.who if str(i.get("who", "")) != "" else ("a tradesman" if i.get("van", false) else "a visitor to Ward 4")
		var what := _list(i.ids)
		if what == "":
			paras.append("A car belonging to %s was found with its boot standing open in the rain. Nothing had gone." % owner)
		else:
			paras.append("%s%s%s gone from a %s belonging to %s%s." % [what[0].to_upper(), what.substr(1), " are" if i.ids.size() > 1 else " is",
				"van" if i.get("van", false) else "car", owner, ", whose boot was left wide open in the rain" if i.get("open", false) else ""])
	if t.size() > 3:
		paras.append("There were others.")
	var police := "Police are asking people to lock their boots."
	if total - t.size() >= 4:
		police = "Police say it is one man, that he knows when the cars are empty, and that they will have him."
	elif total > t.size():
		police = "It isn't the first time. Police say they will be walking round at night."
	paras.append(police)
	paras.append("The night attendant was asked if he'd seen anything. He said it was raining.")
	var quote: String = QUOTES.get(best, "I only popped in to see my mother.")
	for i in t:
		if OWNER_QUOTES.has(i.get("who", "")) and not i.ids.is_empty():
			quote = OWNER_QUOTES[i.who]
	return {"head": head, "body": "\n\n".join(paras), "quote": quote, "theft": true}


## Dale's read it too (night five on; the night after night three he has his own say: shift.gd).
static func dale_lines() -> Array:
	var t := thefts()
	if t.is_empty() or SaveGame.night() < 5:
		return []
	return [["Dale", "You've seen the paper, I take it. \"%s\"." % _sentence(front().head)],
		["Dale", "That's my car park, that is. I've had the Authority on the phone since nine. Eyes open tonight."]]


# ------------------------------------------------------------------ on the web
static func web_teaser() -> String:
	if thefts().is_empty():
		return ""
	var p := front()
	return "<h2><a href=\"/lotctheft.html\">%s</a></h2>\n<p>%s</p>\n<p><a href=\"/lotctheft.html\">Read more...</a></p>" % [_sentence(p.head), str(p.body).get_slice("\n\n", 0)]


static func web_page() -> String:
	if thefts().is_empty():
		return ""
	var p := front()
	var body := ""
	for para in str(p.body).split("\n\n"):
		body += "<p>%s</p>\n" % para
	return """<html><head><title>%s</title></head>
<body bgcolor=#f4f0e4 text=#111111 link=#003366>
<center><img src="masthead.png"></center><hr>
<h1>%s</h1>
<p><i>By our local reporter</i></p>
%s<blockquote>"%s"</blockquote>
<hr><img src="lot_photo.png"><br><font size=2>Lot C. Picture: Gazette</font>
<p><a href="/">Back to front page</a></p></body></html>""" % [_sentence(p.head), _sentence(p.head), body, p.quote]


## "THREE CARS ROBBED AT LOT C" -> "Three cars robbed at Lot C"
static func _sentence(head: String) -> String:
	var s := head.to_lower().replace("lot c", "Lot C").replace("cb ", "CB ").replace(" tv", " TV")
	return s[0].to_upper() + s.substr(1)
