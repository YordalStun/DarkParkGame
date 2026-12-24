extends RefCounted
## Simlish-style speech: nobody's lines are voiced, so each subtitle line is turned into a burst of
## synthesised babble instead. One syllable per ~3 letters. A voice is a soft pulse (a throat, not a
## buzzer) through three resonances that glide from one vowel to the next, with a little breath in
## it, an optional hiss or pop in front, a pitch that drifts, pauses at commas and full stops, and a
## rising end on questions.
##
## Everybody has their own voice (VOICES), and it's the same one every time they speak, whatever the
## subtitle calls them. make() is slow enough to notice (about 0.1 s for a long line), so hud.gd runs
## it on a worker thread: nothing in here touches the scene tree.
##
## The police officer still speaks the way everybody used to (_first_style): it suits him better.

const RATE := 22050
## First three resonances of ten vowels, for a grown man's throat; "size" scales them.
const VOWELS := [
	Vector3(730, 1090, 2440), Vector3(270, 2290, 3010), Vector3(300, 870, 2240), Vector3(530, 1840, 2480),
	Vector3(660, 1720, 2410), Vector3(400, 1000, 2350), Vector3(570, 840, 2410), Vector3(440, 1020, 2240),
	Vector3(390, 1990, 2550), Vector3(490, 1350, 1690),
]
## pitch in Hz, size (higher = a smaller throat), speed, breath (0..1), swing (how much the pitch
## moves about: 0.1 is flat, 0.3 is lively), rough (0..1, a catch in the voice).
const VOICES := {
	"Dale": {"pitch": 103.0, "size": 0.95, "speed": 1.06, "breath": 0.1, "swing": 0.17, "rough": 0.35},
	"Margaret": {"pitch": 186.0, "size": 1.12, "speed": 0.86, "breath": 0.3, "swing": 0.12, "rough": 0.3},
	"Sister Okafor": {"pitch": 176.0, "size": 1.1, "speed": 1.08, "breath": 0.08, "swing": 0.2, "rough": 0.1},
	"Officer": {},   # (see _first_style)
	"Supervisor": {"pitch": 131.0, "size": 1.0, "speed": 1.14, "breath": 0.05, "swing": 0.13, "rough": 0.1},
	"Baxter": {"pitch": 118.0, "size": 0.98, "speed": 1.16, "breath": 0.28, "swing": 0.22, "rough": 0.25},
	"Michael": {"pitch": 96.0, "size": 0.91, "speed": 0.94, "breath": 0.1, "swing": 0.2, "rough": 0.1},
	"Kevin": {"pitch": 142.0, "size": 1.02, "speed": 1.2, "breath": 0.1, "swing": 0.26, "rough": 0.15},
	"Mick": {"pitch": 99.0, "size": 0.92, "speed": 0.96, "breath": 0.15, "swing": 0.24, "rough": 0.5},
	"Sandra": {"pitch": 204.0, "size": 1.14, "speed": 1.12, "breath": 0.1, "swing": 0.25, "rough": 0.05},
	"Dr Helen": {"pitch": 192.0, "size": 1.12, "speed": 1.18, "breath": 0.1, "swing": 0.14, "rough": 0.15},
	"Janet": {"pitch": 197.0, "size": 1.13, "speed": 0.98, "breath": 0.14, "swing": 0.18, "rough": 0.1},
	"Doris": {"pitch": 221.0, "size": 1.17, "speed": 0.9, "breath": 0.2, "swing": 0.3, "rough": 0.45},
	"Kessler": {"pitch": 61.0, "size": 0.82, "speed": 0.62, "breath": 0.95, "swing": 0.03, "rough": 0.0},
}
## Other names the same people go by in the subtitles.
const SAME := {"Woman": "Margaret", "Ward 7": "Sister Okafor", "Tom": "Baxter", "R.": "Kessler", "Roy": "Kessler",
	"Dr Helen Marsh": "Dr Helen", "Police": "Officer", "Kevin Platt": "Kevin", "Sandra Pike": "Sandra"}


## The voice for whoever the subtitle says is speaking. Strangers get one from their name.
static func voice(speaker: String) -> Dictionary:
	var who: String = SAME.get(speaker, speaker)
	if VOICES.has(who):
		return VOICES[who]
	var h := absi(hash(who))
	var k := float(h % 1000) / 1000.0
	return {"pitch": 98.0 + k * 100.0, "size": 0.93 + k * 0.2, "speed": 0.92 + float((h / 1000) % 100) / 100.0 * 0.24,
		"breath": 0.08 + float((h / 7) % 100) / 100.0 * 0.15, "swing": 0.12 + float((h / 13) % 100) / 100.0 * 0.12, "rough": 0.15}


static var _busy: Array = []   ## the voices being made right now (worker thread tasks)


## Makes it on a worker thread, and calls done(wav) with it.
static func ask(text: String, speaker: String, done: Callable) -> void:
	for id in _busy.duplicate():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)   # (lets go of it)
			_busy.erase(id)
	_busy.append(WorkerThreadPool.add_task(work.bind(text, speaker, done)))


## Before the game closes: a voice still being made when the engine shuts down would crash it.
static func finish() -> void:
	for id in _busy:
		WorkerThreadPool.wait_for_task_completion(id)
	_busy.clear()


## On a worker thread: make it, then hand it back to the main one (if whoever asked is still there).
static func work(text: String, speaker: String, done: Callable) -> void:
	var wav := make(text, speaker)
	(func(): if done.is_valid(): done.call(wav)).call_deferred()


static func make(text: String, speaker: String) -> AudioStreamWAV:
	if SAME.get(speaker, speaker) == "Officer":
		return _first_style(text, "Officer")
	var v := voice(speaker)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var question := text.strip_edges().ends_with("?")

	# 1. Plan the syllables and pauses.
	var segs: Array = []   # {pause} or {dur, f0a, f0b, vowel, cons, amp}
	var drift := 0.0
	var slow: float = 1.0 / float(v.speed)
	var words := text.split(" ", false)
	for wi in words.size():
		var w: String = words[wi]
		var core := w
		for p in [",", ".", "?", "!", "-", "'", "\"", "(", ")", ";", ":"]:
			core = core.replace(p, "")
		var n := maxi(1, int(ceil(core.length() / 3.0)))
		for si in n:
			drift = clampf(drift + rng.randf_range(-0.5, 0.5) * float(v.swing), -float(v.swing), float(v.swing))
			# (the pitch settles as a sentence goes on, like people do)
			var f: float = float(v.pitch) * (1.0 + drift + 0.06 * (1.0 - float(wi) / words.size()))
			segs.append({"dur": rng.randf_range(0.1, 0.17) * slow, "f0a": f * rng.randf_range(0.97, 1.08), "f0b": f * rng.randf_range(0.88, 1.03),
				"vowel": rng.randi() % VOWELS.size(), "cons": rng.randi() % 4, "amp": rng.randf_range(0.65, 1.0)})
		var last: String = w.substr(w.length() - 1)
		if last == "," or last == ";" or last == ":":
			segs.append({"pause": 0.16 * slow})
		elif last == "." or last == "!" or last == "?":
			segs.append({"pause": 0.3 * slow})
		else:
			segs.append({"pause": rng.randf_range(0.01, 0.045) * slow})
	if question and not segs.is_empty():
		for i in range(segs.size() - 1, -1, -1):
			if segs[i].has("dur"):
				segs[i].f0b = segs[i].f0a * 1.4
				break

	# 2. Render. Everything goes through one set of resonances, so words run into each other.
	var total := 0.05
	for s in segs:
		total += s.get("dur", s.get("pause", 0.0))
	var count := int(total * RATE) + 1
	var out := PackedFloat32Array()
	out.resize(count)
	var pos := 0
	var phase := 0.0
	var size: float = v.size
	var breath: float = v.breath
	var rough: float = v.rough
	var r1 := exp(-PI * 150.0 / RATE)
	var r2 := exp(-PI * 160.0 / RATE)
	var r3 := exp(-PI * 190.0 / RATE)
	var y1a := 0.0
	var y1b := 0.0
	var y2a := 0.0
	var y2b := 0.0
	var y3a := 0.0
	var y3b := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var a3 := 0.0
	var cur: Vector3 = VOWELS[9] * size
	var prev_n := 0.0
	var jitter := 0.0
	var was := 0.0
	var tail := 0
	for s in segs:
		var is_pause: bool = s.has("pause")
		var len_s := int((s.pause if is_pause else s.dur) * RATE)
		var want: Vector3 = cur if is_pause else (VOWELS[s.vowel] as Vector3) * size * rng.randf_range(0.96, 1.04)
		var from := cur
		var cons: int = 0 if is_pause else s.cons
		var cons_len := 0
		if cons == 1:
			cons_len = int(0.055 * RATE)   # a hiss
		elif cons == 2:
			cons_len = int(0.02 * RATE)    # a pop
		var amp: float = 0.0 if is_pause else s.amp
		for i in len_s:
			var t := float(i) / len_s
			if i % 32 == 0:   # the resonances move a bit at a time
				var k := smoothstep(0.0, 0.45, t)
				cur = from.lerp(want, k)
				a1 = 2.0 * r1 * cos(TAU * cur.x / RATE)
				a2 = 2.0 * r2 * cos(TAU * cur.y / RATE)
				a3 = 2.0 * r3 * cos(TAU * minf(cur.z, 4500.0) / RATE)
				jitter = rng.randf_range(-1.0, 1.0) * (0.008 + rough * 0.03)
			var src := 0.0
			var env := 0.0
			if is_pause:
				tail += 1
				if tail > 1100:   # (the resonances have rung out by now)
					break
			else:
				tail = 0
				env = minf(1.0, t * 9.0) * minf(1.0, (1.0 - t) * 5.0) * amp
				phase += lerpf(s.f0a, s.f0b, t) * (1.0 + jitter) / RATE
				phase -= floorf(phase)
				# The throat: opens slowly, shuts quicker, then rests (no hard edge, so no buzz).
				var open := 0.0
				if phase < 0.4:
					open = 0.5 - 0.5 * cos(PI * phase / 0.4)
				elif phase < 0.58:
					open = cos(PI * 0.5 * (phase - 0.4) / 0.18)
				var nz := rng.randf_range(-1.0, 1.0)
				# (What leaves the lips is how fast the air's changing, not how much of it there is.)
				src = (((open - 0.8 * was) * 1.6 - 0.1) * (1.0 - breath * 0.85) + nz * breath * 0.2) * env
				was = open
				if i < cons_len:
					var c := (nz - prev_n) * (1.0 - float(i) / cons_len) * amp
					out[pos + i] += c * (0.03 if cons == 1 else 0.06)
				prev_n = nz
			var o1 := (1.0 - r1) * src + a1 * y1a - r1 * r1 * y1b
			y1b = y1a
			y1a = o1
			var o2 := (1.0 - r2) * src + a2 * y2a - r2 * r2 * y2b
			y2b = y2a
			y2a = o2
			var o3 := (1.0 - r3) * src + a3 * y3a - r3 * r3 * y3b
			y3b = y3a
			y3a = o3
			out[pos + i] += o1 + 0.75 * o2 + 0.4 * o3
		pos += len_s

	# 3. Level, to 16-bit. By how loud it seems, not by its peak (ears make less of the low end, so a
	# deep voice would come out quiet and a high one would shout), with the tops rounded off.
	var power := 0.0      # (over the last tenth of a second or so)
	var loudest := 0.0
	var before := 0.0
	for x in out:
		var d := x - 0.9 * before
		before = x
		power += (d * d - power) * 0.0006
		loudest = maxf(loudest, power)
	var gain := 0.056 / sqrt(loudest + 1e-9) * minf(1.0, pow(100.0 / float(v.pitch), 0.7)) * (1.0 - 0.35 * breath)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(out[i] * gain * 1.4) * 0.7 * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav


const FIRST_RATE := 11025
const FIRST_VOWELS := [
	Vector2(730, 1090), Vector2(270, 2290), Vector2(300, 870), Vector2(530, 1840),
	Vector2(660, 1720), Vector2(400, 1000), Vector2(570, 840), Vector2(440, 1020),
]


## The first voices the game had: a sharper throat, two resonances that jump from vowel to vowel, and
## half the bandwidth, so it sounds like it's coming out of a cheap speaker.
static func _first_style(text: String, speaker: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var base := 100.0 + float(absi(hash(speaker)) % 1000) / 1000.0 * 115.0
	var question := text.strip_edges().ends_with("?")

	# 1. Plan the syllables and pauses.
	var segs: Array = []   # {pause} or {dur, f0a, f0b, vowel, cons, amp}
	var drift := 0.0
	var words := text.split(" ", false)
	for wi in words.size():
		var w: String = words[wi]
		var core := w
		for p in [",", ".", "?", "!", "-", "'", "\"", "(", ")", ";", ":"]:
			core = core.replace(p, "")
		var n := maxi(1, int(ceil(core.length() / 3.0)))
		for si in n:
			drift = clampf(drift + rng.randf_range(-0.1, 0.1), -0.25, 0.25)
			var f := base * (1.0 + drift)
			segs.append({"dur": rng.randf_range(0.1, 0.17), "f0a": f * rng.randf_range(0.95, 1.1), "f0b": f * rng.randf_range(0.85, 1.05),
				"vowel": rng.randi() % FIRST_VOWELS.size(), "cons": rng.randi() % 3, "amp": rng.randf_range(0.65, 1.0)})
		var last: String = w.substr(w.length() - 1)
		if last == "," or last == ";" or last == ":":
			segs.append({"pause": 0.16})
		elif last == "." or last == "!" or last == "?":
			segs.append({"pause": 0.3})
		else:
			segs.append({"pause": rng.randf_range(0.02, 0.06)})
	if question and not segs.is_empty():
		for i in range(segs.size() - 1, -1, -1):
			if segs[i].has("dur"):
				segs[i].f0b = segs[i].f0a * 1.45
				break

	# 2. Render.
	var total := 0.0
	for s in segs:
		total += s.get("dur", s.get("pause", 0.0))
	var count := int(total * FIRST_RATE) + 1
	var voiced := PackedFloat32Array()
	voiced.resize(count)
	var hiss := PackedFloat32Array()
	hiss.resize(count)
	var pos := 0
	var phase := 0.0
	var prev_n := 0.0
	for s in segs:
		if s.has("pause"):
			pos += int(s.pause * FIRST_RATE)
			continue
		var len_s := int(s.dur * FIRST_RATE)
		var vw: Vector2 = FIRST_VOWELS[s.vowel]
		var f1 := vw.x * rng.randf_range(0.95, 1.05)
		var f2 := vw.y * rng.randf_range(0.95, 1.05)
		var r1 := exp(-PI * 90.0 / FIRST_RATE)
		var r2 := exp(-PI * 140.0 / FIRST_RATE)
		var a1 := 2.0 * r1 * cos(TAU * f1 / FIRST_RATE)
		var a2 := 2.0 * r2 * cos(TAU * f2 / FIRST_RATE)
		var y1a := 0.0
		var y1b := 0.0
		var y2a := 0.0
		var y2b := 0.0
		var cons_len := int((0.05 if s.cons == 1 else 0.025) * FIRST_RATE) if s.cons > 0 else 0
		for i in len_s:
			var t := float(i) / len_s
			var env: float = minf(1.0, t * 9.0) * minf(1.0, (1.0 - t) * 5.0) * s.amp
			phase += lerpf(s.f0a, s.f0b, t) / FIRST_RATE
			phase -= floorf(phase)
			var src := phase * 2.0 - 1.0
			var o1 := (1.0 - r1) * src + a1 * y1a - r1 * r1 * y1b
			y1b = y1a
			y1a = o1
			var o2 := (1.0 - r2) * src + a2 * y2a - r2 * r2 * y2b
			y2b = y2a
			y2a = o2
			var idx := pos + i
			if idx >= count:
				break
			voiced[idx] = (o1 + 0.6 * o2) * env
			if i < cons_len:
				var nz := rng.randf_range(-1.0, 1.0)
				hiss[idx] = (nz - prev_n) * (1.0 - float(i) / cons_len) * (0.6 if s.cons == 1 else 1.0) * s.amp
				prev_n = nz
		pos += len_s

	# 3. Mix, normalise, to 16-bit.
	var peak := 0.0001
	for v in voiced:
		peak = maxf(peak, absf(v))
	var hpeak := 0.0001
	for v in hiss:
		hpeak = maxf(hpeak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var v := voiced[i] / peak * 0.55 + hiss[i] / hpeak * 0.2
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = FIRST_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
