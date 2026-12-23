#!/usr/bin/env python3
"""
Builds the game's foley (everything that gets touched, opened, driven or walked on) and the far-off
night sounds into assets/audio/, from CC0 recordings. Fetch them first with tools/fetch_foley.sh.

    tools/fetch_foley.sh /tmp/foley_raw
    python3 tools/build_foley.py /tmp/foley_raw            # everything
    python3 tools/build_foley.py /tmp/foley_raw knock ...  # just these
    python3 tools/build_foley.py --list                    # the recording numbers it needs

Every one-shot is trimmed to its first moment (so it lands when it's asked for), levelled, and kept
under two ceilings: its peak, and its loudest eighth of a second. Nothing in here can jump out at anybody.
Requires: ffmpeg on PATH, numpy, scipy.
"""
import os
import re
import subprocess
import sys

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("FOLEY_OUT", os.path.join(ROOT, "assets", "audio"))
RAW = ""
rng = np.random.default_rng(1989)
_cache = {}
SOUNDS = {}


# ---------------------------------------------------------------- helpers
def sound(fn):
    SOUNDS[fn.__name__] = fn
    return fn


def rec(n, a=0.0, b=None):
    """Seconds a..b of BigSoundBank recording n, mono."""
    if n not in _cache:
        out = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(RAW, n + ".ogg"), "-ac", "1", "-ar", str(SR),
                              "-f", "f32le", "-"], capture_output=True, check=True).stdout
        _cache[n] = np.frombuffer(out, np.float32).astype(np.float64)
    x = _cache[n]
    return x[int(a * SR): len(x) if b is None else int(b * SR)].copy()


def db(v):
    return 10 ** (v / 20)


def filt(x, kind, f, order=2):
    return signal.sosfilt(signal.butter(order, f, kind, fs=SR, output="sos"), x)


def lp(x, f, order=2):
    return filt(x, "low", f, order)


def hp(x, f, order=2):
    return filt(x, "high", f, order)


def bp(x, a, b, order=2):
    return filt(x, "band", [a, b], order)


def fade(x, fin=0.002, fout=0.03):
    x = x.copy()
    a, b = min(len(x), int(fin * SR)), min(len(x), int(fout * SR))
    if a:
        x[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if b:
        x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return x


def norm(x, peak=-1.0):
    return x / (np.max(np.abs(x)) + 1e-9) * db(peak)


def pitch(x, k):
    """k > 1: higher and shorter (like speeding up a tape)."""
    n = int(len(x) / k)
    return np.interp(np.arange(n) * k, np.arange(len(x)), x)


def silence(sec):
    return np.zeros(int(sec * SR))


def mix(*parts, dur=None):
    """parts: (sound, start seconds, dB)"""
    end = max(int(at * SR) + len(x) for x, at, _ in parts)
    out = np.zeros(end if dur is None else int(dur * SR))
    for x, at, g in parts:
        i = int(at * SR)
        x = x[: max(0, len(out) - i)]
        out[i: i + len(x)] += x * db(g)
    return out


def trim(x, th=-42.0):
    """Cut to the first moment that is louder than th dB under the peak (minus 3 ms)."""
    on = np.nonzero(np.abs(x) > np.max(np.abs(x)) * db(th))[0]
    return x[max(0, on[0] - int(0.003 * SR)):]


def loop(x, f=1.0):
    """Seamless loop: the tail crossfaded into the head."""
    n, k = len(x), int(f * SR)
    t = np.linspace(0, np.pi / 2, k)
    y = x[: n - k].copy()
    y[:k] = x[:k] * np.sin(t) + x[n - k:] * np.cos(t)
    return y


def room(x, size=0.5, wet=0.3, dark=3000.0, pre=0.012):
    """A small made-up space round a dry recording."""
    n = int(size * 2.2 * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (size * SR / 3.0))
    ir = lp(ir, dark)
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(np.concatenate([silence(pre), x]), ir)
    y = np.zeros(len(w))
    y[: len(x)] += x
    return y + w * wet


def far(x, cut=1100.0, size=2.4, wet=0.9):
    """Streets away: the top gone, and the houses in between answering."""
    return room(lp(hp(x, 180), cut, 3), size, wet, cut, 0.05)


def loudest(x, ms=125):
    """The loudest eighth of a second, A-weighted (how loud it seems, not how big the numbers are)."""
    f = np.fft.rfftfreq(len(x), 1 / SR) ** 2
    a = 12194 ** 2 * f * f / ((f + 20.6 ** 2) * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)) * (f + 12194 ** 2)) * 1.2589
    y = np.fft.irfft(np.fft.rfft(x) * a, len(x))
    k = int(ms / 1000 * SR)
    if len(y) < k:
        y = np.pad(y, (0, k - len(y)))
    c = np.cumsum(np.concatenate([[0], y ** 2]))
    return 10 * np.log10(np.max(c[k:] - c[:-k]) / k + 1e-12)


def soften(x, ceiling):
    """Round the very top off (a click that is all spike sounds quiet but measures loud)."""
    c = db(ceiling)
    return np.tanh(x / c) * c


# How loud each one is in its file, in dB(A) (see loudest). The game sets the rest where it plays it.
LEVEL = {
    "barrier_button": -30, "barrier_up": -28, "barrier_down": -27, "window_open": -28, "window_close": -27,
    "chair_roll": -29, "light_switch": -31, "knock": -29, "door_open_close": -29, "shed_door": -28,
    "padlock_pick": -29, "pick_snap": -28, "crate_slide": -30, "item_take": -33, "item_drop": -32,
    "phone_ring": -22, "handset_up": -30, "handset_down": -29,
    "paper": -33, "clipboard": -33, "book_open": -31, "newspaper": -32, "pen_sign": -32, "id_card": -33,
    "type_key": -34, "type_bell": -28,
    "car_door": -29, "car_door_open": -31, "boot_open": -30, "boot_close": -29,
    "engine_petrol": -31, "engine_tired": -31, "engine_diesel": -31, "engine_van": -31, "engine_breath": -31,
    "engine_start": -28, "tyres_wet": -28, "road_car": -28, "van_arrive": -27, "car_alarm": -20, "car_horn": -21,
    "step_floor": -34, "step_wet": -33, "puddle_step": -27, "puddle_car": -23,
    "lamp_buzz": -29, "light_flicker": -28, "shop_bell": -27, "shop_till": -27, "mast_fix": -29, "police_radio": -31,
    "night_dog": -28, "night_owl": -28, "night_siren": -28, "night_bell": -26, "train_pass": -25,
    "dialup": -27, "hdd": -30, "heartbeat": -34,
}
PEAK = -6.5     # and nothing is ever above this


def save(name, x):
    x = x - np.mean(x)
    # A click that's all spike measures loud and sounds thin: round off whatever stands more than
    # 20 dB over the body of the sound.
    x = norm(x, 0)
    x = soften(x, min(-1.0, loudest(x) + 20.0))
    g = min(PEAK - 20 * np.log10(np.max(np.abs(x))), LEVEL[re.sub(r"_\d$", "", name)] - loudest(x))
    x = x * db(g)
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata", "-1",
                    "-fflags", "+bitexact", "-c:a", "libvorbis", "-q:a", "5", path], input=x.astype(np.float32).tobytes(), check=True)
    print("%-20s %5.2f s  peak %6.1f dB  loudest %6.1f dB(A)" % (name, len(x) / SR, 20 * np.log10(np.max(np.abs(x))), loudest(x)))


# ---------------------------------------------------------------- the gatehouse
@sound
def barrier_button():
    """The big push button (an old bakelite switch), and the relay it wakes up in the box outside."""
    down, up = trim(rec("0540", 3.02, 3.34)), trim(rec("0540", 4.62, 4.75))
    relay = bp(trim(rec("0052", 0.0, 0.3)), 300, 5000)
    x = mix((norm(down), 0, 0), (norm(up), 0.13, -9), (norm(fade(relay)), 0.2, -14))
    save("barrier_button", fade(x, 0.001, 0.08))


def _gate(start, run):
    """A gate motor running for `run` seconds: whirrs up, holds, and is cut off."""
    m = rec("1126", 2.2, 2.2 + run + 0.8)
    # Winding up and down: the pitch as well as the level.
    n = int(run * SR)
    t = np.linspace(0, run, n)
    speed = np.clip(np.minimum(t / 0.35, (run - t) / 0.3), 0, 1) ** 0.7 * 0.5 + 0.55
    pos = np.cumsum(speed)
    y = np.interp(pos, np.arange(len(m)), m)
    amp = np.clip(np.minimum(t / 0.15, (run - t) / 0.12), 0, 1)
    hum = np.sin(2 * np.pi * 100 * t) * 0.35 + np.sin(2 * np.pi * 200 * t) * 0.18
    y = norm(hp(y, 90)) * 0.55 + hum * 0.16
    return y * amp


@sound
def barrier_up():
    """2.5 s, like the arm: contactor, motor, the arm rattling on its pivot, the stop at the top."""
    m = _gate(0, 2.5)
    clunk = norm(lp(trim(rec("2360", 0.2, 1.1)), 1500))
    relay = norm(trim(rec("0540", 12.53, 12.72)))
    rattle = norm(bp(rec("2355", 0.3, 2.2), 200, 3500))
    x = mix((relay, 0, -7), (m, 0.03, -3), (fade(rattle, 0.4, 0.8), 0.25, -21), (fade(pitch(clunk, 1.5), 0.001, 0.35), 2.42, -9), (relay, 2.56, -16))
    save("barrier_up", fade(x, 0.001, 0.25))


@sound
def barrier_down():
    """The same coming down, and the arm dropping onto its rest post."""
    m = _gate(0, 2.45)
    post = trim(rec("2360", 0.2, 1.7))
    thud = norm(lp(post, 900) + 0.25 * bp(post, 900, 4000))
    relay = norm(trim(rec("0540", 12.53, 12.72)))
    x = mix((relay, 0, -7), (pitch(m, 1.03), 0.03, -4), (fade(thud, 0.001, 0.9), 2.36, -3), (fade(pitch(thud, 1.25), 0.001, 0.3), 2.52, -12), (relay, 2.6, -17))
    save("barrier_down", fade(x, 0.001, 0.4))


@sound
def window_open():
    """The aluminium side window: the catch, then the pane along its gritty runner."""
    catch = norm(trim(rec("0036", 0.05, 0.3)))
    s = hp(rec("0336", 0.9, 1.65), 140)
    n = len(s)
    s *= np.sin(np.linspace(0.12, np.pi * 0.93, n)) ** 0.8
    stop = norm(trim(rec("1510", 1.6, 1.95)))
    save("window_open", fade(mix((catch, 0, -8), (norm(s), 0.06, -4), (hp(fade(stop, 0.002, 0.15), 250), 0.68, -9))))


@sound
def window_close():
    s = hp(rec("0336", 3.0, 3.62), 140)
    n = len(s)
    s *= np.linspace(0.35, 1.0, n) * np.minimum(1, np.linspace(6, 0.1, n))
    shut = trim(rec("0039", 3.38, 3.7))
    catch = norm(trim(rec("0036", 2.27, 2.5)))
    save("window_close", fade(mix((norm(s), 0, -5), (norm(hp(shut, 90)), 0.55, -2), (catch, 0.74, -9))))


@sound
def chair_roll():
    """An office chair on lino: five hard little wheels, and the gas spring's opinion."""
    r = bp(rec("1287", 8.3, 9.5), 220, 2600)
    n = len(r)
    r *= np.sin(np.linspace(0.05, np.pi, n)) ** 0.7
    creak = norm(bp(rec("0858", 7.05, 7.6), 400, 4000))
    save("chair_roll", fade(mix((norm(pitch(r, 1.25)), 0.05, -2), (creak, 0.0, -19))))


@sound
def light_switch():
    save("light_switch", fade(room(trim(rec("0540", 9.44, 9.62)), 0.12, 0.12)))


@sound
def knock():
    """Three knuckles on the side window."""
    a, b, c = (trim(rec("0320", *s)) for s in ((0.13, 0.33), (0.59, 0.79), (1.07, 1.36)))
    x = mix((norm(a), 0, -2), (norm(b), 0.19, -1), (norm(c), 0.4, 0))
    save("knock", fade(room(hp(x, 80), 0.15, 0.14), 0.001, 0.15))


def _door(latch, creak, bang, dur=3.2):
    return mix((latch, 0, -5), (creak, 0.12, -9), (bang, 2.2, 0), dur=dur)


@sound
def door_open_close():
    """The hut door, timed to its swing: latch, hinges (1.2 s), then it bangs to at 2.2 s."""
    latch = norm(trim(rec("0377", 2.24, 2.95)))
    creak = norm(lp(pitch(rec("1703", 1.55, 3.4), 1.5), 3800))
    air = lp(rng.standard_normal(int(1.9 * SR)), 1400) * np.sin(np.linspace(0, np.pi, int(1.9 * SR))) ** 2
    bang = norm(trim(rec("0224", 9.52, 10.4)))
    x = _door(latch, fade(creak, 0.05, 0.3), fade(bang, 0.001, 0.25))
    x[int(0.2 * SR):int(0.2 * SR) + len(air)] += norm(air) * db(-27)
    save("door_open_close", fade(x, 0.001, 0.3))


@sound
def shed_door():
    """The old hut: a barn door nobody oils, and a hasp."""
    creak = norm(rec("0539", 13.1, 13.95))
    hasp = norm(hp(trim(rec("1540", 0.6, 1.1)), 200))
    knock = norm(lp(trim(rec("1540", 1.25, 1.95)), 2500))
    save("shed_door", fade(room(mix((hasp, 0, -9), (fade(creak, 0.03, 0.2), 0.22, -6), (knock, 0.95, -3)), 0.4, 0.2)))


@sound
def padlock_pick():
    """Raking a padlock: scratch, scratch, scratch... and it gives."""
    a = hp(rec("0378", 5.95, 6.75), 500)
    b = hp(rec("2425", 1.05, 1.6), 700)
    give = norm(trim(rec("0378", 6.62, 7.1)))
    save("padlock_pick", fade(mix((norm(a), 0, -8), (norm(fade(b, 0.02, 0.1)), 0.75, -9), (give, 1.35, -1))))


@sound
def pick_snap():
    """Cheap thing. It snaps."""
    a = hp(rec("2425", 1.05, 1.6), 700)
    snap = norm(trim(rec("0321", 0.0, 0.3)))
    ping = signal.lfilter([1], [1, -2 * 0.9992 * np.cos(2 * np.pi * 3100 / SR), 0.9992 ** 2], np.r_[1.0, np.zeros(int(0.25 * SR))])
    drop = norm(trim(rec("0339", 0.06, 0.7)))
    save("pick_snap", fade(mix((norm(fade(a, 0.01, 0.05)), 0, -8), (snap, 0.52, 0), (norm(ping), 0.52, -20), (drop, 0.8, -12))))


@sound
def crate_slide():
    """The storage crate going under the desk (or coming out)."""
    s = rec("0666", 20.68, 20.94), rec("0666", 14.42, 15.24)
    d = norm(lp(s[1], 3500))
    thump = norm(lp(trim(rec("0576", 4.2, 4.5)), 900))
    save("crate_slide", fade(mix((fade(d, 0.06, 0.2), 0, -3), (thump, 0.74, -7))))


@sound
def item_take():
    """Something lifted out of a boot: a rustle and a bit of weight."""
    r = norm(hp(rec("1433", 2.35, 2.8), 250))
    t = norm(lp(trim(rec("0576", 0.9, 1.2)), 1200))
    save("item_take", fade(mix((fade(r, 0.02, 0.2), 0, -5), (t, 0.1, -8))))


@sound
def item_drop():
    """...and put down in the crate."""
    r = norm(hp(rec("1433", 5.4, 5.7), 250))
    t = norm(lp(trim(rec("0576", 4.2, 4.55)), 2200))
    save("item_drop", fade(mix((t, 0, -2), (fade(r, 0.01, 0.15), 0.05, -12))))


# ---------------------------------------------------------------- the phone
@sound
def phone_ring():
    """A real bell telephone, rung the British way: ring-ring... ring-ring... (a 3 s loop)."""
    raw = rec("3302", 0.16, 4.2)
    body, tail = raw[: int(0.4 * SR)], raw[int(1.27 * SR):]
    ring = np.concatenate([body, silence(1.9)])
    # The bells ring on after the hammer stops, but the case damps them a good deal quicker than the recording's.
    k = int(0.02 * SR)
    t = tail[: len(ring) - len(body) + k] * np.exp(-np.arange(len(ring) - len(body) + k) / (0.34 * SR))
    edge = np.linspace(0, 1, k)
    ring[len(body) - k: len(body)] *= 1 - edge
    t[:k] *= edge
    ring[len(body) - k:] += t[: len(ring) - len(body) + k]
    ring = fade(ring, 0.004, 0.2)
    x = mix((ring, 0, 0), (ring, 0.6, 0), dur=3.0)
    # The steel-on-brass edge comes off: it's a small room and it's three in the morning.
    x = lp(hp(x, 250), 5200)
    save("phone_ring", fade(x, 0.002, 0.05))


@sound
def handset_up():
    a = norm(trim(rec("3350", 0.05, 0.6)))
    cord = norm(hp(rec("0785", 5.43, 5.64), 700))
    save("handset_up", fade(mix((a, 0, 0), (fade(cord), 0.16, -22))))


@sound
def handset_down():
    save("handset_down", fade(norm(trim(rec("3354", 0.03, 0.75))), 0.001, 0.2))


# ---------------------------------------------------------------- paper
@sound
def paper():
    """A sheet picked up off the desk."""
    save("paper", fade(hp(rec("0785", 8.2, 8.62), 180), 0.02, 0.12))


@sound
def clipboard():
    """The vehicle log: the board, and the top sheet."""
    board = norm(lp(trim(rec("1500", 0.92, 1.2)), 3000))
    page = norm(hp(rec("0785", 13.55, 14.05), 200))
    save("clipboard", fade(mix((board, 0, -5), (fade(page, 0.02, 0.15), 0.06, -4))))


@sound
def book_open():
    """The booth logbook: cover, then a page."""
    page = norm(rec("0362", 0.2, 1.3))
    cover = norm(lp(trim(rec("2216", 0.28, 0.6)), 1800))
    save("book_open", fade(mix((cover, 0, -4), (fade(page, 0.03, 0.25), 0.12, -4))))


@sound
def newspaper():
    save("newspaper", fade(hp(rec("1250", 0.15, 1.25), 150), 0.03, 0.3))


@sound
def pen_sign():
    """Signing out."""
    save("pen_sign", fade(hp(rec("3236", 0.82, 1.98), 200), 0.01, 0.1))


@sound
def id_card():
    """A laminated card on the window sill."""
    tap = trim(rec("2191"))
    slide = hp(rec("0785", 26.95, 27.2), 1200)
    save("id_card", fade(mix((norm(slide), 0, -9), (norm(hp(tap, 500)), 0.12, -3), (norm(hp(tap, 700)), 0.17, -13), (silence(0.3), 0, 0))))


@sound
def type_key():
    save("type_key", fade(trim(rec("2842", 0.1, 0.45)), 0.001, 0.1))


@sound
def type_bell():
    save("type_bell", fade(lp(trim(rec("2844", 0.03, 2.3)), 7000), 0.001, 0.8))


# ---------------------------------------------------------------- cars
@sound
def heartbeat():
    """Your own, in your ears: two soft thumps, felt more than heard. (Made up, not recorded.)"""
    def thump(f, dur, k):
        t = np.arange(int(dur * SR)) / SR
        sweep = f * (1.0 + 0.7 * np.exp(-t * 45))
        ph = 2 * np.pi * np.cumsum(sweep) / SR
        # The low part for headphones, and enough an octave or two up that a laptop can say it.
        x = np.sin(ph) + 0.55 * np.sin(2 * ph + 0.4) + 0.28 * np.sin(3 * ph + 1.1)
        x *= (1 - np.exp(-t * 260)) * np.exp(-t * 24)
        return (x + lp(rng.standard_normal(len(t)), 240, 2) * np.exp(-t * 55) * 0.25) * k
    x = mix((thump(56, 0.3, 1.0), 0.0, 0), (thump(66, 0.24, 1.0), 0.19, -4))
    save("heartbeat", fade(lp(x, 420, 2), 0.004, 0.08))


@sound
def car_door():
    """Three cars, three doors, heard from the gatehouse."""
    for i, (n, a, b) in enumerate((("0971", 4.36, 4.95), ("1276", 2.94, 3.55), ("1526", 3.28, 3.8))):
        x = trim(rec(n, a, b), -30)
        save("car_door_%d" % (i + 1), fade(room(norm(x), 0.35, 0.16, 1800), 0.001, 0.25))


@sound
def car_door_open():
    save("car_door_open", fade(room(norm(trim(rec("1276", 0.29, 1.3))), 0.3, 0.12, 1800), 0.001, 0.2))


@sound
def boot_open():
    """The lock, the lid letting go, the struts."""
    x = trim(rec("1525", 0.32, 1.9))
    save("boot_open", fade(room(norm(soften(norm(x), -9)), 0.3, 0.12, 1800), 0.001, 0.5))


@sound
def boot_close():
    x = trim(rec("1525", 7.95, 8.55), -28)
    save("boot_close", fade(room(norm(x), 0.35, 0.16, 1800), 0.001, 0.25))


def level(x, hz, k=1.0):
    """Even out swings slower than hz (k = how much of them)."""
    e = np.sqrt(signal.sosfiltfilt(signal.butter(1, hz, "low", fs=SR, output="sos"), x ** 2).clip(1e-9))
    return x * (np.mean(e) / e) ** k


def _idle(n, a, b, cut, name, k=1.0):
    # (a second either side, thrown away again: that's where the filters are still settling)
    x = lp(hp(pitch(rec(n, a - 1.0, b + 1.0), k), 38), cut)
    # Real idles wander: keep that, but level the big swings so a loop never pumps.
    x = level(x, 0.7, 0.6)[SR: -SR]
    save(name, loop(x, 1.5))


@sound
def engine_petrol():
    """A small petrol engine ticking over: most of the regulars."""
    _idle("0966", 12.0, 22.0, 3500, "engine_petrol")


@sound
def engine_tired():
    """An older one that didn't want to start and isn't sure about staying on."""
    _idle("0872", 30.0, 41.0, 3000, "engine_tired", 0.94)


@sound
def engine_diesel():
    _idle("0967", 14.0, 24.0, 3200, "engine_diesel")


@sound
def engine_van():
    _idle("1145", 8.0, 18.0, 3000, "engine_van", 0.96)


@sound
def engine_breath():
    """TKM 117. "It doesn't have an engine, it has a breath." Two breaths, very slow, over a hum that
    isn't quite a motor (a loop)."""
    b = pitch(rec("2195", 30.2, 36.6), 0.62)
    b = lp(hp(b, 70), 900, 3)
    n = len(b)
    t = np.arange(n) / SR
    hum = np.sin(2 * np.pi * 47 * t) * 0.6 + np.sin(2 * np.pi * 47.4 * t) * 0.6 + np.sin(2 * np.pi * 94.3 * t) * 0.2
    x = norm(b) + hum * 0.16
    save("engine_breath", loop(x, 1.2))


@sound
def engine_start():
    x = rec("0966", 2.55, 5.3)
    x = lp(hp(x, 45), 5000)
    x = soften(norm(x), -8)
    save("engine_start", fade(x, 0.01, 1.1))


@sound
def tyres_wet():
    """Tyres on a wet road (a loop; it comes up with the speed)."""
    x = level(bp(rec("0574", 4.7, 8.6), 260, 7000), 2.0)[SR // 2: -SR // 5]
    save("tyres_wet", loop(x, 0.8))


@sound
def road_car():
    """A car going by on the main road: the engine under the hiss (a loop, for the Doppler)."""
    hiss = norm(level(bp(rec("0574", 4.7, 8.6), 200, 5500), 2.0)[SR // 2: -SR // 5])
    eng = norm(bp(rec("1286", 33.0, 34.0 + len(hiss) / SR), 55, 700)[SR:])
    save("road_car", loop(hiss * 0.7 + eng[: len(hiss)] * 0.8, 0.8))


@sound
def van_arrive():
    """The area supervisor: a van pulls up round the back, stops, and he gets out."""
    eng = lp(hp(rec("1145", 4.0, 8.2), 45), 2200)
    n = len(eng)
    t = np.linspace(0, 1, n)
    eng = np.interp(np.cumsum(np.interp(t, [0, 0.5, 0.75, 1], [1.25, 1.12, 1.0, 1.0])), np.arange(n * 2), np.concatenate([eng, eng]))
    eng *= np.interp(t, [0, 0.55, 0.9, 1], [0.12, 0.7, 0.8, 0.8])
    off = lp(hp(rec("1145", 34.0, 35.2), 45), 2200)
    off = off / (np.max(np.abs(off)) + 1e-9) * np.max(np.abs(eng[-SR:]))
    grit = norm(bp(rec("1287", 8.0, 10.2), 300, 3500))
    grit *= np.sin(np.linspace(0, np.pi, len(grit)))
    door = norm(trim(rec("1276", 6.83, 7.5), -30))
    x = mix((norm(eng), 0, -4), (grit, 1.4, -17), (fade(norm(off), 0.02, 0.8), n / SR - 0.05, -5), (door, 6.2, 0))
    save("van_arrive", fade(room(x, 0.4, 0.15, 1500), 0.2, 0.4))


@sound
def car_alarm():
    """The alarm's four parts (6.9 s, a loop; night_events.gd flashes the car's lights in time with it):
    0.0 four rising whoops, 2.0 a warble, 3.8 a wail, 5.0 the horn: five honks. The siren is a cheap one
    in a tin box under the wing, the horn is a real horn."""
    n = int(5.0 * SR)
    t = np.arange(n) / SR
    f = np.where(t < 2.0, 620 + 780 * ((t % 0.5) / 0.5) ** 1.3,
        np.where(t < 3.8, np.where(((t - 2.0) % 0.36) < 0.18, 1150, 880), 1020 - 260 * np.cos(2 * np.pi * (t - 3.8) / 0.6)))
    f = signal.sosfiltfilt(signal.butter(1, 60, "low", fs=SR, output="sos"), f)
    ph = 2 * np.pi * np.cumsum(f) / SR
    siren = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.22 * np.sin(3 * ph) + 0.1 * np.sin(5 * ph)
    gap = np.where(t < 2.0, np.clip((0.5 - t % 0.5) / 0.03, 0, 1), 1.0)
    siren = bp(siren * gap, 500, 2800)
    h = level(bp(rec("0258", 0.15, 1.35), 180, 3000), 5.0)
    k = int(0.22 * SR)
    honks = [(fade(norm(h[int(0.25 * SR): int(0.25 * SR) + k]), 0.008, 0.03), 5.0 + 0.38 * i, -1) for i in range(5)]
    x = room(mix((fade(norm(siren), 0.01, 0.04), 0, -3), *honks, dur=6.9), 0.3, 0.12, 1800)
    # The echo of the last honk runs over the join.
    k = int(6.9 * SR)
    y = x[:k].copy()
    y[: len(x) - k] += x[k:]
    save("car_alarm", y)


@sound
def car_horn():
    """Somebody's stood in the road (the same horn as the alarm's). 1: a tap, 2: two taps, 3: leaning on it."""
    h = level(bp(rec("0258", 0.15, 1.35), 180, 3000), 5.0)

    def honk(sec):
        k = int(sec * SR)
        return fade(norm(h[int(0.25 * SR): int(0.25 * SR) + k]), 0.008, 0.04)
    save("car_horn_1", room(mix((honk(0.16), 0, -2), dur=0.5), 0.3, 0.12, 1800))
    save("car_horn_2", room(mix((honk(0.13), 0, -2), (honk(0.24), 0.24, -1), dur=0.8), 0.3, 0.12, 1800))
    save("car_horn_3", room(mix((honk(0.92), 0, -1), dur=1.3), 0.3, 0.12, 1800))


# ---------------------------------------------------------------- feet
def _steps(name, src, spots, make):
    for i, (a, b) in enumerate(spots):
        save("%s_%d" % (name, i + 1), make(rec(src, a, b), i))


@sound
def step_floor():
    """Boots on the hut's lino."""
    def make(x, _i):
        x = trim(lp(hp(x, 70), 4200), -24)[: int(0.24 * SR)]
        return fade(room(norm(x), 0.14, 0.12), 0.001, 0.08)
    _steps("step_floor", "1318", ((3.15, 3.5), (4.92, 5.3), (6.84, 7.2), (9.22, 9.6)), make)


@sound
def step_wet():
    """The same boots on wet tarmac: the step, and the water it lifts."""
    drops = ((12.28, 12.6), (0.82, 1.17), (9.0, 9.3), (7.14, 7.44))
    def make(x, i):
        x = norm(trim(hp(x, 90), -24)[: int(0.26 * SR)])
        w = norm(hp(rec("1290", *drops[i]), 1200))
        sq = norm(hp(rec("0495", *((0.55, 0.85), (1.5, 1.8), (2.5, 2.8), (3.4, 3.7))[i]), 900))
        return fade(mix((x, 0, 0), (fade(sq, 0.005, 0.15), 0.01, -10), (fade(w, 0.002, 0.15), 0.04, -15)), 0.001, 0.12)
    _steps("step_wet", "0514", ((0.42, 0.75), (1.12, 1.45), (2.16, 2.5), (6.81, 7.1)), make)


@sound
def puddle_step():
    """Straight into one."""
    for i, (n, a, b) in enumerate((("1534", 0.0, 0.6), ("1531", 0.02, 0.7), ("1530", 0.1, 0.8))):
        x = hp(trim(rec(n, a, b), -30), 160)
        save("puddle_step_%d" % (i + 1), fade(lp(x, 6500), 0.001, 0.3))


@sound
def puddle_car():
    """A wheel through standing water."""
    x = bp(rec("0574", 6.6, 7.9), 300, 6500)
    n = len(x)
    x = norm(x * np.interp(np.arange(n) / n, [0, 0.08, 0.3, 1], [0, 1, 0.75, 0]) ** 1.3)
    s = norm(hp(rec("1533", 0.0, 0.9), 250))
    save("puddle_car", fade(mix((x, 0, -2), (fade(s, 0.01, 0.4), 0.05, -7))))


# ---------------------------------------------------------------- the lot
@sound
def lamp_buzz():
    """The sodium lamp's ballast: 100 Hz and its harmonics, with the odd crackle (a loop)."""
    x = bp(rec("2119", 0.2, 9.6), 90, 6500)
    save("lamp_buzz", loop(x, 1.0))


@sound
def light_flicker():
    """A tube missing a beat."""
    a, b = trim(rec("2146", 0.05, 0.36)), trim(rec("2146", 0.34, 0.65))
    c = trim(rec("2143", 0.05, 0.3))
    save("light_flicker", fade(lp(mix((norm(a), 0, -3), (norm(c), 0.13, -8), (norm(b), 0.31, -2)), 7000)))


@sound
def shop_bell():
    """The bell on the Nite Stop's door."""
    save("shop_bell", fade(lp(rec("0292", 0.0, 2.6), 8500), 0.003, 1.2))


@sound
def shop_till():
    """Coins on the counter, and thank you."""
    c = hp(rec("0193", 1.96, 2.95), 500)
    b = trim(rec("2531", 0.1, 1.8))
    save("shop_till", fade(mix((norm(soften(norm(c), -10)), 0, -7), (norm(lp(b, 6500)), 0.85, -9)), 0.002, 0.9))


@sound
def mast_fix():
    """Up the mast with a ratchet and a CB aerial."""
    r = norm(rec("0795", 6.88, 9.15))
    s = norm(rec("0795", 9.4, 10.2))
    clunk = norm(lp(trim(rec("1540", 1.25, 1.95)), 3000))
    save("mast_fix", fade(mix((clunk, 0, -4), (r, 0.5, -3), (s, 2.95, -4), (clunk, 3.8, -5))))


@sound
def police_radio():
    """The officer's radio breaking squelch."""
    x = rec("0591", 11.3, 11.5), rec("0591", 12.15, 12.75), rec("0591", 19.55, 19.72)
    y = np.concatenate([fade(v, 0.002, 0.01) for v in x])
    save("police_radio", fade(bp(y, 350, 3400), 0.002, 0.03))


# ---------------------------------------------------------------- far away
@sound
def night_dog():
    save("night_dog_1", fade(far(rec("2353", 0.0, 3.4), 1400, 1.6, 0.35), 0.02, 1.5))
    save("night_dog_2", fade(far(rec("0868", 3.9, 6.4), 1200, 1.8, 0.4), 0.02, 1.5))


@sound
def night_owl():
    save("night_owl", fade(far(np.concatenate([rec("1763", 0.1, 1.1), silence(2.6), rec("1763", 5.1, 6.7)]), 1600, 1.8, 0.4), 0.02, 1.5))


@sound
def night_siren():
    """Two-tone horns going past the end of some other road."""
    save("night_siren", fade(far(rec("2029", 1.0, 17.5), 1000, 2.4, 0.5), 1.0, 3.0))


@sound
def night_bell():
    """St Something's, across the canal: one stroke (the game counts the hour)."""
    x = rec("0135", 10.0, 12.0)
    k = int(0.004 * SR)
    x[k:] *= np.exp(-np.arange(len(x) - k) / (1.1 * SR))
    save("night_bell", fade(far(np.concatenate([x, silence(1.5)]), 1500, 2.6, 0.35), 0.004, 2.0))


@sound
def train_pass():
    """The late train over the viaduct."""
    x = rec("3416", 6.0, 24.0)
    n = len(x)
    x = lp(hp(x, 45), 2600) * np.interp(np.arange(n) / n, [0, 0.25, 0.75, 1], [0.05, 1, 1, 0.03])
    save("train_pass", fade(room(x, 1.8, 0.3, 1200), 1.0, 2.0))


# ---------------------------------------------------------------- the PC
@sound
def dialup():
    """A real modem: dial tone, the number, then the handshake, cut down to the 10 s the game shows."""
    a = rec("0156", 0.05, 3.6)
    b = rec("0156", 9.1, 11.45)
    c = rec("0156", 17.1, 21.2)
    def join(p, q, f=0.03):
        k = int(f * SR)
        r = np.linspace(0, 1, k)
        return np.concatenate([p[:-k], p[-k:] * (1 - r) + q[:k] * r, q[k:]])
    x = join(join(a, b), c)
    x = bp(x, 300, 3200)
    e = np.sqrt(signal.sosfiltfilt(signal.butter(1, 3.0, "low", fs=SR, output="sos"), x ** 2).clip(1e-9))
    x = x * (np.mean(e) / np.maximum(e, np.mean(e) * 0.2)) ** 0.5
    save("dialup", fade(x, 0.01, 0.25))


@sound
def hdd():
    """The old hard disk thinking: a seek is a tick with a little thump of the case behind it."""
    x = silence(1.8)
    at = 0.03
    while at < 1.65:
        for _ in range(rng.integers(2, 9)):
            n = int(0.03 * SR)
            t = np.arange(n) / SR
            f = rng.uniform(1300, 2300)
            tick = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.0035) + rng.standard_normal(n) * np.exp(-t / 0.0012) * 0.5
            tick += np.sin(2 * np.pi * rng.uniform(150, 190) * t) * np.exp(-t / 0.009) * 0.7
            i = int(at * SR)
            if i + n < len(x):
                x[i: i + n] += tick * rng.uniform(0.45, 1.0)
            at += rng.uniform(0.018, 0.045)
        at += rng.uniform(0.06, 0.28)
    save("hdd", fade(lp(hp(x, 90), 6000)))


# ----------------------------------------------------------------
def main():
    global RAW
    if "--list" in sys.argv:
        src = open(os.path.abspath(__file__), encoding="utf8").read()
        print(" ".join(sorted(set(re.findall(r'"(\d{4})"', src)))))
        return
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    RAW = sys.argv[1]
    names = sys.argv[2:] or list(SOUNDS)
    os.makedirs(OUT, exist_ok=True)
    for n in names:
        SOUNDS[n]()


if __name__ == "__main__":
    main()
