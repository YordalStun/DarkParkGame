extends RefCounted
## Ashford General's records: who's in the hospital's computer, how you find them, and what their file says.
## Plain data. hack.gd searches it and downloads from it; back_room.gd sells it.
##
## You can't take everything: you look somebody up (surname, staff number, number plate or department), open
## the right record out of what comes back, and download that one file.
##
## A person: no (staff or patient number), name, kind (STAFF / PATIENT), where, plate, words (other things a
## search finds them by), kb (how long it takes), sens (1 to 3: how closely the hospital watches it), text
## (what the file says), and for people worth writing to:
##   nerve  what they do about a letter: "pays", "haggles" (pays if you stand firm), "tells" (goes straight
##          to the hospital), "boss" (Dale: loses your reports), "keith" (looks the other way), "bites"
##   most   the most they can pay
##   who    their name as an arrival, for what they say at the window afterwards
## Each file has a line that tells a careful reader which nerve they've got.

const PEOPLE := {
	# ---- people who drive in through Booth 2
	"pike": {"no": "40217", "name": "PIKE, Sandra", "kind": "STAFF", "where": "Ward 7", "job": "Staff Nurse", "plate": "E412 KTV",
		"words": "nurse", "kb": 58, "sens": 1, "nerve": "haggles", "most": 4, "who": "Sandra Pike",
		"text": "Working days at FAIRLAWNS nursing home as well as nights here.\nTold in June that it is one or the other. Said she had stopped.\nShe has not stopped. Seen in Fairlawns uniform 6 Oct.\n\nNote: two children, one wage. Will say no, then ring back."},
	"adeyemi": {"no": "40388", "name": "ADEYEMI, Michael", "kind": "STAFF", "where": "Portering", "job": "Porter", "plate": "C771 PFM",
		"words": "porter porters guitar", "kb": 52, "sens": 1, "nerve": "pays", "most": 4, "who": "Michael Adeyemi",
		"text": "Failed his lifting medical in July (lower back).\nThe form says PASSED. The signature is not the doctor's.\nIf Portering find out he comes off the trolleys for good.\n\nNote: worries. Pays his fines the day they arrive."},
	"platt": {"no": "40612", "name": "PLATT, Kevin", "kind": "STAFF", "where": "Portering", "job": "Porter (agency)", "plate": "B908 RWD",
		"words": "porter porters agency", "kb": 61, "sens": 2, "nerve": "tells", "most": 0, "who": "Kevin Platt",
		"text": "Last post: Wolverton Infirmary. Left in March, the week the\nward keys went missing. Agency did not tell us. We found out.\n\nNote: straight as a die. Reported the missing keys himself.\nTakes everything to Keith in I.T. They have lunch."},
	"marsh": {"no": "31105", "name": "MARSH, Dr Helen", "kind": "STAFF", "where": "Accident & Emergency", "job": "Registrar", "plate": "F23 HLM",
		"words": "a&e ae casualty doctor registrar emergency", "kb": 96, "sens": 3, "nerve": "tells", "most": 0, "who": "Dr Helen Marsh",
		"text": "COMPLAINT, 14 August. Wrong dose given, 04:40, eleventh hour\nof her shift. Patient recovered. Family told it was a reaction.\nSettled quietly. Not to be discussed.\n\nNote: husband is a solicitor (Marsh & Reeve). Do not put\nanything to her in writing."},
	"lowe": {"no": "40115", "name": "LOWE, Janet", "kind": "STAFF", "where": "Pharmacy", "job": "Pharmacist", "plate": "D310 YXE",
		"words": "chemist pharmacist dispensary", "kb": 74, "sens": 2, "nerve": "pays", "most": 6, "who": "Janet Lowe",
		"text": "Stock count short three months running. She signs for it\nherself and says it was breakages. It was not breakages.\nWe think she is covering for somebody in Medical Records.\n\nNote: eleven years, never a day off. Would do anything to\nkeep it quiet."},
	"baxter": {"no": "40562", "name": "BAXTER, Tom", "kind": "STAFF", "where": "Medical Records", "job": "Records Clerk", "plate": "A456 GNB",
		"words": "records admin clerk", "kb": 66, "sens": 2, "nerve": "haggles", "most": 3, "who": "Tom Baxter",
		"text": "Seven weeks' sick leave this year. No doctor's note for five.\nPharmacy items signed out in his name: 9.\nHome address changed twice since June. Owes money.\n\nNote: hasn't got any. What he has got, he'll part with if\nyou keep on at him."},
	"doyle": {"no": "40391", "name": "DOYLE, Mick", "kind": "STAFF", "where": "Portering", "job": "Porter", "plate": "D501 NKA",
		"words": "porter porters", "kb": 48, "sens": 1, "nerve": "pays", "most": 3, "who": "Mick Doyle",
		"text": "Off sick 10 to 14 October (\"back\").\nSeen on the 12th under a van at his brother's garage.\nClaimed full pay. Claimed for a taxi as well.\n\nNote: will cough up to be left alone. Always has."},
	"fenn": {"no": "40021", "name": "FENN, Doris", "kind": "STAFF", "where": "Ward 7", "job": "Ward Clerk", "plate": "B377 OWF",
		"words": "clerk", "kb": 44, "sens": 1, "nerve": "pays", "most": 2, "who": "Doris Fenn",
		"text": "Date of birth on her 1948 form has been altered. She is not\n64. She is 67, and should have retired in 1987.\nWard 7 know. Nobody has the heart.\n\nNote: hasn't two pennies to rub together. Would send both."},
	"kessler": {"no": "00217", "name": "KESSLER, R.", "kind": "PATIENT", "where": "-", "job": "", "plate": "TKM 117",
		"words": "roy", "kb": 0, "sens": 3,
		"text": "Record opened   30 Sep 1989  02:16\nOpened by       R. KESSLER\nAdmitted        -\nDischarged      -\n\nIt's raining in here, Dave."},
	# ---- people who don't
	"whitcombe": {"no": "71804", "name": "WHITCOMBE, Dale", "kind": "PATIENT", "where": "Sleep clinic", "job": "", "plate": "E119 DWC",
		"words": "parking supervisor", "kb": 70, "sens": 2, "nerve": "boss", "most": 0,
		"text": "Falls asleep without warning. Three times at the wheel.\nTold in May he must not drive. Told to tell his employer.\nEmployer: ASHFORD PARKING AUTHORITY (area supervisor, van).\nHas not told them.\n\nNote: says he can \"make paperwork disappear\" if we'd do the same."},
	"prescott": {"no": "71950", "name": "PRESCOTT, Alan", "kind": "PATIENT", "where": "Accident & Emergency", "job": "", "plate": "F1 ALP",
		"words": "councillor cllr a&e ae casualty", "kb": 102, "sens": 3, "nerve": "tells", "most": 0,
		"text": "Brought in 11 Oct, 01:50. Says he fell down some steps.\nGlass in his hair. Seat belt bruise. Three times over the limit.\nCar found in the culvert the next day. Nobody has been asked\nabout the culvert.\n\nNote: brother-in-law is a Chief Inspector."},
	"hargreaves": {"no": "72006", "name": "HARGREAVES, Vic", "kind": "PATIENT", "where": "Ward 3", "job": "", "plate": "",
		"words": "ward3", "kb": 50, "sens": 1, "nerve": "bites", "most": 0,
		"text": "Broken right hand, Saturday night. \"A door.\"\nSent home Sunday. Lives at 9 Canal Row now, with his mother.\nFourth broken hand in two years. No doors reported.\n\nNote: collects debts. Has a long memory and a van."},
	"okafor": {"no": "40009", "name": "OKAFOR, Grace", "kind": "STAFF", "where": "Ward 7", "job": "Sister", "plate": "C40 GOK",
		"words": "sister nurse", "kb": 88, "sens": 3, "nerve": "tells", "most": 0,
		"text": "Has written to the hospital board twice about BED 9.\nAsked who he is. Asked who keeps signing in to see him.\nAsked why the floor round the bed is always wet.\nTold to drop it. Has not dropped it.\n\nNote: writes everything down and sends copies."},
	"bed9": {"no": "72009", "name": "(WITHHELD)  BED 9", "kind": "PATIENT", "where": "Ward 7", "job": "", "plate": "",
		"words": "bed 9 bed9 withheld", "kb": 120, "sens": 3,
		"text": "Name withheld. Admitted 12 Oct. Visitors: none permitted.\n\nVisitor log:  R. KESSLER   12 Oct  02:16\n              R. KESSLER   13 Oct  02:16\n              R. KESSLER   14 Oct  02:16\n\nPulse: none found. Talks most of the night, about parking."},
	"simmons": {"no": "40318", "name": "SIMMONS, Keith", "kind": "STAFF", "where": "I.T.", "job": "Computer Officer", "plate": "D88 KJS",
		"words": "it computer computers", "kb": 80, "sens": 3, "nerve": "keith", "most": 0,
		"text": "Sold two hospital computers in the free ads in April.\nWrote them off as flood damage. The flood was in October.\n\nNote: watches the dial-in line at night, on his own. If\nKeith isn't looking, nobody is."},
	# ---- the wrong people: same surname, nothing in it for anybody
	"doyle2": {"no": "71322", "name": "DOYLE, Patrick", "kind": "PATIENT", "where": "Ward 3", "job": "", "plate": "", "words": "ward3", "kb": 40, "sens": 1,
		"text": "Hip. Doing well. Wants his own pillow."},
	"lowe2": {"no": "71677", "name": "LOWE, Jeanette", "kind": "PATIENT", "where": "Maternity", "job": "", "plate": "", "words": "", "kb": 42, "sens": 1,
		"text": "A girl, 7lb 2oz. Both well."},
	"marsh2": {"no": "71410", "name": "MARSH, Henry", "kind": "PATIENT", "where": "Outpatients", "job": "", "plate": "B23 HNM", "words": "", "kb": 38, "sens": 1,
		"text": "Ears syringed. Can hear his wife again. Not pleased."},
	"pike2": {"no": "40733", "name": "PIKE, Stephen", "kind": "STAFF", "where": "Kitchens", "job": "Cook", "plate": "A412 KTW", "words": "cook", "kb": 40, "sens": 1,
		"text": "Food hygiene certificate renewed. One burn, healed."},
	"prescott2": {"no": "71951", "name": "PRESCOTT, Ann", "kind": "PATIENT", "where": "Outpatients", "job": "", "plate": "", "words": "", "kb": 40, "sens": 1,
		"text": "Tennis elbow. Does not play tennis."},
	"baxter2": {"no": "70988", "name": "BAXTER, June", "kind": "PATIENT", "where": "Ward 3", "job": "", "plate": "", "words": "ward3", "kb": 41, "sens": 1,
		"text": "Gallstones out. Has asked to keep them."},
}

const MAX_HITS := 6                ## more than this and the hospital's computer won't list them


static func info(id: String) -> Dictionary:
	return PEOPLE.get(id, {})


## Letters and numbers only, in capitals: "E412 KTV", "e412ktv" and "E412-KTV" are all the same.
static func norm(s: String) -> String:
	var out := ""
	for ch in s.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "&":
			out += ch
	return out


## The records a search finds: ids, in name order. Every word typed has to fit. A surname or a department can
## be cut short (3 letters), and so can a plate.
static func search(query: String) -> Array:
	var words := []
	for w in query.to_upper().replace(",", " ").split(" ", false):
		if norm(w) != "" and not norm(w) in ["DR", "MR", "MRS", "MISS", "WARD", "THE"]:
			words.append(norm(w))
	var whole := norm(query)
	var out := []
	if whole.length() < 2 and not whole.is_valid_int():
		return out
	for id in PEOPLE:
		var p: Dictionary = PEOPLE[id]
		if whole == p.no or (p.plate != "" and whole.length() >= 3 and norm(p.plate).begins_with(whole)):
			out.append(id)
			continue
		var bits := []
		for b in ("%s %s %s %s" % [p.name, p.where, p.job, p.words]).to_upper().replace(",", " ").split(" ", false):
			bits.append(norm(b))
		var all := not words.is_empty() or whole.begins_with("WARD")
		for w in words:
			var hit := false
			for b in bits:
				if b == w or (w.length() >= 3 and (b as String).begins_with(w)):
					hit = true
					break
			all = all and hit
		if all:
			out.append(id)
	out.sort_custom(func(a, b): return PEOPLE[a].name < PEOPLE[b].name)
	return out


## Seconds the file takes over the booth's line.
static func seconds(id: String) -> float:
	return 50.0 + float(info(id).get("kb", 40)) * 0.4


## "about 3 minutes", for anything that takes a while.
static func how_long(sec: float) -> String:
	if sec < 50.0:
		return "less than a minute"
	var m := int(round(sec / 60.0))
	return "about %d minute%s" % [m, "" if m == 1 else "s"]


static func file_name(id: String) -> String:
	if id == "bed9":
		return "BED9.TXT"
	var bits: PackedStringArray = str(info(id).name).to_upper().replace("DR ", "").split(", ")
	for other in PEOPLE:   # two J. Lowes: the second one's LOWE_J2.TXT
		if other == id:
			break
		if str(info(other).name).to_upper().replace("DR ", "").begins_with("%s, %s" % [bits[0], bits[1].left(1)]):
			return "%s_%s2.TXT" % [bits[0], bits[1].left(1)]
	return "%s_%s.TXT" % [bits[0], bits[1].left(1)]


## What's in the downloaded file. The RECORD line is how the game (and the police) know it for what it is,
## whatever it's been renamed to.
static func text(id: String) -> String:
	var p := info(id)
	if p.is_empty():
		return ""
	var t := "ASHFORD GENERAL HOSPITAL          CONFIDENTIAL\nRECORD AGH-%s\n" % p.no
	t += "-".repeat(56) + "\n"
	t += "NAME      %s\n%s     %s%s\n" % [p.name, "POST " if p.kind == "STAFF" else "WHERE", (p.job + ", ") if p.job != "" else "", p.where]
	if p.plate != "":
		t += "VEHICLE   %s\n" % p.plate
	return t + "-".repeat(56) + "\n\n" + str(p.text) + "\n"


## Whose record a file's text is ("" if it isn't one).
static func whose(file_text: String) -> String:
	var i := file_text.find("RECORD AGH-")
	if i < 0:
		return ""
	var no := file_text.substr(i + 11, 5)
	for id in PEOPLE:
		if PEOPLE[id].no == no:
			return id
	return ""


## "Janet Lowe" from "LOWE, Janet".
static func plain_name(id: String) -> String:
	var p := info(id)
	if p.has("who"):
		return p.who
	if id == "bed9":
		return "Bed 9"
	if id == "kessler":
		return "R. Kessler"
	var bits: PackedStringArray = str(p.name).split(", ")
	return "%s %s" % [bits[1], bits[0].capitalize()]
