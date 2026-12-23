#!/usr/bin/env python3
"""
Synthesises the sound effects for the in-game desktop computer into assets/audio/:
  bios.ogg      POST beep
  chime.ogg     start-up chime
  click2.ogg    soft key/button click
  ding.ogg      dialog "ding"
(hdd.ogg and dialup.ogg come from tools/build_foley.py)

All generated from scratch, so they are ours outright. Everything is kept quiet.
Usage: python3 tools/build_desktop_audio.py      (requires ffmpeg and numpy)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_audio as BA  # noqa: E402

SR = BA.SR
rng = np.random.default_rng(95)


def t_of(sec):
    return np.arange(int(SR * sec)) / SR


def tone(freq, sec, amp=1.0):
    t = t_of(sec)
    return amp * np.sin(2 * np.pi * freq * t)


def env_ad(n, a=0.005, d=8.0):
    t = np.arange(n) / SR
    return np.minimum(1, t / a) * np.exp(-t * d)


def mono(x):
    return x[:, None].astype(np.float32)


def out(x, name, lufs):
    BA.encode(BA.normalise(BA.fade(mono(x), 0.002, 0.03), lufs), name)


def bios():
    t = t_of(0.18)
    x = np.sin(2 * np.pi * 1000 * t) * np.minimum(1, t / 0.004) * np.minimum(1, (0.18 - t) / 0.01)
    out(x, "bios.ogg", -24)


def chime():
    # A rising Cmaj9 arpeggio with a soft pad underneath. Original composition.
    n = int(SR * 4.0)
    x = np.zeros(n)
    notes = [(261.6, 0.0), (329.6, 0.22), (392.0, 0.44), (523.3, 0.66), (659.3, 0.9), (783.99, 1.15), (1174.7, 1.45)]
    for f, start in notes:
        i = int(start * SR)
        m = n - i
        t = np.arange(m) / SR
        e = np.minimum(1, t / 0.01) * np.exp(-t * 1.5)
        x[i:] += (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * 2 * f * t) + 0.1 * np.sin(2 * np.pi * 3 * f * t)) * e * 0.4
    t = np.arange(n) / SR
    pad = sum(np.sin(2 * np.pi * f * t) for f in (130.8, 196.0, 261.6, 329.6)) * 0.12
    x += pad * np.minimum(1, t / 0.5) * np.exp(-t * 0.8)
    out(x, "chime.ogg", -22)


def click2():
    n = int(SR * 0.05)
    t = np.arange(n) / SR
    x = rng.normal(0, 1, n) * np.exp(-t * 600) * 0.5 + np.sin(2 * np.pi * 2200 * t) * np.exp(-t * 400) * 0.6
    out(x, "click2.ogg", -24)


def ding():
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    x = (np.sin(2 * np.pi * 880 * t) + 0.4 * np.sin(2 * np.pi * 1760 * t)) * np.exp(-t * 9)
    x[int(0.12 * SR):] += (np.sin(2 * np.pi * 660 * t[: n - int(0.12 * SR)])) * np.exp(-t[: n - int(0.12 * SR)] * 9) * 0.8
    out(x, "ding.ogg", -24)


if __name__ == "__main__":
    for fn in (bios, chime, click2, ding):
        fn()
        print("built", fn.__name__)
