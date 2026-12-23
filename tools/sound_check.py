#!/usr/bin/env python3
"""Listens to the game: records what really comes out of it while the bot plays, and measures it.

    python3 tools/sound_check.py                 # a storm with everything at once, on every kind of device
    python3 tools/sound_check.py --long          # ... and four nights in one sitting (about 6 minutes)

Fails if anything is close to clipping, if the sound dies, if it gets louder or rougher as the session goes
on, or if a sound piles up on itself. (A filter used to run away on devices of 32 kHz and less: a full-volume
shriek and then silence. Bluetooth headsets are those devices as soon as their microphone is on.)
Needs ffmpeg and numpy/scipy. Faster than real time: Godot's Movie Maker mode, no window."""
import os, re, shutil, subprocess, sys, tempfile
import numpy as np
from scipy import signal

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", "godot")
RATES = [48000, 44100, 32000, 24000, 16000, 8000]
fails = []


def record(args, seconds, rate, fps=25):
    """Runs the game and returns (samples, mono at the device's rate; what it printed)."""
    d = tempfile.mkdtemp()
    over = os.path.join(HERE, "override.cfg")
    if os.path.exists(over):
        sys.exit("there is an override.cfg already: move it away first")
    try:
        with open(over, "w") as f:
            f.write("[editor]\nmovie_writer/mix_rate=%d\n" % rate)
        p = subprocess.Popen([GODOT, "--headless", "--path", HERE, "--write-movie", d + "/a.avi", "--fixed-fps", str(fps),
                              "--quit-after", str(int(seconds * fps)), "--"] + args,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env={**os.environ, "HOME": d})
        out = p.communicate(timeout=3000)[0]
    finally:
        os.remove(over)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", d + "/a.avi", "-vn", "-f", "f32le", "-ac", "1", "-"],
                         capture_output=True).stdout
    shutil.rmtree(d)
    return np.frombuffer(raw, np.float32).astype(float), out


def db(v):
    return 20 * np.log10(np.asarray(v) + 1e-9)


def check(ok, what):
    print(("PASS " if ok else "FAIL ") + what)
    if not ok:
        fails.append(what)


def seconds_rms(x, sr):
    n = len(x) // sr
    return np.sqrt((x[:n * sr].reshape(n, sr) ** 2).mean(1))


def rough(x, sr):
    """How much the middle of the sound flutters 25-150 times a second: that's what grinding is."""
    y = np.abs(signal.sosfilt(signal.butter(2, [300, 3500], "band", fs=sr, output="sos"), x))
    return seconds_rms(signal.sosfilt(signal.butter(2, [25, 150], "band", fs=sr, output="sos"), y), sr)


def longest_silence(lv):
    """[(first second, how many seconds)] of everything below -70 dBFS."""
    out, at = [], None
    for i, v in enumerate([*lv, 0.0]):
        if v <= -70.0 and at is None:
            at = i
        elif v > -70.0 and at is not None:
            out.append((at, i - at))
            at = None
    return out


def measure(name, x, sr, out, skip=12, loads=0):
    """loads: how many times the next night is loaded in this. It's allowed to be silent for a moment twice a night:
    when it fades to black before the pay screen, and on the loading screen."""
    x = x[skip * sr:]
    lv = db(seconds_rms(x, sr))
    peak = float(db(np.abs(x).max()))
    med = float(np.median(lv))
    check(peak < -6.0, "%s: the loudest moment is %.1f dBFS (typically %.0f)" % (name, peak, med))
    dead = longest_silence(lv)
    check(len(dead) <= (2 * loads + 1 if loads else 0) and all(n <= 5 for _, n in dead), "%s: it never goes dead%s (quietest second %.0f dBFS, silences %s)" % (
        name, " except between nights" if loads else "", lv.min(), dead))
    ten = np.convolve(10 ** (lv / 10), np.ones(10) / 10, "valid")
    check(10 * np.log10(ten.max()) < med + 9.0, "%s: no ten seconds are more than 9 dB over the usual (%.1f)" % (name, 10 * np.log10(ten.max()) - med))
    piles = [m for m in re.findall(r'"([^"]+)": (\d+)', "\n".join(l for l in out.splitlines() if l.startswith("AUDIO"))) if int(m[1]) > 5]
    check(not piles, "%s: nothing piles up on itself %s" % (name, sorted(set(piles))))
    bad = [l for l in out.splitlines() if "SCRIPT ERROR" in l or "STUCK" in l]
    check(not bad, "%s: no errors %s" % (name, bad[:3]))


for r in RATES:
    x, out = record(["--night=3", "--audiotest", "--perflog=10"], 45, r)
    measure("booth, storm, %5.1f kHz" % (r / 1000), x, r, out)
    x, out = record(["--night=3", "--roam=out,2,2,0"], 30, r)
    measure("outside, %5.1f kHz" % (r / 1000), x, r, out)

# The car alarm on nights three and four goes on until somebody walks out to it: it has to be bearable.
# (It used to be 17 dB over everything else, for over a minute.)
x, out = record(["--night=3", "--alarmtest=1"], 45, 48000)
usual = float(np.median(db(seconds_rms(x[15 * 48000:], 48000))))
check(usual < -27.0, "a car alarm, heard from the booth: %.1f dBFS" % usual)

if "--long" in sys.argv:
    x, out = record(["--autoplay=perfect", "--night=1", "--nights=4", "--perflog=30"], 6000, 48000)
    played = out.count("BOT RESULT: PASS")
    check(played == 4, "%d nights in one sitting (%d minutes)" % (played, len(x) / 48000 / 60))
    measure("four nights", x, 48000, out, loads=3)
    n = len(x) // 48000 // 4
    lv, ro = seconds_rms(x, 48000), rough(x, 48000)
    a, b = db(np.median(lv[60:n])), db(np.median(lv[-n:-60]))
    check(b < a + 3.0, "the last night is no louder than the first (%.1f -> %.1f dBFS)" % (a, b))
    a, b = db(np.median(ro[60:n])), db(np.median(ro[-n:-60]))
    check(b < a + 3.0, "... and no rougher (%.1f -> %.1f)" % (a, b))

print("RESULT:", "PASS" if not fails else "FAIL (%d)" % len(fails))
sys.exit(1 if fails else 0)
