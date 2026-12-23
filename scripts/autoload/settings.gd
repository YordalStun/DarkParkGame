extends Node
## Player settings, saved to user://settings.cfg: master volume, mute, and a level for
## each part of the mix (rain & weather, radio music, room ambience).
## Owns the Master bus volume: the player's volume times the start-up fade-in,
## on top of the game's fixed MASTER_DB headroom.

signal volume_changed(volume: float, muted: bool)
signal mix_changed  ## one of the channel levels below changed
signal graphics_changed(key: String)
signal keys_changed

## Controls (pause screen > CONTROLS). What each key does -> what it's called on that page.
const KEY_ROWS := {"forward": "Walk forward", "back": "Walk back", "left": "Step left", "right": "Step right",
	"use": "Use / open / close", "chair": "Get up, sit down", "journal": "Journal", "notes": "Notepad", "radio": "Walkie-talkie (co-op)"}
const KEY_DEFAULTS := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"use": KEY_E, "chair": KEY_G, "journal": KEY_J, "notes": KEY_N, "radio": KEY_R}
## Keys that always do the same thing, so they can't be given another job.
const KEYS_TAKEN := {KEY_ESCAPE: "Esc", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter", KEY_SPACE: "Space", KEY_TAB: "Tab",
	KEY_UP: "the arrow keys", KEY_DOWN: "the arrow keys", KEY_LEFT: "the arrow keys", KEY_RIGHT: "the arrow keys",
	KEY_1: "1", KEY_2: "2", KEY_3: "3", KEY_4: "4", KEY_META: "that key"}
const LOOK_MIN := 0.2
const LOOK_MAX := 3.0
var keys := KEY_DEFAULTS.duplicate()
var look_speed := 1.0       ## mouse speed on foot
var look_invert := false    ## mouse forward looks down

## Graphics options (pause screen > GRAPHICS). "pixels" picks the internal render height:
## 0 = 360 (PS1 look), 1 = 480, 2 = 720, 3 = full resolution.
const PIXEL_HEIGHTS := [360, 480, 720, 0]
const FPS_CAPS := [0, 30, 60, 120, 144]
var graphics := {
	"pixels": 0, "fullscreen": false, "vsync": true, "fps_cap": 0,
	"mist": true, "reflections": true, "ao": true, "bounce": true, "glow": true,
	"retro_colour": true, "grain": true, "shadows": true, "show_fps": false,
	"motion": 0,   ## camera motion: 0 full, 1 reduced, 2 minimal
}

const PATH := "user://settings.cfg"
const MASTER_DB := -3.0     ## fixed headroom (the limiter keeps peaks under -1.5 dBFS)
## Mix channels the pause screen shows a slider for: key -> label.
const CHANNELS := {"weather": "RAIN & WEATHER", "music": "RADIO", "ambience": "ROOM & LOT", "cars": "CARS", "voices": "VOICES"}

var volume := 0.8           ## 0..1
var muted := false
var fade := 0.0             ## 0..1, driven by the start-up fade-in
var last_join_ip := ""      ## the co-op host typed in last time (JOIN A GAME)
var mix := {"weather": 0.7, "music": 1.0, "ambience": 1.0, "cars": 0.8, "voices": 0.8}   ## 0..1 each


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
		muted = bool(cfg.get_value("audio", "muted", muted))
		for k in mix:
			mix[k] = clampf(float(cfg.get_value("audio", k, mix[k])), 0.0, 1.0)
		for k in graphics:
			var v = cfg.get_value("graphics", k, graphics[k])
			graphics[k] = v if typeof(v) == typeof(graphics[k]) else graphics[k]
		var mine := {}
		for k in keys:
			if cfg.has_section_key("keys", k):
				mine[k] = int(cfg.get_value("keys", k))
		for k in keys:      # (new since they last played: its own key, or the next one that isn't taken)
			if not mine.has(k):
				mine[k] = keys[k]
				for other in [KEY_T, KEY_Y, KEY_U, KEY_H, KEY_K, KEY_L]:
					if mine.values().count(mine[k]) > 1:
						mine[k] = other
		var all: Array = mine.values()
		if all.all(func(c): return key_free(c) and all.count(c) == 1):   # (or else they stay as they came)
			keys = mine
		look_speed = clampf(float(cfg.get_value("controls", "look_speed", 1.0)), LOOK_MIN, LOOK_MAX)
		look_invert = bool(cfg.get_value("controls", "look_invert", false))
		last_join_ip = str(cfg.get_value("coop", "last_join_ip", ""))
	apply()


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	apply()
	save()
	volume_changed.emit(volume, muted)


func set_muted(m: bool) -> void:
	muted = m
	apply()
	save()
	volume_changed.emit(volume, muted)


func set_mix(channel: String, v: float) -> void:
	mix[channel] = clampf(v, 0.0, 1.0)
	save()
	mix_changed.emit()


## Gain in dB for a mix channel (same square-law feel as the master slider).
func mix_db(channel: String) -> float:
	var lin: float = mix.get(channel, 1.0)
	lin = lin * lin
	return -80.0 if lin < 0.0001 else linear_to_db(lin)


func set_graphics(key: String, v) -> void:
	graphics[key] = v
	save()
	graphics_changed.emit(key)


## Can this key be given a job at all?
static func key_free(code: int) -> bool:
	return code != KEY_NONE and not KEYS_TAKEN.has(code) and not (code >= KEY_F1 and code <= KEY_F12)


## Gives `action` a key. If something else had it, the two swap, so nothing's ever left without one.
## Returns the action it swapped with ("" for none).
func set_key(action: String, code: int) -> String:
	if not key_free(code):
		return ""
	var other := action_for(code)
	if other == action:
		return ""
	if other != "":
		keys[other] = keys[action]
	keys[action] = code
	save()
	keys_changed.emit()
	return other


func reset_controls() -> void:
	keys = KEY_DEFAULTS.duplicate()
	look_speed = 1.0
	look_invert = false
	save()
	keys_changed.emit()


func set_look(speed: float, invert: bool) -> void:
	look_speed = clampf(speed, LOOK_MIN, LOOK_MAX)
	look_invert = invert
	save()


## What a key does ("" = nothing you can change).
func action_for(code: int) -> String:
	for k in keys:
		if keys[k] == code:
			return k
	return ""


func key_name(action: String) -> String:
	return OS.get_keycode_string(keys[action]).to_upper() if keys[action] != KEY_NONE else "?"


## Puts the player's own keys in a line of text: "Press {notes}" -> "Press N". {move} is the four walking keys.
## Always done where the words are shown, never before: in co-op the other guards have keys of their own.
func keyed(text: String) -> String:
	if not text.contains("{"):
		return text
	for k in keys:
		text = text.replace("{%s}" % k, key_name(k))
	var walk := PackedStringArray([key_name("forward"), key_name("left"), key_name("back"), key_name("right")])
	return text.replace("{move}", "".join(walk) if walk[0].length() + walk[1].length() + walk[2].length() + walk[3].length() == 4 else ", ".join(walk))


func set_fade(f: float) -> void:
	fade = clampf(f, 0.0, 1.0)
	apply()


func apply() -> void:
	var lin := 0.0 if muted else volume * fade
	# Square law so the slider feels even (half way is clearly quieter, not almost full).
	lin = lin * lin
	AudioServer.set_bus_volume_db(0, -80.0 if lin < 0.0001 else linear_to_db(lin) + MASTER_DB)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "muted", muted)
	for k in mix:
		cfg.set_value("audio", k, mix[k])
	for k in graphics:
		cfg.set_value("graphics", k, graphics[k])
	for k in keys:
		cfg.set_value("keys", k, keys[k])
	cfg.set_value("controls", "look_speed", look_speed)
	cfg.set_value("controls", "look_invert", look_invert)
	cfg.set_value("coop", "last_join_ip", last_join_ip)
	cfg.save(PATH)
