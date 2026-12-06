"""Makes the journal's sound effects (pocket notebook): python3 tools/gen_journal_sfx.py
Writes assets/audio/journal_*.ogg (via ffmpeg). All synthesised, no samples."""
import numpy as np, wave, subprocess, os

SR = 44100
rng = np.random.default_rng(7)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")


def band(x, lo, hi):
    """Band-pass by FFT mask (soft edges)."""
    n = len(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    X = np.fft.rfft(x)
    m = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) * 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(X * m, n)


def env(n, a, d, shape=2.0):
    t = np.arange(n) / SR
    e = np.minimum(t / max(a, 1e-4), 1.0) * np.exp(-np.maximum(t - a, 0) / max(d, 1e-4))
    return e ** (shape / 2)


def place(buf, s, at):
    i = int(at * SR)
    j = min(len(buf), i + len(s))
    buf[i:j] += s[: j - i]


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def crinkle(sec, rate=260, lo=2500, hi=11000, amp=1.0):
    """Paper crackle: sparse little clicks through a bright band."""
    n = int(sec * SR)
    x = np.zeros(n)
    k = rng.poisson(rate * sec)
    for p in rng.integers(0, n, k):
        L = rng.integers(20, 120)
        c = rng.standard_normal(L) * np.exp(-np.arange(L) / (L / 4)) * rng.uniform(0.2, 1.0)
        x[p:p + L] += c[: n - p]
    return band(x, lo, hi) * amp


def page(sec=0.32, bright=1.0, pitch=1.0):
    """One page turning: a swish (rising then falling air) with crinkle and a soft slap at the end."""
    n = int(sec * SR)
    t = np.linspace(0, 1, n)
    sw = band(noise(sec), 700 * pitch, 7000 * pitch * bright)
    shape = np.sin(np.pi * t ** 0.7) ** 1.6
    x = sw * shape * 0.55
    x += crinkle(sec, 180, 3000, 12000, 0.35) * shape
    slap = band(noise(0.05), 300, 4000) * env(int(0.05 * SR), 0.002, 0.012)
    place(x, slap * 0.6, sec * 0.82)
    return x


def creak(sec, f0=55, f1=85):
    """Leather creak: stick-slip pulses whose rate wanders, through a woody resonance."""
    n = int(sec * SR)
    x = np.zeros(n)
    t = 0.0
    while t < sec:
        k = t / sec
        f = f0 + (f1 - f0) * k + rng.normal(0, 6)
        x[int(t * SR)] += rng.uniform(0.5, 1.0)
        t += 1.0 / max(f, 20)
    x = band(x, 180, 2600)
    e = np.sin(np.pi * np.linspace(0, 1, n)) ** 0.8
    return x * e


def thump(sec=0.25, f=95):
    n = int(sec * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * f * t * (1 - 0.25 * t / sec)) * np.exp(-t / 0.05)
    slap = band(noise(sec), 200, 3500) * np.exp(-t / 0.018)
    return body * 0.8 + slap * 0.5


def snap():
    """The elastic strap coming off: a tight rubber twang plus a click."""
    sec = 0.22
    n = int(sec * SR)
    t = np.arange(n) / SR
    tw = np.sin(2 * np.pi * (180 - 60 * t / sec) * t) * np.exp(-t / 0.045)
    cl = band(noise(sec), 1500, 9000) * np.exp(-t / 0.004)
    return tw * 0.5 + cl * 0.6


def rustle(sec):
    """Cloth: the notebook coming out of a coat pocket."""
    n = int(sec * SR)
    x = band(noise(sec), 250, 3500)
    am = band(noise(sec), 2, 18)
    am = np.abs(am) / (np.abs(am).max() + 1e-9)
    e = np.sin(np.pi * np.linspace(0, 1, n)) ** 0.7
    return x * (0.3 + am) * e * 0.6 + crinkle(sec, 60, 1500, 6000, 0.15) * e


def pencil(sec, strokes=5, speed=1.0):
    """Pencil on paper: gritty scratches in short strokes."""
    n = int(sec * SR)
    x = np.zeros(n)
    gap = sec / strokes
    for i in range(strokes):
        L = gap * rng.uniform(0.55, 0.85)
        s = band(noise(L), 1800, 9000) * 0.5 + crinkle(L, 900 * speed, 3000, 10000, 0.5)
        m = int(L * SR)
        e = np.sin(np.pi * np.linspace(0, 1, m)) ** 0.5
        place(x, s[:m] * e * rng.uniform(0.6, 1.0), i * gap + rng.uniform(0, gap * 0.1))
    return x


def tap():
    sec = 0.08
    t = np.arange(int(sec * SR)) / SR
    return band(noise(sec), 800, 6000) * np.exp(-t / 0.006) + np.sin(2 * np.pi * 420 * t) * np.exp(-t / 0.012) * 0.3


def write(name, x, gain=0.8):
    x = x - np.mean(x)
    x = x / (np.abs(x).max() + 1e-9) * gain
    fade = int(0.01 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    pcm = (x * 32767).astype(np.int16)
    wav = f"/tmp/{name}.wav"
    with wave.open(wav, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
    out = os.path.join(OUT, f"{name}.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", out], check=True)
    os.remove(wav)
    print("wrote", out)


def buf(sec):
    return np.zeros(int(sec * SR))


# Out of the pocket and up to the eyes: rustle, then the strap snaps off.
b = buf(0.75)
place(b, rustle(0.5), 0.0)
place(b, snap() * 0.9, 0.5)
write("journal_out", b, 0.7)

# The cover opens: a short leather creak, the spine gives, a puff of air.
b = buf(0.6)
place(b, creak(0.32) * 0.8, 0.0)
place(b, band(noise(0.3), 300, 3000) * env(int(0.3 * SR), 0.12, 0.06) * 0.35, 0.12)
place(b, thump(0.18, 120) * 0.25, 0.38)
write("journal_open", b, 0.65)

# Flicking through: five fast pages, each a little different.
b = buf(0.85)
for i in range(5):
    place(b, page(0.2, 1.2, rng.uniform(0.9, 1.25)) * rng.uniform(0.6, 1.0), i * 0.11)
write("journal_flick", b, 0.7)

# One page turned on purpose (changing tab).
write("journal_page", page(0.38, 1.0, 1.0), 0.6)

# Shutting it: a swish of air and a soft clap of the covers, then the strap back on.
b = buf(0.75)
place(b, band(noise(0.25), 300, 2500) * np.sin(np.pi * np.linspace(0, 1, int(0.25 * SR))) * 0.4, 0.0)
place(b, thump(0.3, 85), 0.2)
place(b, snap() * 0.5, 0.48)
write("journal_close", b, 0.75)

# Pinning a job as the main one: a quick pencil ring round it and a tap.
b = buf(0.5)
place(b, pencil(0.36, 2, 1.4), 0.0)
place(b, tap() * 0.8, 0.38)
write("journal_pin", b, 0.55)

# A nudge being written in: a few words of pencil.
write("journal_write", pencil(0.9, 6, 1.0), 0.5)

# Ticking a tab / clicking a line: a pencil tap.
write("journal_tap", tap(), 0.45)


# ---- puddles (scripts/world/puddles.gd)
def slosh(sec, lo=250, hi=2600, bubbles=14):
    """Water: a short slap and a scatter of little bubble chirps."""
    n = int(sec * SR)
    x = np.zeros(n)
    t = np.arange(n) / SR
    slap = band(noise(sec), lo, hi) * np.exp(-t / 0.035)
    x += slap * 0.8
    for _ in range(bubbles):
        at = rng.uniform(0.0, sec * 0.6)
        L = rng.uniform(0.015, 0.05)
        m = int(L * SR)
        tt = np.arange(m) / SR
        f0 = rng.uniform(500, 1600)
        chirp = np.sin(2 * np.pi * (f0 * tt + f0 * 2.5 * tt * tt / L)) * np.exp(-tt / (L / 3))
        place(x, chirp * rng.uniform(0.1, 0.35), at)
    return x


for i in range(1, 4):
    write(f"puddle_step_{i}", slosh(0.32, 220, 2400 + i * 300, 10 + i * 3), 0.6)
b = buf(1.2)
place(b, band(noise(1.1), 300, 5000) * np.sin(np.pi * np.linspace(0, 1, int(1.1 * SR))) ** 1.5 * 0.6, 0.0)
place(b, slosh(0.6, 150, 3000, 30), 0.25)
write("puddle_car", b, 0.7)
