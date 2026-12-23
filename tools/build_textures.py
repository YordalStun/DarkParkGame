#!/usr/bin/env python3
"""
Generates the low-res, PS1-style textures in assets/textures/.

Everything is procedural, so any texture can later be replaced by a
hand-painted PNG with the same name and size.

The surface textures (metal, wood, brick, tarmac...) also get a relief map, `name_n.png`:
red and green are a normal map, so lamps pick out the grain and the mortar; blue is how
much rougher (1.0) or smoother (0.0) than the material that spot is, so worn paint and grit
catch the light differently. MK.mat() picks the relief up by itself when the file exists.

Usage: python3 tools/build_textures.py [name ...]      (requires numpy + Pillow)
       then: godot --headless --import
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures")
FONTS = os.path.join(ROOT, "assets", "fonts")
rng = np.random.default_rng(1989)


# ------------------------------------------------------------- helpers
def value_noise(size, cells, seed):
    """Tileable value noise in [0,1]."""
    r = np.random.default_rng(seed)
    w, h = size
    grid = r.random((cells[1], cells[0]))
    ys = np.linspace(0, cells[1], h, endpoint=False)
    xs = np.linspace(0, cells[0], w, endpoint=False)
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = ys - y0
    fx = xs - x0
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % cells[1]
    x1 = (x0 + 1) % cells[0]
    a = grid[y0][:, x0]
    b = grid[y0][:, x1]
    c = grid[y1][:, x0]
    d = grid[y1][:, x1]
    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def fbm(size, base_cells, octaves, seed):
    acc = np.zeros((size[1], size[0]))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = (base_cells[0] * 2 ** o, base_cells[1] * 2 ** o)
        if c[0] > size[0] or c[1] > size[1]:
            break
        acc += value_noise(size, c, seed + o) * amp
        tot += amp
        amp *= 0.5
    return acc / tot


def spread(v):
    """Stretch to use the whole 0..1 range."""
    return (v - v.min()) / max(v.max() - v.min(), 1e-6)


def blur(v, n=1):
    """Small tileable blur."""
    for _ in range(n):
        v = (v + np.roll(v, 1, 0) + np.roll(v, -1, 0) + np.roll(v, 1, 1) + np.roll(v, -1, 1)) / 5.0
    return v


def sample(v, y, x):
    """Look a tileable field up at shifted places (nearest)."""
    h, w = v.shape
    return v[np.round(y).astype(int) % h, np.round(x).astype(int) % w]


def walk(size, steps, length, wander, r, start=None, heading=None):
    """A wandering line across a tile that wraps round its edges properly: a list of points."""
    w, h = size
    x, y = start if start is not None else (r.uniform(0, w), r.uniform(0, h))
    a = heading if heading is not None else r.uniform(0, 2 * np.pi)
    pts = [(x, y)]
    for _ in range(steps):
        a += r.normal(0, wander)
        x += np.cos(a) * length
        y += np.sin(a) * length
        pts.append((x, y))
    return pts


def stroke(size, pts, width=1):
    """0..1 mask of a polyline, drawn on every neighbouring tile so it carries on over the edges."""
    w, h = size
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    for ox in range(int(np.floor(min(xs) / w)), int(np.floor(max(xs) / w)) + 1):
        for oy in range(int(np.floor(min(ys) / h)), int(np.floor(max(ys) / h)) + 1):
            d.line([(px - ox * w, py - oy * h) for px, py in pts], fill=255, width=width)
    return np.array(img, float) / 255.0


BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.5


def colorize(v, c0, c1):
    v = np.clip(v, 0, 1)[..., None]
    return np.array(c0) * (1 - v) + np.array(c1) * v


def tint(rgb, mask, colour, k=1.0):
    """Blend a colour in where the mask is set."""
    m = np.clip(mask * k, 0, 1)[..., None]
    return rgb * (1 - m) + np.array(colour, float) * m


def save(rgb, name, levels=32, alpha=None):
    """Quantise with an ordered dither (PS1-ish 15-bit colour) and save."""
    h, w = rgb.shape[:2]
    d = np.tile(BAYER4, (h // 4 + 1, w // 4 + 1))[:h, :w][..., None]
    q = np.floor(np.clip(rgb / 255.0, 0, 1) * (levels - 1) + 0.5 + d * 0.9) / (levels - 1)
    q = (np.clip(q, 0, 1) * 255).astype(np.uint8)
    if alpha is not None:
        img = Image.fromarray(np.dstack([q, (np.clip(alpha, 0, 1) * 255).astype(np.uint8)]), "RGBA")
    else:
        img = Image.fromarray(q, "RGB")
    img.save(os.path.join(OUT, name))
    write_import(name)
    print("  ", name, img.size)


def relief(height, name, depth=2.0, rough=None):
    """`name_n.png` from a height field: normal in red/green, roughness (0.5 = as the material) in blue."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * depth
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * depth
    n = np.dstack([-gx, gy, np.ones_like(gx)])   # OpenGL style: green points up the picture
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    r = np.full(height.shape, 0.75) if rough is None else np.clip(rough, 0, 1)
    rgb = np.dstack([n[..., 0] * 0.5 + 0.5, n[..., 1] * 0.5 + 0.5, r])
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_n.png"))
    write_import(name + "_n.png")


def write_import(name):
    """Pin the import settings: lossless, with smaller copies for the distance (without them far-off
    textures crawl and sparkle), and never quietly turned into something else by the editor."""
    path = os.path.join(OUT, name + ".import")
    if not os.path.exists(path):
        open(path, "w").write(IMPORT)
        return
    text = open(path).read()
    for key, value in [("mipmaps/generate", "true"), ("detect_3d/compress_to", "0"),
                       ("compress/normal_map", "2"), ("compress/mode", "0")]:
        text = "\n".join(key + "=" + value if line.startswith(key + "=") else line for line in text.split("\n"))
    open(path, "w").write(text)


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
compress/normal_map=2
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def font(size, name="LiberationMono-Bold"):
    return ImageFont.truetype(os.path.join(FONTS, name + ".ttf"), size)


def text_width(f, text):
    box = f.getbbox(text)
    return box[2] - box[0]


def fit(text, width, size, name="LiberationSans-Bold"):
    """The biggest font (up to `size`) that keeps the text inside `width`."""
    while size > 5 and text_width(font(size, name), text) > width:
        size -= 1
    return font(size, name)


def centred(d, w, y, text, f, fill):
    box = f.getbbox(text)
    d.text(((w - (box[2] - box[0])) / 2 - box[0], y), text, fill=fill, font=f)


# ------------------------------------------------------------ surfaces
def asphalt():
    # 512 px over about 4.5 m: tar with chippings in it, two old patches, cracks that wander and
    # carry on over the edge of the tile, and a few drips of oil.
    n = 512
    s = (n, n)
    r = np.random.default_rng(10)
    broad = spread(fbm(s, (3, 3), 5, 10))
    stones = np.zeros((n, n))
    for size, count in [(1, 15000), (2, 5200), (3, 900)]:
        ys, xs = r.integers(0, n, count), r.integers(0, n, count)
        lum = r.uniform(0.25, 1.0, count)
        for dy in range(size):
            for dx in range(size):
                if size == 3 and (dy, dx) in [(0, 0), (2, 2)]:
                    continue
                stones[(ys + dy) % n, (xs + dx) % n] = lum
    v = 0.16 + 0.26 * broad + 0.42 * stones * (0.55 + 0.45 * broad)
    height = 0.35 * stones + 0.25 * broad
    rgb = colorize(v, (25, 25, 27), (116, 113, 108))
    # patches where a trench was filled in: finer and darker, with a tar seam round them
    yy, xx = np.mgrid[0:n, 0:n]
    for (x0, y0, w, h) in [(60, 300, 170, 84), (330, 70, 96, 150)]:
        wob = (fbm(s, (24, 24), 2, 15) - 0.5) * 7
        inside = np.minimum(np.minimum(xx - x0, x0 + w - xx), np.minimum(yy - y0, y0 + h - yy)) + wob
        m = inside > 0
        rgb[m] = rgb[m] * 0.62 + 5
        height[m] = height[m] * 0.55 + 0.12
        seam = np.abs(inside) < 1.6
        rgb[seam] = (13, 13, 14)
        height[seam] = 0.32
    # cracks
    crack = np.zeros((n, n))
    for i, (steps, length) in enumerate([(26, 15), (20, 13), (16, 11), (12, 9)]):
        pts = walk(s, steps, length, 0.42, r)
        crack = np.maximum(crack, stroke(s, pts, 2 if i < 2 else 1))
        for k in range(3):
            b = pts[r.integers(3, len(pts) - 2)]
            crack = np.maximum(crack, stroke(s, walk(s, r.integers(4, 8), 8, 0.5, r, b), 1) * 0.8)
    edge = np.clip(blur(crack, 3) * 1.6, 0, 1) - crack
    rgb = tint(rgb, np.clip(edge, 0, 1), (92, 89, 84), 0.28)
    rgb = tint(rgb, crack, (7, 7, 8), 0.92)
    height = height - crack * 0.8
    # oil
    oil = np.zeros((n, n))
    for (cx, cy, rad) in [(180, 150, 26), (205, 178, 11), (420, 380, 19), (396, 402, 8), (70, 60, 13)]:
        dist = np.hypot(xx - cx, (yy - cy) * 1.15) + (fbm(s, (16, 16), 3, 16) - 0.5) * 26
        oil = np.maximum(oil, np.clip((rad - dist) / 9.0, 0, 1))
    rgb = tint(rgb, oil, (12, 12, 15), 0.6)
    save(rgb, "asphalt.png")
    relief(height, "asphalt", 1.8, 0.78 + 0.2 * (stones < 0.05) - 0.3 * oil - 0.12 * stones)


def concrete():
    n = 256
    s = (n, n)
    r = np.random.default_rng(20)
    broad = spread(fbm(s, (3, 3), 5, 20))
    fine = spread(fbm(s, (32, 32), 3, 24))
    pores = (r.random((n, n)) > 0.992) * r.uniform(0.3, 1.0, (n, n))
    v = 0.5 + 0.32 * (broad - 0.5) + 0.16 * (fine - 0.5) - 0.2 * pores
    rgb = colorize(v, (66, 64, 60), (158, 153, 144))
    streak = spread(fbm(s, (24, 2), 3, 27))
    rgb = tint(rgb, np.clip(streak - 0.62, 0, 1), (70, 62, 50), 1.1)     # rain run-off
    save(rgb, "concrete.png")
    relief(0.3 * broad + 0.2 * fine - 0.35 * pores, "concrete", 1.5, 0.72 + 0.2 * fine)


def _grain(n, rings, wobble, seed, knots=()):
    """Wood grain running along x. Returns (tone, pore mask) in 0..1."""
    s = (n, n)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    slow = (fbm(s, (2, 6), 3, seed) - 0.5) * wobble
    d = np.zeros((n, n))
    ring = np.zeros((n, n))
    for (kx, ky, rad) in knots:
        dx = (xx - kx + n / 2) % n - n / 2
        dy = (yy - ky + n / 2) % n - n / 2
        q = np.exp(-((dx / (rad * 2.6)) ** 2 + (dy / rad) ** 2))
        d += q * rad * 1.1 * np.sign(dy + 0.01)
        ring = np.maximum(ring, np.clip(1.25 - np.hypot(dx / 1.8, dy) / (rad * 0.38), 0, 1))
    y = yy + slow + d
    phase = y / n * rings * 2 * np.pi
    g = 0.5 + 0.5 * np.sin(phase + 1.6 * np.sin(phase * 0.37 + 0.8))
    g = g ** 1.6
    fibre = spread(fbm(s, (4, 128), 2, seed + 5))
    pore = (sample(fibre, yy + slow * 0.6, xx) > 0.72).astype(float)
    tone = 0.54 + 0.22 * (g - 0.5) + 0.17 * (fibre - 0.5) - 0.12 * pore
    tone -= 0.45 * ring
    return tone, pore, ring


def wood_desk():
    n = 256
    tone, pore, ring = _grain(n, 11, 34, 30, [(70, 186, 15)])
    n1 = fbm((n, n), (3, 3), 3, 36)
    rgb = colorize(tone + 0.18 * (n1 - 0.5), (58, 34, 19), (160, 108, 64))
    r = np.random.default_rng(31)
    scuff = np.zeros((n, n))
    for _ in range(16):   # years of elbows, mugs and clipboards
        scuff = np.maximum(scuff, stroke((n, n), walk((n, n), r.integers(3, 8), 7, 0.1, r)) * r.uniform(0.3, 1.0))
    rgb = tint(rgb, scuff, (182, 138, 92), 0.22)
    save(rgb, "wood_desk.png")
    relief(0.4 * tone - 0.3 * pore - 0.2 * scuff, "wood_desk", 1.1, 0.62 + 0.25 * pore + 0.2 * scuff - 0.12 * (n1 - 0.5))


def wall_panel():
    # 80s fake-wood wall panelling: four boards to the metre, each cut from a different tree.
    n = 256
    x = np.arange(n)[None, :]
    rgb = np.zeros((n, n, 3))
    height = np.zeros((n, n))
    rough = np.zeros((n, n))
    r = np.random.default_rng(40)
    for b in range(4):
        tone, pore, _ = _grain(n, 5 + b % 3, 24, 41 + b * 9, [(int(r.integers(0, n)), int(r.integers(20, 44)), 9)] if b in (1, 2) else [])
        tone, pore = np.roll(tone, b * 61, 1).T, np.roll(pore, b * 61, 1).T
        warm = [1.0, 0.86, 1.08, 0.93][b]
        col = colorize(tone, (50 * warm, 31 * warm, 19 * warm), (138 * warm, 92 * warm, 55 * warm))
        m = np.broadcast_to((x // 64) == b, (n, n))
        rgb[m] = col[m]
        height[m] = (0.3 * tone - 0.2 * pore)[m]
        rough[m] = (0.66 + 0.2 * pore)[m]
    gx = np.minimum(x % 64, 63 - x % 64)
    groove = np.broadcast_to(np.clip((3 - gx) / 3.0, 0, 1), (n, n))
    rgb *= (1 - 0.8 * groove ** 0.7)[..., None]
    lip = np.broadcast_to((x % 64) == 4, (n, n))
    rgb[lip] = rgb[lip] * 1.18
    save(rgb, "wall_panel.png")
    relief(height - 1.5 * groove, "wall_panel", 1.2, rough + 0.2 * groove)


def floor_lino():
    # Four 30 cm tiles each way, marbled, scuffed where people walk, no two quite alike.
    n = 512
    q = 128
    s = (n, n)
    yy, xx = np.mgrid[0:n, 0:n]
    r = np.random.default_rng(50)
    marble = spread(fbm(s, (6, 6), 5, 50))
    vein = np.abs(spread(fbm(s, (5, 5), 5, 57)) - 0.5) < 0.018
    rgb = np.zeros((n, n, 3))
    height = np.zeros((n, n))
    for ty in range(4):
        for tx in range(4):
            sl = (slice(ty * q, ty * q + q), slice(tx * q, tx * q + q))
            m = np.roll(marble, (int(r.integers(0, n)), int(r.integers(0, n))), (0, 1))[sl]
            ve = np.roll(vein, (int(r.integers(0, n)), int(r.integers(0, n))), (0, 1))[sl]
            k = r.uniform(0.9, 1.07)
            if (tx + ty) % 2:
                c = colorize(0.35 + 0.6 * (m - 0.2), (118 * k, 113 * k, 96 * k), (168 * k, 160 * k, 138 * k))
                c = tint(c, ve, (104, 98, 82), 0.5)
            else:
                c = colorize(0.35 + 0.6 * (m - 0.2), (48 * k, 47 * k, 42 * k), (86 * k, 82 * k, 72 * k))
                c = tint(c, ve, (112, 107, 94), 0.4)
            rgb[sl] = c
            height[sl] = r.uniform(-0.05, 0.05)
    edge = np.minimum(np.minimum(xx % q, q - 1 - xx % q), np.minimum(yy % q, q - 1 - yy % q))
    rgb[edge == 0] *= 0.42
    rgb[edge == 1] *= 0.86
    height[edge == 0] = -0.6
    scuff = np.zeros((n, n))
    for _ in range(46):
        scuff = np.maximum(scuff, stroke(s, walk(s, r.integers(2, 5), 9, 0.25, r), int(r.integers(1, 3))) * r.uniform(0.2, 0.9))
    rgb = tint(rgb, scuff, (44, 42, 38), 0.34)
    dirt = spread(fbm(s, (4, 4), 4, 58))
    rgb *= (0.86 + 0.18 * dirt)[..., None]
    save(rgb, "floor_lino.png")
    relief(height + 0.05 * dirt, "floor_lino", 1.5, 0.5 + 0.3 * dirt + 0.3 * scuff)


def ceiling_tile():
    # One 60 cm mineral-fibre tile: pinholes, worm tracks, a pressed edge.
    n = 256
    s = (n, n)
    r = np.random.default_rng(60)
    base = spread(fbm(s, (4, 4), 4, 60))
    holes = np.zeros((n, n))
    holes[r.integers(0, n, 900), r.integers(0, n, 900)] = 1.0
    ys, xs = r.integers(0, n, 130), r.integers(0, n, 130)
    for dy in range(2):
        for dx in range(2):
            holes[(ys + dy) % n, (xs + dx) % n] = 1.0
    for _ in range(95):
        holes = np.maximum(holes, stroke(s, walk(s, r.integers(2, 5), 3.2, 0.9, r)))
    v = 0.76 + 0.12 * base - 0.5 * holes
    rgb = colorize(v, (74, 72, 66), (206, 201, 188))
    yy, xx = np.mgrid[0:n, 0:n]
    edge = np.minimum(np.minimum(xx, n - 1 - xx), np.minimum(yy, n - 1 - yy))
    height = 0.12 * base - 0.6 * holes
    rgb[edge < 2] = (58, 56, 52)
    height[edge < 2] = -1.0
    # an old brown water ring in one corner
    d = np.hypot(xx - 196, yy - 70) + (fbm(s, (8, 8), 3, 66) - 0.5) * 34
    rgb = tint(rgb, np.clip(1 - np.abs(d - 34) / 5.0, 0, 1), (150, 118, 72), 0.4)
    rgb = tint(rgb, np.clip((34 - d) / 30.0, 0, 1), (176, 150, 104), 0.3)
    save(rgb, "ceiling_tile.png")
    relief(height, "ceiling_tile", 1.4, np.full((n, n), 0.9))


def painted_metal():
    # Painted steel that has been knocked about: brush streaks, scuffs, and small chips down to
    # the primer with a rust-stained edge. (The old one had hand-sized brown blotches.)
    n = 512
    s = (n, n)
    r = np.random.default_rng(70)
    broad = spread(fbm(s, (3, 3), 4, 70))
    streak = spread(fbm(s, (48, 3), 3, 74))
    v = 0.62 + 0.16 * (broad - 0.5) + 0.12 * (streak - 0.5)
    rgb = colorize(v, (86, 88, 85), (178, 180, 174))
    height = 0.03 * streak
    scuff = np.zeros((n, n))
    for _ in range(60):
        a = r.choice([0.0, np.pi / 2, 0.5]) + r.normal(0, 0.12)
        scuff = np.maximum(scuff, stroke(s, walk(s, r.integers(1, 6), 8, 0.06, r, None, a)) * r.uniform(0.2, 1.0))
    rgb = tint(rgb, scuff, (206, 207, 202), 0.3)
    f = fbm(s, (20, 20), 4, 71)
    where = spread(fbm(s, (3, 3), 2, 79))
    level = np.quantile(f + 0.10 * where, 0.988)
    d = f + 0.10 * where - level
    chip = d > 0
    rim = (d > -0.022) & ~chip
    rgb[rim] = rgb[rim] * 0.72 + np.array([42, 26, 14]) * 0.28
    rgb[chip] = np.array([74, 60, 50]) * (0.75 + 0.5 * streak[chip])[:, None]
    run = np.zeros((n, n))        # rust weeping down from the chips
    for k in range(1, 16):
        run = np.maximum(run, np.roll(chip, k, 0) * (1 - k / 16.0))
    rgb = tint(rgb, run * ~chip, (104, 66, 36), 0.34)
    save(rgb, "metal.png")
    relief(height - 0.5 * blur(chip.astype(float)) - 0.05 * scuff, "metal", 1.6, 0.7 + 0.3 * chip - 0.22 * scuff + 0.12 * (streak - 0.5))


def beige_plastic():
    n = 128
    s = (n, n)
    broad = spread(fbm(s, (3, 3), 3, 80))
    grain = np.random.default_rng(81).random((n, n))
    v = 0.62 + 0.16 * (broad - 0.5) + 0.10 * (blur(grain) - 0.5)
    save(colorize(v, (148, 138, 114), (216, 206, 180)), "beige_plastic.png")
    relief(0.5 * blur(grain), "beige_plastic", 0.7, 0.72 + 0.2 * (grain - 0.5))


def bark():
    n = 128
    s = (n, n)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    wob = (fbm(s, (3, 4), 3, 90) - 0.5) * 26
    ridge = np.abs(((xx + wob) % 16) / 8 - 1)
    split = spread(fbm(s, (16, 8), 3, 93))
    h = np.clip(ridge * 1.2 - (split > 0.66) * 0.5, 0, 1)
    save(colorize(0.12 + 0.75 * h * (0.6 + 0.4 * split), (24, 19, 14), (112, 92, 70)), "bark.png")
    relief(h, "bark", 1.8, 0.9 * np.ones((n, n)))


def leaves():
    # Overlapping leaves, each with its own light, over the dark inside of the tree.
    n = 128
    s = (n, n)
    r = np.random.default_rng(100)
    rgb = np.zeros((n, n, 3)) + np.array([9, 15, 8])
    height = np.zeros((n, n))
    yy, xx = np.mgrid[-6:7, -6:7].astype(float)
    for i in range(620):
        a = r.uniform(0, np.pi)
        L, W = r.uniform(3.4, 5.6), r.uniform(1.5, 2.5)
        u, v = xx * np.cos(a) + yy * np.sin(a), -xx * np.sin(a) + yy * np.cos(a)
        m = np.abs(v) < W * (1 - (u / L) ** 2)
        m &= np.abs(u) < L
        k = 0.35 + 0.65 * i / 620.0
        c = np.array([62, 84, 34]) * r.uniform(0.7, 1.25)
        if r.random() < 0.16:
            c = np.array([112, 86, 32]) * r.uniform(0.7, 1.1)    # October
        cx, cy = r.integers(0, n, 2)
        py, px = (cy + yy[m].astype(int)) % n, (cx + xx[m].astype(int)) % n
        rgb[py, px] = c * k * (1.0 + 0.2 * (np.abs(v[m]) < 0.5))[:, None]
        height[py, px] = k + 0.12 * v[m]
    save(rgb, "leaves.png")
    relief(height, "leaves", 1.4, 0.7 * np.ones((n, n)))


def pine():
    n = 128
    r = np.random.default_rng(110)
    rgb = np.zeros((n, n, 3)) + np.array([5, 11, 8])
    height = np.zeros((n, n))
    for i in range(1500):
        k = 0.3 + 0.7 * i / 1500.0
        a = np.pi / 2 + r.normal(0, 0.55)
        m = stroke((n, n), walk((n, n), 2, r.uniform(2, 4.5), 0.1, r, None, a)) > 0
        rgb[m] = np.array([34, 64, 43]) * k * r.uniform(0.75, 1.25)
        height[m] = k
    save(rgb, "pine.png")
    relief(height, "pine", 1.2, 0.8 * np.ones((n, n)))


def grass():
    n = 256
    r = np.random.default_rng(120)
    broad = spread(fbm((n, n), (4, 4), 4, 120))
    rgb = colorize(broad, (15, 19, 9), (30, 34, 16))
    height = np.zeros((n, n))
    count = 5200
    xs, ys = r.integers(0, n, count), r.integers(0, n, count)
    for i in range(count):
        k = 0.4 + 0.6 * i / count
        L = r.integers(3, 8)
        lean = r.normal(0, 0.45)
        dry = r.random() < 0.18 + 0.2 * (broad[ys[i], xs[i]] < 0.35)
        c = (np.array([88, 82, 44]) if dry else np.array([56, 74, 31])) * k * r.uniform(0.75, 1.2)
        for j in range(L):
            py, px = (ys[i] - j) % n, int(xs[i] + lean * j) % n
            rgb[py, px] = c * (0.6 + 0.4 * j / L)
            height[py, px] = k * (0.4 + 0.6 * j / L)
    save(rgb, "grass.png")
    relief(height, "grass", 1.0, 0.9 * np.ones((n, n)))


def brick():
    # Five bricks across and sixteen rows down, with raked mortar and the odd burnt one.
    # Drawn 1.15 m wide it gives real brick sizes (23 x 7 cm).
    w, h = 320, 256
    bw, bh = 64, 16
    s = (w, h)
    r = np.random.default_rng(130)
    yy, xx = np.mgrid[0:h, 0:w]
    row = yy // bh
    off = (row % 2) * (bw // 2)
    cx = (xx + off) % w // bw
    fx, fy = (xx + off) % bw, yy % bh
    ragged = (spread(fbm(s, (40, 32), 2, 131)) > 0.62).astype(int)
    mortar = (fy < 2) | (fx < 2) | ((fy < 2 + ragged) & (fx < 40)) | (fx < 2 + ragged)
    n1 = spread(fbm(s, (10, 8), 4, 133))
    pit = r.random((h, w)) > 0.975
    tone = r.uniform(0.25, 0.85, (16, 5))
    burnt = r.random((16, 5)) < 0.12
    v = tone[row, cx] * 0.7 + 0.3 * n1 - 0.25 * pit
    rgb = colorize(v, (62, 28, 21), (148, 74, 54))
    b = burnt[row, cx]
    rgb[b] = rgb[b] * np.array([0.52, 0.5, 0.58])
    speck = r.random((h, w))
    rgb[mortar] = (np.array([84, 80, 73])[None] * (0.75 + 0.35 * speck[mortar])[:, None])
    grime = spread(fbm(s, (5, 4), 4, 137))
    rgb *= (0.78 + 0.3 * grime)[..., None]
    save(rgb, "brick.png")
    tilt = r.uniform(-0.12, 0.12, (16, 5))[row, cx]
    relief(np.where(mortar, -0.7, 0.2 * n1 + tilt - 0.35 * pit), "brick", 1.5, 0.8 + 0.15 * mortar)


def chainlink():
    # Woven wire: two strands with a light and a dark side, crossing over and under.
    n = 64
    yy, xx = np.mgrid[0:n, 0:n]
    a = np.zeros((n, n))
    rgb = np.full((n, n, 3), 120.0)
    for sign, tone in [(1, 1.0), (-1, 0.82)]:
        d = (xx + sign * yy) % 32 - 16
        on = np.abs(d) < 2
        a[on] = 1
        shade = np.where(d < 0, 176, 112)[..., None] * np.array([1.0, 1.0, 0.98]) * tone
        rgb[on] = shade[on]
    save(rgb, "chainlink.png", alpha=a)


def paint_worn():
    # worn white road paint: alpha is the wear mask
    w, h = 256, 32
    s = (w, h)
    r = np.random.default_rng(140)
    n = spread(fbm(s, (16, 2), 4, 140))
    fine = spread(fbm(s, (64, 8), 3, 146))
    speck = r.random((h, w))
    a = np.clip((n * 0.65 + fine * 0.45 - 0.33) * 3.2, 0, 1) * (speck > 0.08)
    for _ in range(9):   # where the tarmac has cracked through
        a *= 1 - stroke(s, walk(s, 5, 6, 0.5, r, None, np.pi / 2))
    edge = np.minimum(np.arange(h), h - 1 - np.arange(h))[:, None]
    a *= np.where(edge < 2, r.random((h, w)) > 0.45, 1)
    tone = 176 + 40 * fine[..., None]
    save(np.repeat(tone, 3, axis=2) * np.array([1.0, 0.99, 0.95]), "paint_worn.png", alpha=a)


# ------------------------------------------------------------ printed things
def keyboard():
    # A full-size terminal keyboard: main block, cursor keys, number pad.
    w, h = 384, 132
    img = Image.new("RGB", (w, h), (122, 114, 96))
    d = ImageDraw.Draw(img)
    light, grey, red = (206, 197, 172), (160, 152, 132), (176, 84, 62)
    small = font(9, "LiberationSans-Bold")

    def key(x, y, kw, kh, col, label=""):
        d.rectangle([x, y, x + kw - 1, y + kh - 1], fill=tuple(int(c * 0.6) for c in col))
        d.rectangle([x, y, x + kw - 2, y + kh - 3], fill=tuple(int(c * 0.88) for c in col))
        d.rectangle([x + 2, y + 1, x + kw - 4, y + kh - 6], fill=col)
        if label:
            d.text((x + 4, y + 2), label, fill=(60, 56, 48), font=small)

    k, g = 17, 1
    x0 = 6
    # function keys
    for i in range(12):
        key(x0 + 28 + i * (k + g) + (i // 4) * 8, 5, k, 15, grey)
    rows = ["`1234567890-=", "QWERTYUIOP[]", "ASDFGHJKL;'", "ZXCVBNM,./"]
    lead = [0, 26, 31, 40]
    for r, keys in enumerate(rows):
        y = 26 + r * 20
        x = x0
        if lead[r]:
            key(x, y, lead[r] - g, 19, grey)
            x += lead[r]
        for ch in keys:
            key(x, y, k, 19, light, ch)
            x += k + g
        key(x, y, x0 + 263 - x, 19, red if r == 2 else grey)
    key(x0, 106, 26, 19, grey)
    key(x0 + 27, 106, 22, 19, grey)
    key(x0 + 50, 106, 138, 19, light)      # space bar
    key(x0 + 189, 106, 22, 19, grey)
    key(x0 + 212, 106, 51, 19, grey)
    for r in range(2):                      # insert/delete block
        for i in range(3):
            key(276 + i * 13, 26 + r * 20, 12, 19, grey)
    for (cx, cy) in [(289, 86), (276, 106), (289, 106), (302, 106)]:
        key(cx, cy, 12, 19, grey)
    for r in range(5):                      # number pad
        for i in range(4):
            key(321 + i * 15, 26 + r * 20, 14, 19, light if i < 3 and r > 0 else grey, str(10 - r * 3 + i) if 0 < r < 4 and i < 3 else "")
    save(np.array(img, float), "keyboard.png")


def _scribble(d, x, y, width, r, colour, size=1):
    """A line of handwriting too small to read."""
    end = x + width
    while x < end:
        L = r.integers(5, 15) * size
        pts = [(x + i * 1.6 * size, y - r.integers(0, 4) * size) for i in range(int(L / (1.6 * size)) + 1)]
        d.line(pts, fill=colour, width=1)
        x += L + 4 * size


def paper_log():
    # The vehicle log: a ruled sheet with a red header, columns and a few entries.
    w, h = 160, 210
    r = np.random.default_rng(150)
    img = Image.new("RGB", (w, h), (222, 217, 198))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 23], fill=(158, 52, 44))
    centred(d, w, 5, "VEHICLE LOG", fit("VEHICLE LOG", 130, 13), (238, 230, 214))
    for x, name in [(7, "TIME"), (43, "REG."), (98, "NOTES")]:
        d.text((x, 27), name, fill=(96, 92, 84), font=font(8, "LiberationSans-Bold"))
    for y in range(40, h - 4, 13):
        d.line([4, y, w - 5, y], fill=(158, 176, 202))
    for x in (38, 94):
        d.line([x, 25, x, h - 5], fill=(206, 128, 122))
    for i, y in enumerate(range(50, 124, 13)):
        ink = (38, 42, 86)
        _scribble(d, 9, y, 22, r, ink)
        _scribble(d, 43, y, 40, r, ink)
        if i % 2 == 0:
            _scribble(d, 99, y, int(r.integers(20, 46)), r, ink)
    n = spread(fbm((w, h), (4, 5), 3, 150))[..., None]
    a = np.array(img, float) * (0.88 + 0.12 * n)
    yy, xx = np.mgrid[0:h, 0:w]
    d2 = np.hypot(xx - 122, yy - 168)
    save(tint(a, np.clip(1 - np.abs(d2 - 19) / 1.6, 0, 1) * (n[..., 0] > 0.35), (150, 116, 78), 0.5), "paper_log.png")   # a mug stood here


def clock_face():
    s = 192
    img = Image.new("RGB", (s * 2, s * 2), (34, 32, 29))
    d = ImageDraw.Draw(img)
    c = s - 0.5
    d.ellipse([3, 3, 2 * s - 4, 2 * s - 4], fill=(228, 222, 205), outline=(30, 30, 30), width=5)
    f = font(44, "LiberationSans-Bold")
    for i in range(60):
        a = i / 60 * 2 * np.pi
        r0 = 158 if i % 5 == 0 else 167
        d.line([c + np.sin(a) * r0, c - np.cos(a) * r0, c + np.sin(a) * 176, c - np.cos(a) * 176],
               fill=(24, 24, 24), width=7 if i % 5 == 0 else 3)
    for i in range(1, 13):
        a = i / 12 * 2 * np.pi
        box = f.getbbox(str(i))
        d.text((c + np.sin(a) * 130 - (box[0] + box[2]) / 2, c - np.cos(a) * 130 - (box[1] + box[3]) / 2), str(i), fill=(24, 24, 24), font=f)
    save(np.array(img.resize((s, s), Image.LANCZOS), float), "clock_face.png")


def calendar():
    # OCTOBER 1989, which began on a Sunday. Friday the 13th is ringed: your first night.
    w, h = 192, 264
    r = np.random.default_rng(170)
    pic_h = 118
    sky = spread(fbm((w, pic_h), (3, 2), 4, 171))
    y = np.linspace(0, 1, pic_h)[:, None]
    a = colorize(y ** 1.3 + 0.18 * (sky - 0.5), (38, 62, 104), (206, 150, 112))
    xx = np.arange(w)
    for base, amp, col, seed in [(66, 26, (86, 92, 116), 172), (84, 18, (58, 70, 82), 175), (98, 10, (34, 46, 44), 178)]:
        ridge = base - amp * spread(fbm((w, 1), (4, 1), 1, seed) + 0.5 * fbm((w, 1), (11, 1), 1, seed + 1) + 0.2 * fbm((w, 1), (37, 1), 1, seed + 2))[0]
        m = np.arange(pic_h)[:, None] > ridge[None, :]
        a[m] = np.array(col) * (0.92 + 0.16 * r.random(int(m.sum())))[:, None]
    lake = np.arange(pic_h) > 106
    a[lake] = np.array([96, 96, 108]) * (0.85 + 0.3 * r.random((int(lake.sum()), w)))[..., None]
    img = Image.new("RGB", (w, h), (230, 226, 211))
    img.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), (0, 0))
    d = ImageDraw.Draw(img)
    centred(d, w, 122, "OCTOBER 1989", fit("OCTOBER 1989", 170, 21), (150, 30, 30))
    small = font(10, "LiberationSans-Bold")
    num = font(13, "LiberationSans-Regular")
    for c, name in enumerate("SMTWTFS"):
        d.text((12 + c * 25, 146), name, fill=(120, 116, 104), font=small)
    for i in range(31):
        col, row = i % 7, i // 7
        x, y = 8 + col * 25, 160 + row * 20
        d.rectangle([x, y, x + 23, y + 18], outline=(186, 182, 168))
        t = str(i + 1)
        d.text((x + 12 - text_width(num, t) / 2, y + 2), t, fill=(176, 40, 36) if col == 0 else (62, 60, 56), font=num)
        if i + 1 < 13:
            d.line([x + 4, y + 15, x + 19, y + 4], fill=(70, 74, 120))      # days crossed off
        if i + 1 == 13:
            d.ellipse([x - 1, y - 2, x + 24, y + 19], outline=(196, 32, 28), width=2)
    save(np.array(img, float), "calendar.png")


def lot_sign():
    w, h = 256, 128
    img = Image.new("RGB", (w, h), (26, 54, 114))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([5, 5, w - 6, h - 6], radius=9, outline=(224, 224, 220), width=3)
    d.text((18, 10), "LOT C", fill=(238, 238, 234), font=font(42, "LiberationSans-Bold"))
    d.rounded_rectangle([194, 18, 236, 56], radius=6, fill=(238, 238, 234))
    d.text((203, 13), "P", fill=(26, 54, 114), font=font(40, "LiberationSans-Bold"))
    d.text((19, 64), "PERMIT HOLDERS", fill=(238, 238, 234), font=fit("PERMIT HOLDERS ONLY", 215, 22))
    d.text((19, 91), "ONLY  -  24 HOURS", fill=(238, 238, 234), font=fit("PERMIT HOLDERS ONLY", 215, 22))
    for (x, y) in [(13, 13), (w - 14, 13), (13, h - 14), (w - 14, h - 14)]:
        d.ellipse([x - 2, y - 2, x + 2, y + 2], fill=(150, 150, 150))
    n = spread(fbm((w, h), (8, 4), 4, 160))
    run = spread(fbm((w, h), (40, 2), 3, 166))
    a = np.array(img, float) * (0.8 + 0.2 * n)[..., None]
    save(tint(a, np.clip(run - 0.66, 0, 1), (70, 62, 50), 1.3), "lot_sign.png")


def corkboard():
    w, h = 256, 192
    s = (w, h)
    r = np.random.default_rng(170)
    n = spread(fbm(s, (20, 15), 4, 170))
    fleck = blur(r.random((h, w)), 1)
    v = 0.45 + 0.25 * n + 0.9 * (fleck - 0.5)
    rgb = colorize(v, (98, 62, 34), (196, 146, 94))
    dark = r.random((h, w)) > 0.985
    rgb[dark] = (70, 44, 26)
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).convert("RGBA")
    notes = [((14, 14, 98, 88), (232, 220, 118), "TO DO", -3), ((118, 10, 224, 106), (232, 232, 226), "SHIFT HANDOVER", 2),
             ((30, 104, 126, 178), (200, 220, 238), "LOST PROPERTY", 2), ((146, 118, 236, 180), (238, 202, 202), "CAKE SALE FRI", -2)]
    for (x0, y0, x1, y1), col, title, ang in notes:
        nw, nh = x1 - x0, y1 - y0
        note = Image.new("RGBA", (nw, nh), col + (255,))
        d = ImageDraw.Draw(note)
        d.text((6, 7), title, fill=(58, 58, 74), font=fit(title, nw - 12, 11))
        for y in range(26, nh - 6, 9):
            _scribble(d, 7, y + 5, nw - 18 - int(r.integers(0, 26)), r, (70, 72, 96))
        note = note.rotate(ang, expand=True, resample=Image.BICUBIC)
        shade = Image.new("RGBA", note.size, (0, 0, 0, 0))
        shade.putalpha(note.getchannel("A").point(lambda a: int(a * 0.4)))
        img.alpha_composite(shade, (x0 + 2, y0 + 3))
        img.alpha_composite(note, (x0, y0))
        d = ImageDraw.Draw(img)
        px, py = x0 + nw // 2, y0 + 5
        d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=(188, 30, 28))
        d.point([(px - 1, py - 1)], fill=(255, 190, 180))
    save(np.array(img.convert("RGB"), float), "corkboard.png")


def _print_wear(img, seed, amount=0.12, tone=(196, 186, 158)):
    """Paper that has been up for a while: uneven, a little yellowed, creased."""
    w, h = img.size
    n = spread(fbm((w, h), (3, 4), 4, seed))
    a = np.array(img, float) * (1 - amount + amount * n)[..., None]
    return a * (1 - 0.25 * amount) + np.array(tone) * 0.25 * amount


def poster_safety():
    w, h = 256, 344
    img = Image.new("RGB", (w, h), (246, 204, 40))
    d = ImageDraw.Draw(img)
    d.rectangle([7, 7, w - 8, h - 8], outline=(20, 20, 20), width=5)
    f = fit("INCIDENTS", w - 56, 46)
    for i, t in enumerate(["REPORT", "ALL", "INCIDENTS"]):
        d.text((26, 22 + i * 50), t, fill=(22, 20, 14), font=f)
    d.line([26, 184, w - 27, 184], fill=(22, 20, 14), width=3)
    body = font(20, "LiberationSans-Regular")
    d.text((26, 198), "Ring the supervisor", fill=(34, 32, 22), font=body)
    d.text((26, 224), "on ext. 214", fill=(34, 32, 22), font=body)
    d.rectangle([12, 286, w - 13, 316], fill=(22, 20, 14))
    centred(d, w, 293, "ASHFORD PARKING AUTHORITY", fit("ASHFORD PARKING AUTHORITY", w - 48, 16), (246, 204, 40))
    save(_print_wear(img, 180), "poster_safety.png")


def sign_nosmoking():
    w, h = 192, 256
    k = 4
    big = Image.new("RGB", (w * k, w * k), (240, 238, 232))
    d = ImageDraw.Draw(big)
    d.rectangle([52 * k, 86 * k, 116 * k, 102 * k], fill=(30, 30, 30))
    d.rectangle([120 * k, 86 * k, 134 * k, 102 * k], fill=(222, 118, 36))
    for i in range(2):
        d.arc([(118 + i * 8) * k, 52 * k, (138 + i * 8) * k, 84 * k], 100, 260, fill=(110, 110, 110), width=3 * k)
    d.line([48 * k, 50 * k, 144 * k, 146 * k], fill=(196, 22, 20), width=15 * k)
    d.ellipse([22 * k, 24 * k, 170 * k, 172 * k], outline=(196, 22, 20), width=17 * k)
    img = Image.new("RGB", (w, h), (240, 238, 232))
    img.paste(big.resize((w, w), Image.LANCZOS), (0, 0))
    d = ImageDraw.Draw(img)
    centred(d, w, 186, "NO SMOKING", fit("NO SMOKING", w - 28, 28), (34, 34, 34))
    centred(d, w, 218, "in the booth", font(18, "LiberationSans-Regular"), (72, 72, 72))
    save(_print_wear(img, 184), "sign_nosmoking.png")


def sheet_rota():
    # Taped to the wall on the nights after: Roy's Monday struck out, the rest already yours.
    w, h = 192, 256
    img = Image.new("RGB", (w, h), (238, 237, 229))
    d = ImageDraw.Draw(img)
    centred(d, w, 12, "NIGHT ROTA", fit("NIGHT ROTA", w - 40, 25), (32, 32, 40))
    f = font(16, "LiberationMono-Regular")
    b = font(16, "LiberationMono-Bold")
    for i, day in enumerate(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]):
        y = 50 + i * 27
        d.line([10, y + 22, w - 11, y + 22], fill=(170, 184, 208))
        d.text((13, y), day, fill=(50, 50, 62), font=b)
        d.text((70, y), "R.K." if i == 0 else ("-" if i == 6 else "D.M."), fill=(50, 50, 62), font=f)
    d.line([64, 60, 118, 58], fill=(188, 34, 30), width=2)
    d.text((124, 48), "D.M.", fill=(188, 34, 30), font=b)
    save(_print_wear(img, 186), "sheet_rota.png")


def poster_missing():
    w, h = 256, 352
    img = Image.new("RGB", (w, h), (232, 228, 210))
    d = ImageDraw.Draw(img)
    centred(d, w, 12, "MISSING", fit("MISSING", w - 36, 52), (24, 22, 20))
    # A photocopied staff photo of a man in his late fifties in his work cap.
    k = 4
    pw, ph = 156, 160
    p = Image.new("L", (pw * k, ph * k), 150)
    q = ImageDraw.Draw(p)
    for i in range(ph * k):
        q.line([0, i, pw * k, i], fill=int(168 - 36 * i / (ph * k)))
    e = lambda box, f: q.ellipse([v * k for v in box], fill=f)
    q.polygon([(x * k, y * k) for x, y in [(14, 160), (22, 136), (52, 122), (104, 122), (134, 136), (142, 160)]], fill=52)    # jacket
    q.polygon([(x * k, y * k) for x, y in [(62, 122), (78, 142), (94, 122)]], fill=196)                                       # shirt
    q.polygon([(x * k, y * k) for x, y in [(75, 130), (81, 130), (84, 156), (78, 160), (72, 156)]], fill=34)                  # tie
    q.rectangle([64 * k, 104 * k, 92 * k, 128 * k], fill=138)                                                                 # neck
    e([40, 72, 50, 94], 150); e([106, 72, 116, 94], 146)                                                                      # ears
    e([46, 38, 110, 118], 178)                                                                                                # face
    e([48, 84, 74, 116], 166); e([82, 84, 108, 116], 160)                                                                     # jowls
    q.polygon([(x * k, y * k) for x, y in [(44, 58), (47, 32), (78, 22), (109, 32), (112, 58)]], fill=66)                     # cap
    q.polygon([(x * k, y * k) for x, y in [(40, 62), (52, 53), (104, 53), (116, 62), (78, 66)]], fill=40)                     # peak
    e([72, 34, 84, 46], 150)                                                                                                  # badge
    for x in (62, 92):
        e([x - 8, 70, x + 10, 84], 150)
        e([x - 5, 73, x + 7, 80], 214)
        e([x - 1, 73, x + 4, 80], 26)
        q.line([(x - 9) * k, 70 * k, (x + 9) * k, 68 * k], fill=96, width=2 * k)
    q.polygon([(x * k, y * k) for x, y in [(76, 78), (71, 95), (85, 95)]], fill=158)                                          # nose
    q.line([72 * k, 96 * k, 84 * k, 96 * k], fill=118, width=k)
    q.rounded_rectangle([64 * k, 98 * k, 93 * k, 104 * k], radius=3 * k, fill=112)                                            # moustache
    q.line([69 * k, 108 * k, 89 * k, 107 * k], fill=96, width=2 * k)
    p = np.array(p.resize((pw, ph), Image.LANCZOS), float)
    r = np.random.default_rng(188)
    p = np.clip((p - 128) * 1.18 + 128 + r.normal(0, 9, p.shape), 0, 255)
    img.paste(Image.fromarray(p.astype(np.uint8)).convert("RGB"), (50, 72))
    d.rectangle([49, 71, 50 + pw, 72 + ph], outline=(40, 38, 34), width=2)
    centred(d, w, 243, "ROY KESSLER, 58", fit("ROY KESSLER, 58", w - 36, 27), (24, 22, 20))
    body = font(18, "LiberationSans-Regular")
    centred(d, w, 278, "Last seen 29 Sept,", body, (46, 44, 40))
    centred(d, w, 300, "Lot C, Ashford.", body, (46, 44, 40))
    save(_print_wear(img, 189, 0.16), "poster_missing.png")


def sign_exit():
    w, h = 256, 96
    k = 4
    big = Image.new("RGB", (w * k, h * k), (16, 140, 62))
    d = ImageDraw.Draw(big)
    white = (244, 252, 244)
    d.rectangle([5 * k, 5 * k, (w - 6) * k, (h - 6) * k], outline=white, width=3 * k)
    # the running man
    p = lambda pts: [(x * k, y * k) for x, y in pts]
    d.ellipse([54 * k, 15 * k, 68 * k, 29 * k], fill=white)
    for pts, t in [([(56, 34), (48, 55)], 11), ([(56, 34), (70, 42), (78, 36)], 5), ([(55, 34), (40, 36), (34, 48)], 5),
                   ([(49, 55), (62, 63), (60, 81)], 7), ([(48, 55), (40, 68), (24, 70)], 7)]:
        d.line(p(pts), fill=white, width=t * k, joint="curve")
    f = font(52 * k, "LiberationSans-Bold")
    d.text((104 * k, 17 * k), "EXIT", fill=white, font=f)
    save(np.array(big.resize((w, h), Image.LANCZOS), float), "sign_exit.png")


def window_lit():
    # Distant office windows: mostly dark, a few lit, some with the blind half down or a strip light.
    n = 128
    r = np.random.default_rng(190)
    rgb = np.zeros((n, n, 3))
    for gy in range(0, n, 16):
        for gx in range(0, n, 16):
            sl = (slice(gy + 4, gy + 12), slice(gx + 4, gx + 12))
            rgb[sl] = (9, 11, 15)
            rgb[gy + 4, gx + 4:gx + 12] = (15, 17, 21)
            if r.random() < 0.18:
                col = np.array((255, 198, 118) if r.random() < 0.7 else (176, 204, 255)) * r.uniform(0.4, 1.0)
                top = 4 + int(r.choice([0, 0, 0, 2, 4]))
                rgb[gy + 4:gy + 12, gx + 4:gx + 12] = col * 0.3
                rgb[gy + top:gy + 12, gx + 4:gx + 12] = col
                rgb[gy + 10:gy + 12, gx + 4:gx + 12] = col * 0.7
            rgb[gy + 4:gy + 12, gx + 7:gx + 9] *= 0.45
    save(rgb, "office_windows.png")


PACKETS = [(206, 52, 44), (232, 188, 52), (52, 96, 170), (226, 222, 208), (62, 132, 74), (222, 122, 42),
           (142, 62, 112), (92, 158, 186), (176, 142, 96), (40, 44, 54), (210, 90, 110), (188, 200, 90)]


def shop_shelf():
    # One bay of shop shelving, 1.2 m wide and 1.7 m tall: rows of the same packet, facing front,
    # with gaps where something has sold out, price strips and shadows under each shelf.
    w, h = 192, 272
    r = np.random.default_rng(200)
    img = Image.new("RGB", (w, h), (92, 88, 80))
    d = ImageDraw.Draw(img)
    rows = 5
    rh = h // rows
    for row in range(rows):
        y0, y1 = row * rh, row * rh + rh - 9
        d.rectangle([3, y0, w - 4, y1], fill=(44, 41, 37))
        x = 6
        while x < w - 14:
            col = PACKETS[int(r.integers(0, len(PACKETS)))]
            pw, tall = int(r.integers(9, 20)), int(r.integers(22, rh - 12))
            tin = r.random() < 0.35
            for _ in range(int(r.integers(2, 5))):
                if x + pw > w - 6:
                    break
                if r.random() > 0.1:
                    top = y1 - tall
                    k = r.uniform(0.86, 1.05)
                    c = tuple(int(min(255, v * k)) for v in col)
                    d.rectangle([x, top, x + pw - 2, y1], fill=c)
                    d.line([x, top, x, y1], fill=tuple(int(v * 0.6) for v in c))
                    band = (236, 232, 220) if sum(col) < 420 else (52, 48, 60)
                    d.rectangle([x + 2, top + tall // 3, x + pw - 4, top + tall // 3 + max(3, tall // 5)], fill=band)
                    if tin:
                        d.line([x, top, x + pw - 2, top], fill=(206, 208, 210), width=2)
                x += pw
            x += int(r.integers(1, 4))
        d.rectangle([0, y1 + 1, w, y1 + 8], fill=(206, 204, 194))
        for t in range(8, w - 12, 26):
            d.rectangle([t, y1 + 3, t + 13, y1 + 7], fill=(246, 226, 84) if r.random() < 0.3 else (244, 244, 238))
        d.line([3, y0, w - 4, y0], fill=(20, 19, 18), width=3)
    save(np.array(img, float), "shop_shelf.png")


def shop_fridge():
    # Glass-fronted drinks fridges: two doors, bottles and cans, a lit header.
    w, h = 192, 256
    r = np.random.default_rng(210)
    img = Image.new("RGB", (w, h), (206, 210, 212))
    d = ImageDraw.Draw(img)
    d.rectangle([4, 4, w - 5, 34], fill=(36, 84, 158))
    centred(d, w, 9, "COLD DRINKS", fit("COLD DRINKS", w - 50, 20), (244, 246, 250))
    for door in range(2):
        x0 = 6 + door * 92
        d.rectangle([x0, 40, x0 + 87, h - 14], fill=(228, 238, 242))
        for row in range(5):
            y1 = 40 + (row + 1) * 39
            col = None
            for i in range(9):
                if i % 3 == 0:
                    col = PACKETS[int(r.integers(0, len(PACKETS)))]
                if r.random() < 0.08:
                    continue
                x = x0 + 4 + i * 9
                tall = 30 if row < 3 else 20
                d.rectangle([x, y1 - tall + 8, x + 6, y1 - 2], fill=col)
                d.rectangle([x + 2, y1 - tall + 2, x + 4, y1 - tall + 8], fill=tuple(int(v * 0.7) for v in col))
                d.rectangle([x, y1 - tall // 2, x + 6, y1 - tall // 2 + 5], fill=(238, 236, 228))
            d.line([x0, y1, x0 + 87, y1], fill=(150, 156, 160), width=2)
        d.rectangle([x0, 40, x0 + 87, h - 14], outline=(66, 70, 76), width=3)
        d.rectangle([x0 + (78 if door == 0 else 5), 120, x0 + (81 if door == 0 else 8), 170], fill=(150, 152, 156))
    d.rectangle([4, h - 12, w - 5, h - 3], fill=(60, 62, 66))
    save(np.array(img, float), "shop_fridge.png")


def store_sign():
    w, h = 384, 90
    img = Image.new("RGB", (w, h), (246, 241, 226))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, h - 1], outline=(28, 58, 138), width=5)
    f = fit("NITE STOP", 250, 58)
    d.text((19, 14), "NITE STOP", fill=(130, 14, 16), font=f)
    d.text((16, 11), "NITE STOP", fill=(204, 26, 24), font=f)
    d.rectangle([286, 0, w - 1, h - 1], fill=(28, 58, 138))
    d.text((300, 6), "24", fill=(246, 241, 226), font=font(50, "LiberationSans-Bold"))
    d.text((302, 56), "HOURS", fill=(246, 241, 226), font=fit("HOURS", 62, 22))
    a = np.array(img, float)
    # Tubes behind the plastic: brighter in two long bands.
    y = np.linspace(0, 1, h)[:, None, None]
    save(a * (0.84 + 0.16 * np.abs(np.sin(y * np.pi * 2))), "store_sign.png")


ALL = [asphalt, concrete, wood_desk, wall_panel, floor_lino, ceiling_tile, painted_metal, beige_plastic,
       bark, leaves, pine, grass, brick, chainlink, paint_worn, keyboard, paper_log, clock_face, calendar,
       lot_sign, corkboard, poster_safety, poster_missing, sheet_rota, sign_nosmoking, sign_exit, window_lit,
       shop_shelf, shop_fridge, store_sign]

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
            f()
