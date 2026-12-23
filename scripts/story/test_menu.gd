extends Node
## The testing menu's buttons (F12, or TESTING on the pause screen). main.gd passes each press to press().
##
## The rule: a button can hurry the night along or hand you something, but the story, the night and your save
## must make sense afterwards. So nothing here starts a second copy of anything that's already going on, a
## button that makes no sense right now says why instead (see _no), and before the first one that touches your
## progress the save is put to one side: "Put my save back" brings it back.
## tools/debug_menu_test.gd presses every button at the worst moments it can think of.

const Booth := preload("res://scripts/world/booth.gd")

## Buttons that only change this machine (in co-op everything else runs on the host, for everyone).
const LOCAL := ["readout", "flicker", "booth_a", "booth_b", "ambulance"]
## The ones that touch your progress.
const KEEPS := ["coins", "reset", "hut", "crate", "picklock", "wedge", "scanner", "clockout", "leave", "report",
	"masts", "link", "radio_kit"]
## Things that only exist from night three on.
const NIGHT_THREE := ["hut", "alarm", "police", "owner", "check", "fox", "baxter", "crate", "picklock", "wedge", "scanner", "radio_kit", "masts", "link"]
## Things that make no sense once it's gone 07:00.
const BEFORE_SEVEN := ["time_1", "time_455", "time_658", "next_car", "car_now", "leaver", "alarm", "police", "owner", "check", "baxter"]
## (the back room, br_, and Baxter's moods, bx_, are both of those things)
const CLOCK := {"time_1": [1, 0], "time_455": [4, 55], "time_658": [6, 58]}

var story
var world
var hud


func setup(p_story, p_world, p_hud) -> void:
	story = p_story
	world = p_world
	hud = p_hud


## Runs button `id`, pressed by player `from` (co-op: a guest's comes here on the host).
func press(id: String, from := 0) -> void:
	if from == 0:
		from = story.local_player_id
	if Net.active() and story.guest and not id in LOCAL:
		Net.request("test", [id])
		hud.notify_local("TEST: asked the host to do that.", 2.5)
		_resume()
		return
	var why := _no(id)
	if why != "":
		story._tell(from, why, clampf(1.5 + why.length() * 0.05, 3.0, 7.0))
		_resume()
		return
	if id in KEEPS or id.begins_with("night_") or id.begins_with("br_") or id.begins_with("bx_"):
		SaveGame.keep_copy()
	var said: String = _do(id, from)
	if said != "":
		story._tell(from, said, clampf(1.5 + said.length() * 0.05, 3.0, 7.0))
	if id != "coins":
		_resume()


func _resume() -> void:
	if hud.paused:
		hud.set_paused(false)


## Why this button would break something right now ("" = go ahead).
func _no(id: String) -> String:
	if story.ending:
		return "The night's over."
	if id in LOCAL or id.begins_with("w_"):
		if id.begins_with("booth_") and world.camera.state == world.camera.State.WALK:
			return "Sit down first (the furniture moves)."
		return ""
	if not story.started:
		return "The night hasn't started yet."
	var late: bool = id.begins_with("br_") or id.begins_with("bx_")
	if (late or id in NIGHT_THREE) and story.events == null:
		return "That's from night three on. Jump to night 3 first."
	if (late or id in BEFORE_SEVEN) and (story._shift_done or story._to_end != ""):
		return "It's gone 07:00: the shift's over."
	if id.begins_with("bx_") and story.night < 4 and not SaveGame.story("baxter_deal"):
		return "He's not been introduced yet: that's tonight's story. Jump to night 4 first."
	if id.begins_with("bx_") and story.events._baxter_busy:
		return "Somebody's talking to Baxter. Finish that first."
	if id == "br_file" and "lowe" in story.hack.state.downloaded:
		return "You've already got Janet Lowe's file."
	if id == "br_police" and is_instance_valid(story.events.police):
		return "There's an officer out there already."
	match id:
		"radio_kit", "masts", "link":
			if not Net.active():
				return "The old PC and the radio link are co-op only: host a game first (you can start it on your own)."
		"night_1", "night_2", "reset":
			if Net.active():
				return "Co-op nights start at night three."
		"put_back":
			var d := SaveGame.copy_kept()
			if d.is_empty():
				return "There's nothing to put back: your save hasn't been touched."
			if Net.active() and int(d.get("night", 1)) < SaveGame.COOP_NIGHT:
				return "Your own save is on night %d, and co-op nights start at night three. Put it back when you're on your own." % int(d.get("night", 1))
		"alarm":
			if story.events.alarm_car != null:
				return "There's already been a car alarm tonight."
		"police":
			if is_instance_valid(story.events.police):
				return "There's an officer out there already."
		"fox":
			if is_instance_valid(story.events.fox):
				return "The fox is out there already. Keep still."
		"check":
			if Net.active():
				return "Spot checks are single player only (for now)."
			if story.spot_check != null and story.spot_check.busy():
				return "The supervisor's here already."
		"owner":
			if is_instance_valid(story.events.owners.figure):
				return "Somebody's walking back to their car already."
			if story.events.owners._pick() == null:
				return "There's no parked car for anybody to come back to."
		"baxter":
			if is_instance_valid(story.events.baxter):
				return "Baxter's out there already, by the back fence."
			if not SaveGame.story("baxter_met") and not SaveGame.story("baxter_deal"):
				if story.flags.get("dealer_note", false):
					return "You haven't met Baxter yet. He's on his way: press Next car now until he turns up, and bring up the note."
				return "You haven't met Baxter yet. It starts with a note: press Car alarm, go and look at the car, and read what's on the ground."
		"hut":
			if SaveGame.story("hut_open"):
				return "The old hut's already open (back right of the lot)."
		"picklock":
			if SaveGame.story("hut_open"):
				return "You don't need one: the old hut's already open."
		"wedge":
			if SaveGame.has_upgrade("boot_wedge"):
				return "You've got a boot wedge already."
		"scanner":
			if SaveGame.has_upgrade("boot_scanner"):
				return "You've got a BootScan already."
		"crate":
			if story.crate_in_use():
				return "Someone's got the crate open. Shut it first."
	return ""


func _do(id: String, from: int) -> String:
	if id.begins_with("br_"):
		return _back_room(id)
	if id.begins_with("bx_"):
		return _baxter(id)
	match id:
		"time_1", "time_455", "time_658":
			if not NightClock.skip_to(CLOCK[id][0], CLOCK[id][1]):
				return "It's already gone %02d:%02d. The clock only goes forward: jump to a night to start one again." % CLOCK[id]
			if id == "time_658" and not story.night_flow_done:
				return "TEST: 06:58. There's still someone to come, though: see them through, or press Go to clock-out to skip them."
			return "TEST: it's %s." % NightClock.time_text()
		"next_car": return story.hurry_next()
		"car_now": return story.hurry_next(true)
		"leaver": return story.send_leaver()
		"clockout", "leave", "report": return story.hurry_to_end(id)
		"w_clear": Weather.set_profile("clear", 4.0)
		"w_rain": Weather.set_profile("rain_mist", 4.0)
		"w_storm": Weather.set_profile("storm", 4.0)
		"w_fog": Weather.set_profile("fog", 4.0)
		"w_flash": Weather.strike_lightning(1.0)
		"booth_a": world.booth.set_decor("a")   # just the furniture: it's still the same night
		"booth_b": world.booth.set_decor("b")
		"flicker": world.booth.force_flicker()
		"gate": story.gate_from_pc(not world.lot.gate.is_open)   # (the same as the buttons: whoever's waiting drives in)
		"readout": hud.toggle_debug()
		"alarm": story.events.start_alarm()
		"police": story.events.police_walk()
		"ambulance":
			if is_instance_valid(world.lot.city._ambulance):
				return "There's an ambulance out already: look towards A&E."
			world.lot.city.send_ambulance(60.0)
			return "Blue lights on the far road, from the right. It'll turn in to A&E."
		"fox":
			story.events.send_fox(0, false)
			return "It's coming in from the left, along the front row. Don't go near it."
		"check": story._run_inspection(true)
		"owner": story.events.owners.come()
		"baxter": story.events.baxter_outside(SaveGame.story("baxter_deal"), 300.0)
		"hut": story.events.debug_unlock_hut()
		"radio_kit":
			story.events.give(from, "radio_kit")
			return "TEST: a CB set and aerial. Go outside: one goes on the back wall of the booth (left end), one on the left side of the old hut."
		"masts", "link": story.events.debug_link(id == "link", from)
		"picklock":
			SaveGame.add_upgrade("pick_lock")
			SaveGame.set_story("pick_lock_night", 0)
			story.events.got_lock()
			return "TEST: you've got a pick lock (usable tonight)."
		"wedge":
			SaveGame.add_upgrade("boot_wedge")
			story.send_upgrades()
			return "TEST: you've got a boot wedge. Go out and click the back of a car to open its boot."
		"scanner":
			SaveGame.add_upgrade("boot_scanner")
			story.send_upgrades()
			return "TEST: you've got a BootScan. Boots you open show what's worth what."
		"crate":
			var put: Array = story.fill_crate(["guitar", "radio", "camera", "cigs"])
			return "TEST: the crate's full. Take something out first." if put.is_empty() \
				else "TEST: put in the crate: %s." % ", ".join(put)
		"coins":
			story.start_money += 5   # (tonight's pay is worked out from what you started with)
			story.money += 5
			hud.set_money(story.money)
		"reset":
			SaveGame.start_over()
			story._restart()
		"put_back":
			SaveGame.put_copy_back()
			_go_to_night()
		_:
			if id.begins_with("night_"):
				SaveGame.jump_to(int(id.substr(6)), story.money)
				_go_to_night()
	return ""


## Baxter at the back fence in a mood of your choosing (whoever was there goes), with something to sell him.
func _baxter(id: String) -> String:
	var ev = story.events
	ev._baxter_gone()
	if id == "bx_want":
		ev.test_want = "boombox"
	else:
		ev.test_mood = id.trim_prefix("bx_")
	SaveGame.set_story("baxter_met")
	SaveGame.set_story("baxter_deal")
	if SaveGame.stash().filter(func(i): return not BootItems.is_story(i)).is_empty() and not story.crate_in_use():
		story.fill_crate(["guitar", "boombox", "camera"])
	ev.baxter_outside(true, 300.0)
	return "TEST: Baxter's by the back fence, %s." % ("after a ghetto blaster" if id == "bx_want" else ev.haggle.mood)


## The hospital's computer and the people who buy files.
func _back_room(id: String) -> String:
	var h = story.hack
	var pid: int = h.pc_owner if h.pc_owner != 0 else story.local_player_id
	if not id in ["br_file", "br_police", "br_send"] or not h.installed:
		h.install(pid)
	if id in ["br_in", "br_keith", "br_trace"]:
		h.state.dead = false
		h.connect_to(h.GATEWAY_IP, pid)
		h.login(h.USER_ID, h.PASSWORD, pid)
	match id:
		"br_in":
			return "TEST: logged in as K.PLATT. Open NightLink on the PC. The buyers are at bbs.nightowls.net/backroom."
		"br_file":
			h.state.downloaded.append("lowe")
			h.download_finished.emit("lowe")
		"br_send":
			var br = story.back_room
			if not br.state.uploads.booth.is_empty():
				br.state.uploads.booth.p = 0.95
				return "TEST: it's nearly gone."
			var os: Node = story.world.props.desktop
			os.power_on(true)
			os.net_connected = true
			var open: Array = br.state.jobs.filter(func(j): return j.status == "open" and j.sending == "" and float(j.busy) <= 0.0)
			if open.is_empty():
				return "Nobody's asking for anything yet. Give it a minute."
			var rec: String = open[0].who
			os.vfs.make_dir("C:\\DOWNLOADS")
			os.vfs.write("C:\\DOWNLOADS\\" + story.Records.file_name(rec), story.Records.text(rec))
			br.state.files.booth[rec] = "disk"
			br.state.power.booth = true
			var r: Dictionary = br.act("send", [open[0].id, rec], pid, "booth")
			if not r.ok:
				return r.msg
			br.state.uploads.booth.p = 0.8
			return "TEST: %s is on its way to %s, and nearly there. (Again: even nearer.)" % [story.Records.file_name(rec), open[0].from]
		"br_keith":
			h.add_heat(60.0)
			h._ask_keith()
			return "TEST: Keith's asking. Open NightLink on the PC."
		"br_trace":
			h.add_heat(80.0)
			h._suspect = true
			return "TEST: they're tracing the call. Open NightLink on the PC and hang up before the line's all noise."
		"br_police":
			story.events.computer_found(false)
	return ""


## Start the save's night from the top, for everyone.
func _go_to_night() -> void:
	if Net.active():
		Net.ready_ids = {1: true}
		Net.send("next_night", [SaveGame.coins(), SaveGame.night()])
	story._restart()
