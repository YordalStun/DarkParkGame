# Dark Park TODO

Running list for the game. Tick items off as they are done, and add new ones at the bottom of a section.

## Next up (in order)

- [x] 1. Plate view: smaller, only opens on a deliberate click (v0.8.1).
- [x] 2. Survival meters: heat, food and rent (rent 2, food 1, heat 1 a day), bank starts at 8 coins (v0.8.1).
- [x] 3. Boot opening and reports: Dale's reactions at 5, 7 and 10 reports (v0.8.1).
- [x] 4. Night three's people and dialog, the dog and printed-IP clues (v0.8.1 - v0.8.3).
- [x] Decisions: daily bill costs, and risk values for boots (5-25 each) and hacking.
- [ ] 5. Play test with a friend (co-op over the internet) using the checklist below, and write down what happened.
- [ ] 6. Nights four and on: their own arrivals, calls and story beats. (v0.8.11: each night has its own date, regulars have 'again' greetings, Dale and Doris have later-night lines, and Kessler gets worse each night. New arrivals and story beats are still to come.)
- [ ] Story questions for the owner: who runs the back room (lots of different people buy there now); does Roy Kessler's Ward 7 visit lead anywhere (is Roy alive?); a payoff for the grey car in Row C; is there a final night (the flood clears and the main car park reopens?).
- [x] 7. The journal (J): see the Journal section and docs/design/journal.md (v0.8.10).
- [x] 8. The town round the car park: skyline, houses and flats with lights going off through the night, passing traffic, trees, puddles you can splash through (v0.8.10).

### Play-test checklist (v0.8.9)

Watch for these, and note anything that was confusing, boring or broken:
- [ ] Joining over the internet (not the same machine): does the guest connect, does the night start for both, any lag?
- [ ] Does the second guard always have something to do while the other is at the window?
- [ ] Do you both understand the objectives in the top right without being told?
- [ ] Do you notice the car alarm and go out? Do you find the note?
- [ ] Does Baxter turn up after the note, and does the window option / payphone deal make sense?
- [ ] Baxter's haggling: can you tell his mood before he speaks? Are the prices fair, and is it fun to push him? (TESTS, BAXTER TONIGHT has a button for each mood.)
- [ ] Can the guest see Baxter and sell to him? Does the crate stay the same for both of you?
- [ ] The police walk-round: does it feel tense? Did you talk to him?
- [ ] The Nite Stop pick lock and the second hut: can you find both? Does breaking in the next night work?
- [ ] The quota: is missing it on night three fair, or just annoying?
- [ ] How long does a night feel? Where is it slow?
- [ ] Any crashes, stuck moments, or things that don't match between your two screens?
- [ ] Boots (v0.8.7+): open one, click it again to look in, take something, E to close it, walk away. Did you "get away clean"? Do both of you see the lid and the same things inside?
- [ ] The van: does it really need two of you at the back? Is the risk worth it?
- [ ] Big things in the crate: hide the crate with a guitar in it and let the supervisor or the police find it.
- [ ] The Nite Stop menu and the BootScan price tags.
- [ ] Baxter at the back fence: can you find him in the dark (the cigarette), talk to him, press E for his ID?
- [ ] The second hut's PC and the shared screens: can you each use a PC and watch the other's screen?

Story (in progress, see docs/design/night-three-lore.md):
- [x] Night three's beats: Doris's newsletter, Kevin's dog, the alarm car, Baxter, the police.
- [ ] Missions: the first big hit (what the hacking and the stealing are building towards)
- [ ] Story: outline the main beats after night three (Baxter's arc, Kessler and the car in Row C)
- [ ] Hook the story events into the existing `Weather`, `NightClock`, booth and lot hooks (see README "Hooks ready for the story")

## Ideas to make it better (from v0.8.4; not committed)

- [x] A job for the second guard: keep a lookout and radio in when the police are coming (there's an objective for it), or work in the second hut, so they aren't waiting while the other is at the window.
- [ ] Proximity voice chat (co-op). About a day for a first version:
  - Push-to-talk (V): your voice comes from your guard in the world, fading with distance and muffled through the hut walls (the Interior/Outside buses).
  - Lo-fi 8 kHz audio (about 64 kbps a player): fits 1989 and the bandwidth. Godot has no voice compression built in; a community add-on could compress it properly later.
  - A small buffer so the voice doesn't stutter over the internet.
  - A mic picker and a voice volume slider on the pause screen. Recommend headphones (Godot has no echo cancellation).
  - Later: the walkie-talkie below on its own key for long distance.
- [x] Radios for co-op: a walkie-talkie each (R, then 1-4 for what to say; crackly, and words drop out in heavy rain). scripts/net/walkie.gd. Your own voice down it can come with the voice chat above.
- [x] Tension cues: a heartbeat (and the edges of your view closing in) when somebody who mustn't see gets near, the officer stopping to shine a torch in at the side window, and a jolt if a car pulls in while you're at an open boot (scripts/story/nerves.gd).
- [x] Owners come back (night four on): somebody walks back from A&E to their car for something they forgot. Shut the boot and step away before they can see, or you've some explaining to do (scripts/story/owners.gd; TESTS, SOMEBODY BACK TO THEIR CAR).
- [x] Tonight's Ashford Gazette is on the desk (and on the web): it prints what got noticed last night, whose it was and what they think about it. Get away clean and it says nothing. (scripts/story/gazette.gd)
- [x] Haggling with Baxter: show him things, name your price, walk away. A different mood each night, and something he's been asked for.
- [ ] Baxter's own arc (why he's ill, who he sells for). His lines hint at it now (money he owes "them", being ill), nothing is decided.
- [ ] Spread night three's new things out: a lot happens at once (tasks, the alarm, the police, Baxter, the shop). Maybe move some to night four.
- [ ] Kessler and the car in Row C: a payoff for the creepy thread from nights one and two.
- [x] Quality of life: a CONTROLS tab on the pause screen, with every control listed, keys you can change and the mouse speed.
- [ ] Quality of life: save and quit mid-night.

## Desktop and in-game PC

- [ ] Decide which files and emails the story needs on the PC (SHIFT NOTES, Inbox, Recycle Bin)
- [ ] Check the in-game browser and mailbox work with the story content

## Polish

- [x] Sound pass on the radio, weather and ambience (all the foley is new: real recordings, see assets/audio/CREDITS.md)
- [ ] Check the phone-width / small-window layout of the desktop UI
- [ ] Review the lighting and rain performance on lower-end machines

## Builds

- [ ] Mac port: export a macOS build (Godot export preset, signing and notarising, and check the Chromium web browser runs on Mac)

- [ ] Confirm the Windows export still runs (`DarkPark.exe` plus the Chromium files)
- [ ] Update the README "Status" section when a milestone is reached

## Night 2

- [x] Wet sill from an open window: leaving the side window open lets rain in. The sill and the floor by the window get wet, the puddle grows the longer it stays open, and it dries after the window is shut. Dale can notice it.

## Cars

- [x] Cars: cut out the car body where the NPC sits inside, so drivers and passengers don't clip through the roof, seats or doors. Check each car style (see `scripts/world/car_model.gd`).
- [x] Cars: the car interiors need to make sense. Some cars clip through the models of the people pulling up (the drivers), so check each car's seats and interior against where the driver sits.

## Desk

- [x] Mug: the inside of the mug is not modelled yet. Model the hollow inside so the mug looks right when looked into.

## Side hustle: hack the hospital (PC)

- [x] Night 3: selectable dialog. Lines show 2-4 numbered options under the speaker (click or keys 1-4). System built; night three's real conversations still to write (docs/design/coop-notes.md)
- [x] Find the hospital's IP in a leaked file or web page, then connect to it from the PC
- [x] Hospital login needs a password. Clues come from the NPCs (e.g. a pet's name), learned as they arrive in the car park
- [x] Once in, see the data of the people letting in (visitor details) (Look anybody up by surname, number, plate or department, and open their record.)
- [x] Bribe visitors, or use the stolen data some other way (Sell a person's file to whoever's asking for them, or write to them and ask for money to keep it quiet.)
- [x] Dark web: people ask for one person's file and you find them, download it and sell it, with haggling and blackmail. No more downloading everything. (bbs.nightowls.net/backroom, night 3 on; see docs/design/hacking-system.md)
- [x] How you get caught, and how you can tell you're being found out: notices, "2 users on this line", Dale ringing, Keith's questions, the phone ringing once, noise and clicks on the line. Then the police come to look at the PC: delete the files and empty the bin.
- [ ] Play-test: tune the back room's prices and how fast the hospital notices.
- [x] Overnight file transfers: downloads take 1 to 2 minutes (about twice that on the old PC), and selling a file means sending it, 3 to 10 minutes. They run while the shift goes on; still going at 07:00, the PC can be left on (click the logbook twice) and it's done by the next night. (scripts/story/back_room.gd, tools/overnight_test.gd)
- [x] Risk of getting caught grows with each action
- [x] Decide what happens when caught (fired, game over, or a fine)
- [ ] Decide the exact payoff: coins from bribes, story info, or both

## Co-op (from night three; design log in docs/design/coop-notes.md)

- [x] Build co-op: host + join by IP and port, host runs the story, up to 4 guards (scripts/autoload/net.gd, scripts/net/coop.gd)
- [x] MULTIPLAYER on the main menu. Co-op unlocks after night 2; players who haven't got there can host a new game that skips to night 3
- [x] Lobby: host shows IP + port and the guards (P1-P4); only the host presses START; joining is lobby only
- [ ] Every new night-three feature goes through one function that takes a player id (see the rules in coop-notes.md)
- [x] Co-op: everyone sees the PC's screen. Whoever is using a PC sends a small picture of it a few times a second (scripts/net/screen_share.gd); works for the booth's PC and the second hut's.
- [ ] Co-op: more arrivals per extra guard (the risk meter already rises faster; numbers still to tune)
- [x] Co-op: every guard has their own notepad: whoever had the conversation (or found the note) gets it written in theirs
- [ ] Co-op: test over a real LAN / the internet (so far tested with two copies on one machine; port 24680, or Hamachi/ZeroTier)

## Night 3 objectives and set pieces (see docs/design/night-three-lore.md)

- [x] Players who aren't in a conversation get small subtitles under the objectives showing what's going on, including the options being chosen (co-op).
- [x] From night 3 the top right objectives are required tasks that stay until done (saved; they come back each night until ticked): inspect IDs and plates (3 cars), take the call that adds someone to the list, get the printed sheet, find out why the car alarm went off, buy a pick lock, and in co-op look round the second hut.
- [x] Police walk through the lot with a torch after the second or third car. They only walk through. Walk up to them to talk.
- [x] From night 4: if the police pass a car with its boot open, they come to the hut and look inside. A hidden crate (or no stolen goods) and no PC download running is safe. Otherwise the night is lost and starts again.
- [x] Alarm car: a random parked car goes off (hazards, wig-wagging headlamps, horn). Checking it finds nothing, but a note by the driver's door says "DEALER" and names Baxter.
- [x] Alarm car: the alarm and flashing lights aren't good enough. Make the flashing brighter and the sound better (the sound is odd right now).
- [x] Police walk-through: the police officer walks straight through everything (cars, the booth, objects). Make them walk around solid things and obey collisions.
- [x] Baxter (Tom Baxter, Medical Records, clearly unwell) comes in later, about the fifth car, once the note's been found. At the window you can bring the note up: he's scared and says meet him at the payphone. Out there you can offer to sell him things (the stolen-goods menu). From then on he's the buyer at the payphone on later nights. (The anonymous "man by the payphone" is gone.)
- [x] Night 3 is about six cars from a rotating pool: Kevin always (Biscuit), Doris after the ward rings to add her, and four of Sandra, Michael, Dr Marsh, Janet and Mick.
- [x] Night 3 earns no money (payroll's frozen). Co-op: the team has a nightly quota (4 coins, +2 every 3 nights) from what the night brought in, so night 3 is lost unless they sell stolen goods. Missing it replays the night.
- [x] Pick lock: 2 coins at the Nite Stop door, in the car park. It can break (30% each try). In co-op one purchase is the team's.
- [x] Co-op: the old second hut at the back of the lot from night 3, padlocked. With a pick lock bought on an earlier night you can break in (inside: a dusty desk and an old PC, not working yet).
- [x] Night 3 reports: opening a boot doesn't report you on night 3; Dale rings and asks you to keep an eye out for stolen goods. The area supervisor's spot checks start on night 4.
- [x] No ending. The game keeps going after night 3.
- [x] Baxter in co-op: every guard sees him at the payphone and can walk up, talk and sell. The storage crate is the team's (kept in the host's save; anyone can put things in, hide it or sell from it).
- [x] The second hut's PC: a second NightWin 95 computer that works on its own (its own windows, files and user; scripts/world/pc_station.gd). Walk in once the hut's open. No story use yet (see "Co-op: second hut" for the radio link plan).
- [x] Testing menu works in co-op: a guest's buttons run on the host so everyone gets the same result. New NIGHT THREE ON buttons: unlock the second hut and its PC, car alarm, police, Baxter, fill the crate, free pick lock, and jump to night 4.
- [ ] Police: guests can talk to them, but the trip to the hut is decided on the host only. Check it in a real co-op game.
- [ ] Tune: the quota and the pick lock's break chance.
- [x] Fix: nothing night three put in the car park could be used from outside (boots, boot items, Baxter, the police, the alarm car, the note, the Nite Stop, the hut door and PC). They now work out there (v0.8.6).
- [x] Baxter waits at the back of the lot, by the fence near the old hut, smoking (a glowing cigarette so you can spot him), in a shabby mac rather than a porter's hi-vis.
- [x] Baxter smoking (the character is Baxter in the code; "Dexter" here is taken to mean him): the cigarette is floating beside his head with his hands down, not in his mouth. Fix it so he holds the cigarette to his lips with one hand, with a proper arm pose. Check it in `scripts/story/night_events.gd` (the cigarette is a fixed box at a set point).
- [x] Remake all car boots: the boots are hard to see into, so rebuild them across every car style (see `scripts/world/car_model.gd`, `scripts/world/boot_items.gd`).
- [x] Boot animations: a nice opening and closing motion for the lid on every car.
- [x] Looking into the boot: once the boot is open, the player can click it and the camera moves to look down into it from above. From there, click an item to take it.
- [x] Close a boot again after taking items (ties in with the close-boot item).
- [x] Shop item: a gadget you can buy that shows the value of each object in a boot (the player can see what's worth taking).
- [x] Police in the boot camera view: if the police walk by while the player is looking into a boot from above, Dave is caught instantly (game over).
- [x] Leaving a boot open: a call from the owner and a sharp rise in risk straight away.
- [x] Taking 1 or 2 objects, closing the boot, and being away from the car: a chance of adding no risk at all.
- [x] Sound effect for the boot: a clunk when the lid opens and when it closes, matched to the animation (and a rustle when an item is taken).
- [x] Bug: cars park in the same spot. Each visitor should get a free bay (see `_bays` and `_bay_pos` in `scripts/story/shift.gd`). Check for bays being reused or not freed when a car leaves.
- [x] Van: the van's boot doesn't work right. A van has no boot lid, it has two rear doors that open. Make the van open its two back doors (both swing out) instead of a boot lid, and let the player take items from inside. Check `scripts/world/car_model.gd` and `scripts/world/car_builder.gd` for how the boot is built.
- [x] Bug: Baxter says there's nothing to sell even though the crate has stolen goods in it. Cause: the crate-hidden flag (`world.booth.crate_hidden`, meant for the police check) also blocks the sale in `scripts/story/shift.gd` `sell_from_crate` and the payphone line in `scripts/story/night_events.gd` `baxter_talk`. Fix: only the police check should use the hidden flag; Baxter should see the crate's goods whether it's covered or not.
- [x] Baxter at the fence: the player can ask him for his ID card (the same ID check as at the window, shown on the inspect card).
- [x] Baxter smoking: add a flicking ember (the glow pulses as he draws on it) and rising smoke puffs, so it reads as smoking from the booth.
- [x] Boots (v0.8.7): saloons lift a boot lid, hatchbacks/estates/4x4s/MPVs lift the whole tailgate, the van swings two rear doors. Click an open boot to look down into it (BootScan shows prices), E closes it, with clunks. Risk waits until you walk away: 1 thing 70% clean, 2 things 40%, 3+ or a van never. Leave it open and the owner rings in (+20 risk). Police near while you're looking in: night lost. Dale mentions last night's boots in the next night's call.
- [x] Vans: the best things (4-5 of them), 1.6x the risk, never clean. Co-op: the van's back doors need two guards there.
- [x] Big things (guitar, golf clubs, fishing gear, suitcase, TV) take 2 spaces in the crate and don't fit under the desk when it's hidden (the police and the supervisor still see them).
- [x] Nite Stop is a little shop: pick lock (2) and BootScan (3).
- [x] (v0.8.8) Drivers fit their cars: every style's seat is set so the driver's head, hair and hats stay 8 cm+ under the roof lining and their knees clear the dash (the van's driver was in the dashboard).
- [x] (v0.8.8) Alarm: a new four-part 80s siren (whoops, warble, wail, horn) with the lights in time, much brighter. Police walk round cars, the booth and the rest instead of through them.
- [x] (v0.8.8) Van rear doors swing outwards (they opened into the van).
- [x] (v0.8.9) Co-op: boots go through the host. Whoever opens, closes or takes from a boot, everyone sees it; the things inside are the same for everyone; the risk is the team's; "walking away" waits until every guard has left the car; anyone caught looking in by the police loses the night for everyone. (Before, boots opened by a guest only opened on their screen.)
- [x] Co-op: no rent, food or heat. The end screen shows the team quota (a target: keep every coin) and things to buy.
- [x] Co-op: the other guard's walk animation follows how fast they're really moving (it barely moved before).
- [x] Co-op: what the team has bought (boot wedge, pick lock...) is everyone's.
- [x] Testing menu: Boot wedge (free).

## Core loop: staying alive (see docs/design/core-loop.md)

- [x] Survival meters: heat, food and rent. Each has a daily cost. Show them on screen. (Rent 2, food 1, heat 1 a day; each meter is 3 nights, refilled by paying, -1 when skipped, 0 = game over. Single player only. HUD line under the coins, pips on the end screen.)
- [x] Bank: Dave starts with 8 coins, enough for the first two days.
- [ ] Legal income: a legal night pays the bills at a slow rate. An honest run can survive but not comfortably.
- [x] Reports: 5 reports = suspicious, 7 = Dale makes it clear it must stop, 10 = fired (game over). Dale says he has footage before the firing. (Saved per slot; Dale reacts in the next night's call; 10 = FIRED on the end screen.)
- [x] Forgiveness: one report is forgiven every two days.
- [x] Risk meter for hacking and stealing: 100% = caught by the police (game over). Each action adds to it; it drops about 20% a day. (Saved per slot. Boot items add 5-25; hacking's own values unchanged.)
- [ ] Protection: a VPN helps with small hacks; a separate PC is needed for big hacks. Big hacks can catch Dave instantly without protection. Other ideas to consider: IP hiding, fake names, a contact.
- [x] Police: they walk through the lot and catch Dave red-handed. (Night lost and replayed, not game over: looking into a boot as they pass, or, from night 4, stolen goods or a PC download in the hut after they spot an open boot.)
- [x] Restart after being caught: the night restarts, but suspicion carries over. (Risk 100 at the end of the night = CAUGHT: the same night restarts, reports kept, risk set to 50.)
- [x] Suspicion carries from night to night and takes time to reduce.
- [x] Multiplayer quota: 4 coins a night shared across the guards, +2 every 3 nights. It's a target (coins are kept); missing it replays the night for everyone. Shown on the end screen instead of bills.
- [x] NPC knowledge: the player learns about NPCs (e.g. who has a guitar in their boot) so they can target items instead of stealing from everyone. (Night three: Tom's guitar, Dr Marsh's camera bag; notes go in the notepad. More people to come.)

## Journal (J) — see docs/design/journal.md

- [x] Press J to open the journal: the character brings the book up, flicks a few pages, then lands on the Objectives double page. Closing it has a book-closing animation. (v0.8.10: a worn black pocket notebook with an elastic strap, held in both hands; out of the pocket, strap off, cover opens, five pages flick, lands on Objectives. J / Esc / right click: covers clap shut, strap back on, down. Synthesised sounds for each: tools/gen_journal_sfx.py.)
- [x] Tabs down the left: Objectives (first), Visitors, Guards, Mechanics. (Click a tab, or Tab / A / D: one page turn.)
- [x] Objectives: story-linked hints that get easier if the player isn't progressing. Mark a mission as main to pin it in the top-right box. (Jobs: Tonight's shift, The hospital computer, Money on the side, The old hut (co-op), The car in Row C. A "Stuck? Need a nudge..." line only turns up after about 2.5 minutes stuck on a step; two nudges a step, each more direct, in red pen.)
- [x] Visitors: an entry per visitor, filled in as they're learned about. Shows if the player has taken or stolen from their car. (Met at the window or the fence; what they said in conversation goes on their page; "(boot)" on the list and "Their boot: took ..." in red.)
- [x] Guards: information about the guards. (Me, the other guards in co-op, and Roy Kessler from the MISSING poster, whose page changes once he's turned up at the window.)
- [x] Visitors and Guards pages: a little picture at the top of each entry (a portrait of the person, like a photo clipped to the page). (Taped-in Polaroids rendered from their own 3D models with a flash; Roy's is cut from his poster.)
- [x] Mechanics: explains mechanics as they unlock. (19 pages, each unlocked by the night, a milestone or an upgrade; "New page in your journal" pops up.)
- [x] Co-op: the journal is shared. Pinning a mission pins it for everyone. Nobody can add notes to the journal (notes go in the notepad).
- [x] Co-op: other players see the character holding the book and flicking pages.
- [x] The journal lives in the pocket: it takes no space and can be opened any time. (The world keeps going while it's open.)
- [ ] Journal: more jobs as the story grows (nights four on), and a page for Dale and the supervisor.
- [ ] Journal: check the nudge timing (2.5 minutes a step) in the play test.

## The town round the car park (v0.8.10)

- [x] Built up round the lot: the city's towers on the skyline (red lights on the tallest), terraced houses behind the booth and past the far road, blocks of flats east and west (scripts/world/city.gd).
- [x] Windows light up and go off through the night: about 40% lit at 23:00, down to about 6% by 03:30, a few early risers from 04:00. Some are tellies, flickering blue. Porch lights on some houses.
- [x] Cars that never come in: a road behind the booth (headlight beams, an engine going by) and one beyond the far fence. Busy at 23:00, a trickle at 03:00, picking up from 05:30.
- [x] More trees along the roads, round the flats and on the verges.
- [x] Puddles: seven big ones in the lot (since the flood). Walking or driving through sends out rings of ripples, with a splash (scripts/world/puddles.gd). Guards, the police and visitors' cars all splash.
- [ ] Performance: check the city (about 2,000 windows in one MultiMesh, 4 street lights, beams on near-road cars) on a low-end machine.
- [x] A parade of eight shops across the far road (chippy, video shop, bookies, launderette, curry house, offy, hairdresser, newsagent) with signs, lit windows, shelves, awnings and street lamps. They shut one by one through the night; one sign flickers (v0.8.11).
- [x] A night bus (N29) now and then, a railway viaduct with a lit train every few minutes (none 01:30 to 05:00), a floodlit church spire, a tower crane with red lights, and the town's glow on the cloud (v0.8.11).
- [x] People on the pavements: someone home from the pub, a dog walker, someone under an umbrella (v0.8.11).
- [x] Passing cars rebuilt: tapered bonnets, bumpers, plates and turning wheels (v0.8.11).
- [x] An ambulance now and then: blue lights along the far road, the traffic pulls over, and it turns in to A&E (scripts/world/ambulance.gd).
- [x] A fox, some nights after midnight: it crosses the car park, tries the bin by the hut, and runs if you get near (scripts/world/fox.gd).

## Animations (v0.8.11)

- [x] One walk cycle for everyone (scripts/world/gait.gd): legs with knees, arms with elbows, hips drop at full stride. Used by visitors, the police, co-op guards and pavement walkers.
- [x] Co-op guards: walk with the new cycle; sitting has bent knees and forearms on the desk.
- [x] Visitor and leaving cars: wheels turn as they roll; the body dips under braking and rocks back when it stops.
- [x] First person: the head dips as each foot lands (footstep sound in time) and sways a little side to side.
- [x] Doors on visitors' cars: the driver's door swings open, the inside light comes on, they climb out and it shuts behind them. All ten car shapes (`tools/car_studio.gd -- --doors`), and the supervisor's van.

## The old hut (solo and co-op)

- [x] Solo: the hut is there to break into and use as a store. It has a kettle and a calendar, and an army footlocker for a second storage box (v0.8.11).
- [x] Click the door to shut it behind you. Left open, the police on their walk-round notice and look in: stolen things in the box lose the night; an empty box gets a new padlock and you have to pick it again (v0.8.11).
- [x] The hut PC is co-op only.

## Co-op: second hut (multiplayer only)

- [x] Build a second hut for co-op only. It is super basic and has to be broken into. The only thing inside is a second PC. (v0.8.3-v0.8.5: back right of the lot, padlocked, lamp inside, a working separate PC.)
- [x] Second PC starts with no internet and no connection to the main hut (v0.8.11: games only until the radio link). (For now it's a full working PC with internet, for testing; cut it off until the radio link is built.) Once connected, it can download files, surf the web and log things. Nothing else in the new hut.
- [x] Hut access: walk to the second hut across the lot. Break in with a pick lock (Nite Stop, 2 coins, 30% chance to snap), the night after buying it.
- [x] Link between the huts: radio link (v0.8.11). Rain weakens it, a storm leaves about a third, and close lightning knocks it out for a few seconds. It is weaker in heavy rain, so the link can get worse in storms.
- [x] Link parts (v0.8.11: a CB set in one parked car's boot each night from night 6, or 5 coins second-hand at the Nite Stop from night 4). Original plan: two radios and an aerial each (one set for each hut). Too expensive for Dave to buy new, so there are two ways to get them without stealing:
  - Buy them from the weird guy who buys stolen goods (he also has a shop). Ties in with the stolen-goods buyer.
  - Buy second-hand from an online shop on the PC (a fallback for players who don't want the shop option). Cheaper than new, but it still costs coins and takes a day to deliver, like the boot wedge.
  - Stealing them from a car is still possible as a riskier option.
- [x] Installing the link (v0.8.11, booth back wall and the hut): look up at the right point on each hut and click it. The prompt says "Install radio mast". Now you fit it yourself instead of a fade to black: brackets and bolts, the pole, the top section, the CB set, the cable, the aerial, switch on (13 seconds, `scripts/world/radio_mast.gd`). You see your own hands do it, and the other guards see you doing it. Do this for both huts.
- [x] After both radios are installed, the PC gets new software. The player uses it to connect the two PCs. (New Hardware Found shows each step of the set-up with an animated picture, then HutNet opens. HutNet is on both PCs from then on.)
- [x] Setup takes a few minutes in game (about 2.5 minutes, and you can walk away).
- [x] Visibility: the main hut's PC logs each connection and file transfer, so the main player can see what the second hut is doing. (HutNet's log: on, off, web sites, calls, downloads, files.)
- [x] Second PC uses: download, browse, log, and transfer files from PC to PC between the two huts. The transfer is much faster than the internet but still slow.
- [x] Once connected, share the main hut's internet with the second hut. The link can be turned on and off from the main hut. (HutNet: "Let OLD-PC use the phone line".)
- [x] Shared internet is much slower, so the two huts can do two things at once, but each gets a slower connection.
- [x] Downloads are slower than they were, slower still on the old PC, and can be left running to the next shift. (The owner's numbers, 23 Dec: a bit over a minute; 3-10 minutes to send one.)

## Night 3 people and dialog

- [x] Write night three's people, each with their own side-window dialog (scripts/story/dialogs/night_three.gd): Sandra, Michael, Kevin, Dr Marsh, Janet, Doris, and Mick Doyle (wrong car: turn away), plus Tom Baxter (now the dealer, after the note). Michael has the guitar now. Dale's own night-three call. (Desk phone and patrol conversations still to write.)
- [x] Dialog options for every night three conversation, with the safe option and the 2-4 numbered choices.
- [x] Hacking clue: Kevin Platt's dog Biscuit (the hospital password), from his night-three window chat. NPC knowledge for boots: Tom's guitar, Dr Marsh's husband's camera bag.
- [x] Hacking clue: the printed paper with the hospital's IP is handed to the guard by an old, friendly staff member: Doris Fenn (64, Ward 7 clerk), a new night-three arrival, hands over the staff newsletter (scripts/story/dialogs/doris.gd).
- [x] Printed sheet from the elderly staff member: the printer footer carries the hospital address (10.113.7.20, the same one the leaked memo gives, so either route works) and the newsletter gives the staff noticeboard, www.ashfordgeneral.org/staff (a new intranet page with the MediCare Remote download link, not linked from anywhere else).

## UI

- [x] Show which night it is: "NIGHT 3" beside the coins all night, and a "NIGHT THREE" title as each night starts

- [x] Bug: clicking a car's plate to check it fills too much of the screen. The plate view (`inspect.show_plate` in `scripts/ui/inspect.gd`) should be smaller. Also stop it opening when the player doesn't want to check the plate (only open it on a deliberate click on the plate).
- [x] Bug: NightLink shows up on the desktop and Start menu from night three with no download. It should only appear after the MediCare download is finished and installed (see docs/design/hacking-system.md). The icon is added in `scripts/desktop/os.gd` when `SaveGame.night() >= 3`.
- [x] Bug: the NightLink UI overlaps other UI. Fix the layout so it does not overlap.

## Night 3

- [x] Leave the hut (night 3 on, solo and co-op): GET UP / G, walk the booth, the back door takes you out into the car park and back (scripts/player/roam.gd). Torch outside. Clocking out still works (come back in first)
- [x] One desk chair: only one guard sits at a time; standing guards can still use the phone, window, barrier, logbook and PC
- [x] The chair moves with the player: rolls back when you get up, back in when you sit, swivels with your view, and rolls over when you lean to the side window or in to the screen
- [ ] Walkable area: take screenshots of the lot from player eye height and check it looks right from every angle (a few checked: towards the lamp, back at the booth)
- [x] Walkable area: make sure the player cannot leave the lot (the fence, the tree line, the shop and the end of the access road stop you; cars, the booth, lamp island, payphone and bin are in the way)
- [x] Cars stop for you if you're in the way (coming in, backing out, going home), wait, then toot, then shout. The 3am car stops too, but it never sounds its horn (scripts/world/road_sense.gd).
- [x] The end of the access road behind the booth: a timber rail, bollards, a speed hump, a sign each way, and a roadworks lamp nobody's collected (scripts/world/road_end.gd). Walk up to it and Dave says why he's not going any further.
- [x] Boot wedge: bought on the end-of-shift screen (2 coins), there from the next night. (Ordering it on the PC is still an option for later.)
- [x] Be able to open the boot of any car in the lot (night three on, outside, with the wedge). The lid swings up; each car has 0-5 items.
- [x] Opening a boot for no reason: the car's owner gets angry and reports it to Dale (+1 report each boot).
- [x] Be able to close a car boot after opening it (not only open it).
- [x] Dale's call after looting is too fast. Nobody has had time to report it yet. Give the owner time to notice and report before Dale rings (timing still to set).
- [x] Dale's reaction to a report: first tells the player to keep an eye out for people, then gets suspicious of the player if it keeps happening.

- [x] Boots are real: every car has a boot well and a hinged lid with a boot light; 0-5 items (20 kinds, scripts/world/boot_items.gd) lie in it without overlapping. Click one to take it: adds its own risk and takes 1-2 of 3 carry slots. Drop them in the storage crate in the hut. Tom's and Dr Marsh's boots hold what they mentioned.
- [x] Storage crate in the hut (10 slots, kept between nights, holds story items too, can be hidden under the desk).
- [x] The man by the payphone turns up in person some time in the night; talk to him and pick what to sell from the crate.
- [x] Area supervisor spot checks: a van warning, then if the crate is out (or you're carrying stolen goods) he takes it all, reports you twice and adds risk.
- [x] Buyer (Baxter): haggling over the price (scripts/story/haggle.gd).
- [x] Buyer: sell radio parts for the second hut's link (see "Co-op: second hut"). (Co-op, night four on, while the huts need one: 3 coins and +6% risk, once a night.)
- [x] Buyer: his own name and lines (Tom Baxter, Medical Records, unwell), and he comes back on later nights once you've made a deal.
- [x] Buyer: different moods on different nights (nervous, greedy, desperate), changing his prices.
- [x] Co-op: the guards share one crate (the host's).
- [ ] Co-op: supervisor spot checks are single player only for now; decide how they work with several guards.
- [x] Spot checks (night 4 on): his van really pulls up behind the hut, he walks round and knocks. Say "give us a minute" (once) and hide the crate, or say there's a car waiting (there'd better be). Outside, you can send him off to look at Row C (scripts/story/spot_check.gd; TESTS, SUPERVISOR'S SPOT CHECK).
- [ ] Play-test: walk out to the buyer and sell to him, and watch the crate slide under the desk (both panels and the spot check were tested with test switches, not played through).

## Bugs

- [x] Bug (fixed v0.8.10): players can click through the booth to open the door when they are on the wrong side of it. The door should only be usable from the correct side (the booth's door interaction in `scripts/world/booth.gd`, and the leave-booth flow in `scripts/story/shift.gd`).
- [x] Bug: the radio's aerial goes through the window sill. The radio sits against the front window (`scripts/world/desk_props.gd` `_build_radio`, position z -0.93), and the aerial passes through the sill board at about y 0.95. Fix by moving the radio back from the sill or leaning the aerial back
- [x] Bug: the night's clock ran while the title screen was up and while the game was loading, so a shift could start late (or already be over).
- [x] Bug: the flats round the lot were built back to front: all you saw of them was a blank black wall.
- [x] Bug: surfaces that flickered through each other in 24 places (the ambulance, the train, the van's sides, the booth's trim, the shop...). `tools/overlap_test.gd` finds them.
- [x] Testing menu: no button can break the night, the story or your save any more (see README, "The testing menu").

## Web and story hints

- [x] Web: news article about a hacker earning millions from stolen data (a little hint of the hacking side hustle). Show it on night 2/3 only, on the Ashford Gazette site, and add it to the site search index

## Ideas (not committed)

- [x] Night 2 ambience: rain-soaked paperwork (ID cards or the list) is smudged and harder to read, as a small hint the player can use or ignore.
- [x] Night 2 ambience: the coffee on the desk goes cold over the night, with a visible change in the steam.
- [x] Night 2 ambience: the radio crackles more in heavy rain, and the station fades in and out, as a small hint the rain is heavy.
- [x] Night 2 ambience: a previous operator's doodles and notes in the logbook margins, including a mention of the car in row C that hasn't left.
- [x] Night 2 ambience: the wall clock ticks a little louder at 02:00.

## Done

- [x] Location build v0.1: booth, car park, weather, lightning, radio, desk and CRT terminal
