# Dark Park

A spooky ambience game. It is October 1989 and you work the night shift in a
car park security booth. You sit at your desk with a beige CRT terminal in front
of you. Through the big rain-streaked window there is a dark car park, lit only
by one sodium street lamp and the light spilling from your booth.

Built with **Godot 4.5** (free, open source). The Windows build is a folder: `DarkPark.exe` plus the
Chromium files that power the in-game web browser.

![Desk view](docs/screenshots/desk_view.png)

| | |
|---|---|
| ![Terminal](docs/screenshots/crt_zoom.png) | ![Looking left](docs/screenshots/look_left.png) |
| ![Storm](docs/screenshots/storm_lightning.png) | ![The lot](docs/screenshots/lot_overview.png) |

## Status: location build (v0.1)

The location and its ambience are done; missions and story come next.

* **Booth:** wood-panelled walls, desk with drawers, sill, flickering fluorescent
  tube, wall clock that follows the in-game time, calendar (Friday 13th circled),
  cork board, filing cabinet, a door.
* **Desk:** green-phosphor CRT terminal (live time, weather, event log), keyboard,
  mouse, push-button phone, logbook, coffee with steam, flashlight.
* **Radio:** a transistor radio playing a late-night station (five CC0 jazz and blues tracks through a
  small-speaker filter with FM hiss). The sound comes from the radio itself, so it pans
  as you look around. Click it to switch it off and on. The dial glows when it is on.
* **Car park:** wet asphalt with puddles that reflect the lamp and ripple in the rain,
  worn bay lines, three parked cars and a van, a barrier gate, the "LOT C" sign,
  the Nite Stop 24h store on the east edge (lit aisles, sign, door lamp), four CCTV cameras,
  a payphone, a chain-link fence, the tree line, and a distant town with a few lit windows.
* **Lighting:** an orange sodium lamp with a volumetric cone through the mist, a halo,
  shadows and the occasional sputter. Light from the booth spills out onto the lot.
  The CRT throws a green glow, and the glass reflects the interior. Light bounces: lamplit tarmac
  warms the side of a car, the monitor tints the desk. Away from the lamps the town's glow off low
  cloud leaves dark shapes to walk between, and your torch throws shadows. (Bounced light, corner
  shading, reflections and the rest have switches on the GRAPHICS page.)
* **Weather:** rain with mist that drifts between light drizzle and heavy downpours,
  wind gusts, and lightning during heavy spells (sky flash plus delayed thunder).
  Raindrops bead and run down the windows, water drips off the roof edge, and rain
  is only visible where light catches it.
* **Trees:** every tree and bush sways in the wind. The bend increases with height,
  leaves flutter, and the shadows under the lamp move too.
* **Sound:** layered rain (light, heavy, roof, window, gutter), wind, distant traffic,
  thunder, fluorescent hum, CRT whine, lamp buzz, ticking clock and creaking trees, and now and
  then something far off (a dog, an owl, a train, the church clock striking).
  Outdoor sounds are muffled through the glass and indoor sounds are positional. Doors, engines,
  footsteps, the phone and the barrier are real recordings; each caller has a voice of their own.
* **PS1-era look:** 640×360 internal resolution, nearest-neighbour textures,
  15-bit colour with ordered dithering, film grain and a vignette.

## The computer (NightWin 95)

Click the CRT to lean in. You get the green Nightwatch terminal first; **click the glass** (there is
a prompt at the bottom) to start the workstation: BIOS text, a splash screen, then a
Windows-95-style desktop with a Start menu, taskbar, draggable/resizable windows and a mouse
cursor. The PC is fully usable with the mouse and keyboard.

| Program | What it does |
|---|---|
| **NightNet Explorer** | Web browser. Shows a fictional 1990s web (a local paper, a national news wire built from real 1995 headlines, a parking authority, a security-company site, a personal homepage, a night-shift message board, a weather page, a search engine...). Type words in the address bar to search it. It can also open **real** pages (see below). |
| Mail | A small inbox of messages from the night team. Compose a message and you may get a reply. |
| Notepad | Edit and save text files on the fake disk. Opens the shift notes, patrol sheet, etc. |
| Paint | Pencil, brush, eraser, fill, spray, line, rectangle, ellipse, colour picker. |
| Calculator, Minesweeper | They work. |
| MS-DOS Prompt | `dir`, `cd`, `type`, `cls`, `ver`, `ping`, `who`, `edit`, `start`... |
| My Computer / Explorer | Browse drives A:, C:, D:, Control Panel, Network Neighborhood and the Recycle Bin. Double-click to open. |
| Gate Control | Opens and closes the **real** barrier gate in the car park. |
| CamLink | Live CCTV from four real cameras in the 3D world, in a 2x2 grid: lot east, lot west, the store door from above, and the entrance gate. Click a picture to enlarge it. If you sit back with CamLink open it fills the screen, so the feeds stay on the CRT. |
| Run..., Find, Help, Display and Date/Time properties | As you would expect. |

Start > Shut Down > *Restart in MS-DOS mode* takes you back to the green terminal. Look in the
folders on the C: drive, the floppy in A:, the Recycle Bin and the Inbox for the story.

| | |
|---|---|
| ![Browser](docs/screenshots/desktop_browser.png) | ![Apps](docs/screenshots/desktop_apps.png) |

### Real web pages and YouTube

The browser first "dials" the modem, then opens real `http://` and `https://` sites in an
embedded **Chromium** engine ([gdCEF](https://github.com/Lecrapouille/gdcef)): full pages,
JavaScript and video, so YouTube works. Pages are shown in 256 colours with a dither, like a
1995 display (View > 256 Colours turns that off). The page's sound comes out of the monitor.
Click the page to give it the keyboard. The fictional 90s sites still use the small built-in
renderer. Nothing is kept between sessions (incognito).

Chromium is about 2 GB unpacked, so it is not in git. After cloning, run `tools/fetch_cef.sh` once.
Without it the game still runs; real sites then fall back to the simple built-in renderer.

## Co-op (night three on)

Up to four guards can share the shift. **MULTIPLAYER** on the title screen:

* **HOST A GAME**: pick a save that has finished night two, or start a new game that skips straight to
  night three (for players who haven't unlocked co-op yet). The lobby shows your IP address and port.
* **JOIN A GAME**: type the host's IP address and port (default **24680**). On the same network that's
  all; over the internet the host forwards UDP port 24680 on their router (or you all use Hamachi or
  ZeroTier). Friends can only join from the lobby, before the night starts.

The host runs the story and their save is the one that changes. Friends play as guests and keep nothing.
There is one desk chair: P1 starts in it and P2-P4 start on their feet, but standing you can still use
everything (phone, side window, barrier, logbook, and the PC one guard at a time). Anyone can get up,
walk out into the car park and come back, and sit down when the chair is free. Anyone can open the window, take an ID card or press the
barrier buttons; whoever opened the window (or answered the phone) picks the dialog replies; one guard
at a time can use the PC. At 07:00 the host clocks out and presses NEXT NIGHT for everyone.

Testing on one machine: run `godot --path . -- --host` in one window and `godot --path . -- --join=127.0.0.1`
in another (use different `HOME`s so the saves don't clash).

## Controls

Nights one and two are played with the mouse. From night three you walk about too. Pause (Esc), then CONTROLS, has the
list, the mouse speed, and a button for each key you can change (W A S D, E, G, J and N). The game's own hints always
name the keys you've picked, and in co-op everybody has their own.

| Input | Action |
|---|---|
| Move mouse | Look around (move toward a screen edge to turn your head) |
| Left click | Use what you are pointing at (its name appears at the bottom) |
| Click the CRT | Lean in to the terminal |
| Click the radio | Switch the music on/off |
| Right click | Sit back (at the desktop, right click is the PC's right button; right click the monitor frame to sit back) |
| Esc | Close a menu or dialog on the PC, else sit back, else pause (Q quits while paused) |
| Keyboard | Typing works while you are using the PC |
| F11 | Toggle fullscreen |
| F12 | Testing menu (pause screen): see [below](#the-testing-menu) |
| G (or the GET UP button) | Night three on: get up / sit back down in the desk chair |
| WASD / arrows + mouse | Walk and look while standing (night three on, and at the end of every shift) |
| J | Journal |
| N | Notepad |
| E (standing) | Use what's in the middle of the view: the back door takes you out into the car park and back in |

Developer keys (for testing the atmosphere):

| Key | Effect |
|---|---|
| F1 / F2 / F3 / F4 | Weather: clear / rain + mist / storm / fog |
| F5 | Lightning strike now |
| F6 | Toggle a heavy-rain spell |
| F7 | Make the booth light flicker |
| F8 | Open/close the barrier gate (the same as the buttons on the wall) |
| F9 | Show the weather readout and FPS |

## Running it

1. Install [Godot 4.5](https://godotengine.org/download) (standard build, not .NET).
   Run `tools/fetch_cef.sh` once to download the browser engine.
2. Open Godot, click **Import**, and pick this folder's `project.godot`.
3. Press **F5** (Run).

## Testing without playing a whole night

An autoplay bot plays a night through the same entry points a player uses (phone, window, ID card,
barrier, notepad, logbook, light, door) and reports `BOT RESULT: PASS` or `STUCK` with a dump of the
state, so soft locks show up straight away.

```
tools/playtest.sh /path/to/godot                 # nights 1 and 2, three play styles each
godot --headless --path . -- --autoplay --night=2 --speed=30
```

Styles: `--autoplay` (perfect; on night 3 it also takes the dog question, then dials the hospital, logs in, downloads two people's files and sells any that are wanted), `=timeout` (lets every dialog timer run out), `=sloppy` (lets everyone in, logs nothing), `=notes_early` (writes
the ward's changes down during the call). `--speed=N` runs the game N times faster and
`--night=N` starts on that night. Both write a save slot, so use a throwaway `HOME` (the script does).

Other testing flags (add after `--`): `--carstyle=sports` (a car with its driver at the window),
`--wet=0.9` (wet sill), `--logbook`, `--car=0 --idcard` (the ID card), `--dialog=window|phone|patrol`,
`--autoplay=roam_out --night=3` (goes outside and stays out till 07:00), `--roam=up|out[,x,z,yaw]` (stand up / stand in the car park),
`--desktop=remote --hackstep=dial|login|wrong|find|files|keith|trace|done --night=3` (the hospital connect tool),
`--desktop=browser --url=http://bbs.nightowls.net/backroom/ --backroom=lowe,plant --brfiles=lowe --night=5` (people asking for files),
`--desktop=notepad --path=C:\DOWNLOADS\LOWE_J.TXT`, `--time=6.5`, `--weather=storm`, `--cam=x,y,z,yaw,pitch`.

Tests that load the real game with no window (each prints `RESULT PASS`): `night`, `story`, `sound`, `scoring`,
`hack`, `dialog`, `overlap` (looks for surfaces that would flicker through each other) and `debug_menu`:

```
HOME=$(mktemp -d) godot --headless --path . -s tools/night_test.gd
```

### The testing menu

F12 (or TESTING on the pause screen). The buttons hurry the night along or hand you things, and they're made so
that nothing you press can break the story or lose your progress:

* **It's always the one night that's going on.** *Next car now* brings the next person on tonight's list early; it
  never makes a second car. *Go to clock-out*, *Get up and leave* and *End screen* call off whoever's left (they don't
  count for or against you) and finish the night the usual way. The clock only goes forward.
* **A button that makes no sense right now says why** ("Answer the phone first", "You haven't met Baxter yet. It
  starts with a note...") instead of doing half of it.
* **Jumping to a night leaves a save that fits that night.** Jumping back clears away what hadn't happened yet.
* **Your own save is put to one side** the first time a button would change it. *Put my save back* restores it exactly.

What each button does, and when it won't, is in `scripts/story/test_menu.gd`. `tools/debug_menu_test.gd` presses all of
them at the worst moments (phone ringing, a card in your hand, on the end screen) and at random.

### The testbot (long sessions, live view, AI player)

The [darkpark-testbot](https://github.com/YordalStun/darkpark-testbot) program runs builds for hours or days, shows
them live in a web page, lets you take over when a bot is stuck, lets a local AI play, tests co-op and
benchmarks, and writes a report with a timelapse. It drives the game through `scripts/bot/bot_link.gd`, which only
exists when the game is started with `--botlink=PORT` (the testbot does that); normal players never have it.
The link sends the game's state, log lines (Godot 4.5's `Logger`), perf and JPEG frames to the testbot, and takes
raw input (takeover) and player-like actions (point at a thing and click it, walk up to it, pick an option, press a
key, click the PC screen) back. With the link, `--autoplay` reports `STUCK` to the testbot instead of quitting, so a
person can take over and hand back.

## Building the game

```bash
tools/fetch_cef.sh
tools/package_windows.sh /path/to/godot build/windows
```

That exports `DarkPark.exe`, copies the Chromium files next to it, and zips the folder as
`build/windows/DarkPark-windows.zip`. Every push also runs `.github/workflows/build.yml`, which
does the same (GitHub > Actions > latest run > Artifacts > `DarkPark-windows`).

## Project layout

```
project.godot              Godot project (autoloads, global shader values)
scenes/main.tscn           Entry scene
scripts/
  main.gd                  Low-res render pipeline, input, dev keys, screenshot mode
  autoload/weather.gd      Weather state + profiles (the story controls weather here)
  autoload/night_clock.gd  In-game time (23:04 -> morning)
  world/world.gd           Environment, sky, fog, glow; assembles the location
  world/booth.gd           Booth architecture, ceiling light, clock, decor
  world/desk_props.gd      CRT, keyboard, phone, radio, logbook, mug...
  world/parking_lot.gd     Ground, lines, cars, gate, sign, fence, trees, town
  world/street_lamp.gd     Sodium lamp (light, halo, sputter)
  world/barrier_gate.gd    Barrier arm with open()/close()
  world/store.gd           Nite Stop 24h store
  world/cctv.gd            The four CCTV cameras (render only while CamLink is open)
  world/weather_fx.gd      Rain, splashes, roof drips, lightning, mist density
  world/ambience.gd        All ambient audio and mixing
  world/tree_builder.gd    Low-poly tree/bush generator
  world/car_builder.gd     Low-poly car/van generator
  player/desk_camera.gd    Seated mouse-look, hover, zoom to CRT
  player/interactable.gd   Clickable objects (phone, radio, logbook, CRT)
  ui/crt_terminal.gd       The terminal screen contents
  ui/hud.gd                Prompt text, pause screen, cursor
  desktop/os.gd            NightWin 95: boot, desktop, taskbar, Start menu, window manager
  desktop/w95.gd           Win95 look: bevels, Theme, fonts, cursors
  desktop/window.gd        Window frame (drag, resize, minimise/maximise/close)
  desktop/dialogs.gd       Message box, Run, Shut Down, dial-up, file dialog...
  desktop/html_view.gd     HTML -> RichTextLabel renderer (the fictional 90s web)
  desktop/web_engine.gd    Embedded Chromium for real sites and YouTube
  desktop/web_pages.gd     The fictional 90s web
  desktop/vfs.gd           The fake disk and its files
  desktop/apps/            Browser, Mail, Notepad, Paint, DOS, Minesweeper, Calculator, ...
  util/mesh_kit.gd         Geometry + material helpers
shaders/                   Rain, window glass, wet ground, foliage, sky, CRT, post FX
assets/audio/              Sound effects (see assets/audio/CREDITS.md)
assets/textures/           Generated textures (name.png) and their relief maps (name_n.png: bumps, and how shiny each bit is).
                           tools/build_textures.py makes them; replace with hand-made art any time
assets/fonts/              VT323 terminal font, Liberation fonts for the desktop (SIL Open Font License)
assets/desktop/            Generated icons and web graphics for the desktop
tools/                     Scripts that rebuild the textures, sounds and desktop art;
                           desktop_test.gd / desktop_interact_test.gd run the desktop on its own;
                           night_test.gd / story_test.gd / sound_test.gd check the game's rules, story and
                           sounds, and sound_check.py records the real mix and measures it
```

The location is built in code, so tweaking a position or colour means changing one
number. Pieces can be moved into hand-made `.tscn` scenes whenever that is more convenient.

## Hooks ready for the story

```gdscript
Weather.set_profile("storm")          # clear, rain_mist, drizzle, storm, fog
Weather.force(0.0, 0.05, 1.0, 30.0)   # exact rain, wind, fog over 30 s
Weather.strike_lightning()
NightClock.set_time(2, 13)
world.booth.set_power(0.0)            # kill the booth light
world.booth.force_flicker()
world.lot.lamp.level = 0.0            # street lamp off
world.lot.gate.open()
world.props.terminal.add_log("MOTION DETECTED - ROW C")
world.props.radio_player.set_on(false)   # radio off (e.g. for a scare)
world.cctv.cams[2].camera               # the store-door CCTV camera (a real Camera3D)
world.lot.store.door_light.visible = false
world.props.desktop.open_app("notepad", {"path": "C:\\MY DOCUMENTS\\SHIFT NOTES.TXT"})
world.props.desktop.vfs.write("C:\\MY DOCUMENTS\\NEW.TXT", "...")   # drop a file on the PC
world.props.desktop.mailbox.append({"from": "?", "subj": "...", "date": "Now", "unread": true, "body": "..."})
world.props.phone_interact.activated.connect(...)  # phone, radio, logbook, CRT
```

## Credits

* Sounds and radio music: CC0 recordings from OpenGameArt.org plus synthesised effects. See
  [assets/audio/CREDITS.md](assets/audio/CREDITS.md).
* Fonts: [VT323](https://fonts.google.com/specimen/VT323) by Peter Hull and the
  [Liberation fonts](https://github.com/liberationfonts), both SIL Open Font License.
* Everything else (textures, models, shaders) was made for this project.
