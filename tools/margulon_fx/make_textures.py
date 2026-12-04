"""Procedural VFX textures for Margulon (characters/margulon/fx/). Run: python3 make_textures.py <out_dir>

Everything here is painted from noise, deterministic (fixed seeds), so the textures can be regenerated and tweaked.
Most textures are white/greyscale with alpha and get tinted in Godot; the fire flipbook and the muzzle flashes carry
their own colour because a fire's colour ramp is the whole look.

  fire.webp     8x4 flipbook (32 frames, 128 px) of a rolling fireball: white-hot core -> orange -> red -> soot
  smoke.png     4x2 atlas (8 variants, 128 px) of lit billowy smoke puffs (white, lit from the upper left)
  flare.png     128 px four-point star flare with a soft core (white)
  streak.png    16x64 soft vertical streak (for velocity-aligned sparks, white)
  flash.png     4x1 atlas (128x128 each) of side-view muzzle flashes pointing right (coloured, additive)
  sigil.png     512 px arcane circle: rings, rune band, hexagram (white, tinted violet/gold in game)
  runes.png     8x1 atlas (48 px) of single rune glyphs (white)
  scorch.png    256 px burnt ground decal (dark, alpha)
  ring.png      256 px shockwave ring with a soft inner wake (white)
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
os.makedirs(OUT, exist_ok=True)


# ------------------------------------------------------------------ noise ---

def _grad_noise(shape, freq, rng):
    """Tileable-ish smooth gradient noise in [-1, 1] at `freq` cells across."""
    h, w = shape
    gx = rng.normal(size=(freq + 1, freq + 1))
    gy = rng.normal(size=(freq + 1, freq + 1))
    n = np.sqrt(gx * gx + gy * gy) + 1e-9
    gx /= n
    gy /= n
    ys, xs = np.mgrid[0:h, 0:w]
    fx = xs / w * freq
    fy = ys / h * freq
    x0 = np.floor(fx).astype(int)
    y0 = np.floor(fy).astype(int)
    tx = fx - x0
    ty = fy - y0

    def dot(ix, iy, dx, dy):
        return gx[iy, ix] * dx + gy[iy, ix] * dy

    n00 = dot(x0, y0, tx, ty)
    n10 = dot(x0 + 1, y0, tx - 1, ty)
    n01 = dot(x0, y0 + 1, tx, ty - 1)
    n11 = dot(x0 + 1, y0 + 1, tx - 1, ty - 1)
    sx = tx * tx * tx * (tx * (tx * 6 - 15) + 10)
    sy = ty * ty * ty * (ty * (ty * 6 - 15) + 10)
    a = n00 + (n10 - n00) * sx
    b = n01 + (n11 - n01) * sx
    return (a + (b - a) * sy) * 1.4


def fbm(shape, base, octaves, seed, gain=0.5):
    rng = np.random.default_rng(seed)
    total = np.zeros(shape)
    amp = 1.0
    norm = 0.0
    f = base
    for _ in range(octaves):
        total += amp * _grad_noise(shape, f, rng)
        norm += amp
        amp *= gain
        f *= 2
    return total / norm


def sample(img, x, y):
    """Bilinear sample of a 2D array at float pixel coords (clamped)."""
    h, w = img.shape
    x = np.clip(x, 0, w - 1.001)
    y = np.clip(y, 0, h - 1.001)
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    tx = x - x0
    ty = y - y0
    a = img[y0, x0] * (1 - tx) + img[y0, x0 + 1] * tx
    b = img[y0 + 1, x0] * (1 - tx) + img[y0 + 1, x0 + 1] * tx
    return a * (1 - ty) + b * ty


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def to_img(rgba):
    return Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def ramp(t, stops):
    """stops: [(pos, (r,g,b))] -> colour array for t (any shape)."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    ps = [s[0] for s in stops]
    for c in range(3):
        out[..., c] = np.interp(t, ps, [s[1][c] for s in stops])
    return out


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


# ------------------------------------------------------------- fireball ---

def fire_flipbook():
    S = 128
    cols, rows = 8, 4
    frames = cols * rows
    big = 256  # noise field resolution
    warp_a = fbm((big, big), 3, 5, 11)
    warp_b = fbm((big, big), 3, 5, 12)
    detail = fbm((big, big), 4, 6, 13, 0.55)
    billow = np.abs(fbm((big, big), 5, 5, 14))
    sheet = np.zeros((S * rows, S * cols, 4))
    ys, xs = np.mgrid[0:S, 0:S]
    cx = (xs - S / 2 + 0.5) / (S / 2)
    cy = (ys - S / 2 + 0.5) / (S / 2)
    fire_stops = [
        (0.00, hexc("#1a1210")),
        (0.18, hexc("#3a1e14")),
        (0.34, hexc("#8c2a0a")),
        (0.50, hexc("#e0520e")),
        (0.66, hexc("#ff8a1e")),
        (0.80, hexc("#ffc45a")),
        (0.92, hexc("#fff0b8")),
        (1.00, hexc("#ffffff")),
    ]
    for f in range(frames):
        t = f / (frames - 1)
        grow = 0.78 + 0.3 * (1 - (1 - t) ** 2.5)          # expands fast, then settles
        rise = t * 0.08                                     # the ball lifts a little as it cools
        px = cx
        py = cy + rise
        # rolling: sample the noise along a slowly rotating, expanding frame
        ang = t * 0.9
        rx = px * math.cos(ang) - py * math.sin(ang)
        ry = px * math.sin(ang) + py * math.cos(ang)
        u = (rx * 0.45 + 0.5) * (big - 1)
        v = (ry * 0.45 + 0.5) * (big - 1)
        wa = sample(warp_a, u, v)
        wb = sample(warp_b, u, v)
        u2 = u + wa * 38 * (0.6 + t)
        v2 = v + wb * 38 * (0.6 + t) - t * 30
        n = sample(detail, u2, v2)
        bl = sample(billow, u2 * 0.8, v2 * 0.8)
        r = np.sqrt(px * px + py * py)
        edge = r / grow + n * 0.4 + bl * 0.25 - 0.12
        dens = 1 - smoothstep(0.7, 1.02, edge)
        # temperature: hot core that burns out over time; cooler, sooty edge
        heat = (1 - smoothstep(0.0, 1.0, edge)) * (1.3 - t * 1.15) + n * 0.2
        heat = np.clip(heat, 0, 1)
        # self-shadowing for the smoky part: lighter toward the upper left
        lit = np.clip(0.55 + 0.45 * (-(px + py) * 0.6 + (bl - 0.3)), 0.25, 1.0)
        col = ramp(heat, fire_stops)
        smoke_col = np.stack([lit * 0.34, lit * 0.29, lit * 0.26], -1)
        hot_mix = smoothstep(0.05, 0.3, heat + (1 - t) * 0.12)[..., None]
        col = smoke_col * (1 - hot_mix) + col * hot_mix
        alpha = dens * np.clip(1.15 - t * 0.55, 0, 1)
        alpha *= np.clip(1.0 - smoothstep(0.82, 1.0, t) * 1.0, 0, 1) * 0.6 + 0.4 * (1 - smoothstep(0.75, 1.0, t))
        fr, fc = divmod(f, cols)
        sheet[fr * S:(fr + 1) * S, fc * S:(fc + 1) * S, :3] = col
        sheet[fr * S:(fr + 1) * S, fc * S:(fc + 1) * S, 3] = alpha
    # lossy WebP: a soft painted flipbook loses nothing visible at q92 and is 4x smaller than PNG
    to_img(sheet).save(os.path.join(OUT, "fire.webp"), "WEBP", quality=92, method=6)


# ---------------------------------------------------------------- smoke ---

def smoke_atlas():
    S = 128
    cols, rows = 4, 2
    sheet = np.zeros((S * rows, S * cols, 4))
    ys, xs = np.mgrid[0:S, 0:S]
    cx = (xs - S / 2 + 0.5) / (S / 2)
    cy = (ys - S / 2 + 0.5) / (S / 2)
    for i in range(cols * rows):
        rng = np.random.default_rng(100 + i)
        n = fbm((S, S), 3, 5, 200 + i, 0.55)
        bil = np.abs(fbm((S, S), 4, 4, 300 + i))
        # 7-11 sphere lobes, each lit on its own and painted back to front, so the puff has the soft internal
        # creases of a cumulus (League-style stylised smoke) instead of one flat blob. Edges are noise-warped.
        wx = cx + n * 0.16
        wy = cy + fbm((S, S), 3, 5, 250 + i, 0.55) * 0.16
        L = np.array([-0.55, -0.62, 0.56])
        L /= np.linalg.norm(L)
        col = np.zeros((S, S))
        acc = np.zeros((S, S))
        lobes = []
        for _ in range(rng.integers(7, 12)):
            ox, oy = rng.uniform(-0.36, 0.36, 2)
            if ox * ox + oy * oy > 0.16:
                ox, oy = ox * 0.7, oy * 0.7
            lobes.append((oy, ox, rng.uniform(0.2, 0.36)))
        lobes.sort()   # top (far) first, bottom (near) last
        for oy, ox, rr in lobes:
            dx = (wx - ox) / rr
            dy = (wy - oy) / rr
            d2 = dx * dx + dy * dy
            nz = np.sqrt(np.clip(1 - d2, 0, 1))
            lam = np.clip(dx * L[0] + dy * L[1] + nz * L[2], 0, 1)
            shade = 0.5 + 0.5 * lam + bil * 0.06
            la = smoothstep(1.0, 0.72, np.sqrt(d2)) * (0.82 + 0.18 * n)
            col = col * (1 - la) + shade * la
            acc = acc * (1 - la) + la
        light = np.where(acc > 1e-4, col, 0.0)
        r = np.sqrt(cx * cx + cy * cy)
        dens = acc * (1 - smoothstep(0.8, 1.0, r))
        fr, fc = divmod(i, cols)
        sl = (slice(fr * S, (fr + 1) * S), slice(fc * S, (fc + 1) * S))
        sheet[sl[0], sl[1], 0] = light
        sheet[sl[0], sl[1], 1] = light
        sheet[sl[0], sl[1], 2] = light
        sheet[sl[0], sl[1], 3] = dens
    to_img(sheet).save(os.path.join(OUT, "smoke.png"), optimize=True)


def dust_atlas():
    S = 96
    sheet = np.zeros((S, S * 4, 4))
    ys, xs = np.mgrid[0:S, 0:S]
    cx = (xs - S / 2 + 0.5) / (S / 2)
    cy = (ys - S / 2 + 0.5) / (S / 2)
    for i in range(4):
        n = fbm((S, S), 3, 5, 400 + i, 0.6)
        r = np.sqrt(cx * cx + cy * cy)
        a = (1 - smoothstep(0.25, 1.0, r + n * 0.35)) * (0.75 + 0.25 * n)
        sh = 0.85 + 0.15 * np.clip(-cy, -1, 1)
        sheet[:, i * S:(i + 1) * S, 0] = sh
        sheet[:, i * S:(i + 1) * S, 1] = sh
        sheet[:, i * S:(i + 1) * S, 2] = sh
        sheet[:, i * S:(i + 1) * S, 3] = np.clip(a, 0, 1)
    to_img(sheet).save(os.path.join(OUT, "dust.png"), optimize=True)


# ---------------------------------------------------------- glow shapes ---

def flare():
    S = 128
    ys, xs = np.mgrid[0:S, 0:S]
    x = (xs - S / 2 + 0.5) / (S / 2)
    y = (ys - S / 2 + 0.5) / (S / 2)
    r = np.sqrt(x * x + y * y)
    core = np.exp(-(r / 0.17) ** 2)
    halo = np.exp(-(r / 0.42) ** 2) * 0.35
    spike_h = np.exp(-(y / 0.035) ** 2) * np.clip(1 - np.abs(x), 0, 1) ** 2.2
    spike_v = np.exp(-(x / 0.035) ** 2) * np.clip(1 - np.abs(y), 0, 1) ** 2.2
    d1 = (x + y) / math.sqrt(2)
    d2 = (x - y) / math.sqrt(2)
    spike_d = (np.exp(-(d1 / 0.03) ** 2) * np.clip(1 - np.abs(d2) * 1.8, 0, 1) ** 2 +
               np.exp(-(d2 / 0.03) ** 2) * np.clip(1 - np.abs(d1) * 1.8, 0, 1) ** 2) * 0.45
    a = np.clip(core + halo + spike_h + spike_v + spike_d, 0, 1)
    img = np.ones((S, S, 4))
    img[..., 3] = a
    to_img(img).save(os.path.join(OUT, "flare.png"), optimize=True)


def streak():
    W, H = 16, 64
    ys, xs = np.mgrid[0:H, 0:W]
    x = (xs - W / 2 + 0.5) / (W / 2)
    y = (ys - H / 2 + 0.5) / (H / 2)
    a = np.exp(-(x / 0.45) ** 2) * np.clip(1 - np.abs(y), 0, 1) ** 1.3
    a += np.exp(-(x / 0.18) ** 2) * np.clip(1 - np.abs(y) * 1.3, 0, 1) ** 2 * 0.6
    img = np.ones((H, W, 4))
    img[..., 3] = np.clip(a, 0, 1)
    to_img(img).save(os.path.join(OUT, "streak.png"), optimize=True)


def muzzle_flashes():
    """Minigun muzzle flashes pointing right (+x), coloured: a white-hot core with 3-5 sharp prongs (a forward one,
    the longest, and side prongs swept forward), different on every variant so consecutive shots never repeat."""
    S = 128
    sheet = np.zeros((S, S * 4, 4))
    ys, xs = np.mgrid[0:S, 0:S]
    cx0 = 30.0
    x = (xs - cx0) / (S - cx0)
    y = (ys - S / 2 + 0.5) / (S - cx0)
    stops = [(0.0, hexc("#b33a0a")), (0.3, hexc("#ff7a1a")), (0.55, hexc("#ffc060")), (0.8, hexc("#fff2c4")), (1.0, (1, 1, 1))]
    for i in range(4):
        rng = np.random.default_rng(510 + i)
        n = fbm((S, S), 5, 3, 610 + i)
        prongs = [(rng.uniform(-0.08, 0.08), rng.uniform(0.85, 1.0), rng.uniform(0.13, 0.17))]
        for k in range(rng.integers(2, 5)):
            side = 1 if k % 2 == 0 else -1
            prongs.append((side * rng.uniform(0.5, 1.25), rng.uniform(0.32, 0.6), rng.uniform(0.09, 0.13)))
        heat = np.zeros_like(x)
        for ang, ln, wd in prongs:
            dx, dy = math.cos(ang), math.sin(ang)
            along = x * dx + y * dy
            across = np.abs(-x * dy + y * dx)
            u = np.clip(along / ln, 0, 1)
            half = wd * (1 - u) ** 1.3 + 0.004   # a tapered blade
            blade = (along > -0.02) * np.clip(1 - across / half, 0, 1) * (along < ln)
            heat = np.maximum(heat, blade * (1 - u * 0.55))
        r = np.sqrt(x * x + y * y)
        core = np.exp(-(r / 0.17) ** 2)
        heat = np.clip(np.maximum(heat, core) + n * 0.08 * heat, 0, 1)
        a = np.clip(heat * 1.6, 0, 1)
        sheet[:, i * S:(i + 1) * S, :3] = ramp(heat, stops)
        sheet[:, i * S:(i + 1) * S, 3] = a
    to_img(sheet).save(os.path.join(OUT, "flash.png"), optimize=True)


def shock_ring():
    S = 256
    ys, xs = np.mgrid[0:S, 0:S]
    x = (xs - S / 2 + 0.5) / (S / 2)
    y = (ys - S / 2 + 0.5) / (S / 2)
    r = np.sqrt(x * x + y * y)
    n = fbm((S, S), 6, 4, 700)
    edge = np.exp(-((r - 0.93) / 0.035) ** 2)
    wake = np.clip((r - 0.45) / 0.48, 0, 1) ** 3 * (r < 0.95) * 0.5 * (0.7 + 0.6 * n)
    a = np.clip(edge + wake, 0, 1) * (r < 1.0)
    img = np.ones((S, S, 4))
    img[..., 3] = a
    to_img(img).save(os.path.join(OUT, "ring.png"), optimize=True)


def scorch():
    S = 256
    ys, xs = np.mgrid[0:S, 0:S]
    x = (xs - S / 2 + 0.5) / (S / 2)
    y = (ys - S / 2 + 0.5) / (S / 2)
    r = np.sqrt(x * x + y * y)
    th = np.arctan2(y, x)
    n = fbm((S, S), 4, 6, 800, 0.55)
    rays = np.zeros_like(r)
    rng = np.random.default_rng(801)
    for _ in range(26):   # radial blast streaks
        a0 = rng.uniform(-math.pi, math.pi)
        wdt = rng.uniform(0.04, 0.12)
        ln = rng.uniform(0.6, 1.0)
        d = np.angle(np.exp(1j * (th - a0)))
        rays = np.maximum(rays, np.exp(-(d / wdt) ** 2) * np.clip(1 - r / ln, 0, 1))
    body = 1 - smoothstep(0.35, 0.8, r + n * 0.25)
    a = np.clip(body * 0.85 + rays * 0.55 * (r > 0.25), 0, 1) * (0.75 + 0.25 * n)
    a *= 1 - smoothstep(0.85, 1.0, r)
    v = 0.05 + 0.1 * np.clip(r, 0, 1) + n * 0.03
    img = np.zeros((S, S, 4))
    img[..., 0] = v * 1.1
    img[..., 1] = v * 0.9
    img[..., 2] = v * 0.75
    img[..., 3] = a
    to_img(img).save(os.path.join(OUT, "scorch.png"), optimize=True)


# ---------------------------------------------------------------- arcane ---

GLYPHS = [
    # an invented rune alphabet, angular like engraved sigils, with gun bits worked in (bullets, sight rings,
    # crosshairs, chevrons). No Latin letters. Each: polylines in a unit box; ("o", cx, cy, r) = a small ring,
    # ("b", x0, y0, x1, y1) = a bullet (a capsule with a pointed tip).
    [("b", 0.5, 0.95, 0.5, 0.1), [(0.2, 0.62), (0.5, 0.45), (0.8, 0.62)]],
    [("o", 0.5, 0.5, 0.26), [(0.5, 0.05), (0.5, 0.28)], [(0.5, 0.72), (0.5, 0.95)], [(0.05, 0.5), (0.28, 0.5)]],
    [[(0.15, 0.2), (0.5, 0.05), (0.85, 0.2)], [(0.5, 0.05), (0.5, 0.95)], [(0.2, 0.75), (0.5, 0.6), (0.8, 0.75)]],
    [("b", 0.25, 0.9, 0.25, 0.2), ("b", 0.75, 0.9, 0.75, 0.2), [(0.1, 0.55), (0.9, 0.55)]],
    [[(0.5, 0.05), (0.9, 0.5), (0.5, 0.95), (0.1, 0.5), (0.5, 0.05)], ("o", 0.5, 0.5, 0.08)],
    [[(0.15, 0.85), (0.5, 0.15), (0.85, 0.85)], [(0.3, 0.95), (0.5, 0.55), (0.7, 0.95)]],
    [("o", 0.5, 0.3, 0.2), [(0.2, 0.95), (0.5, 0.62), (0.8, 0.95)]],
    [[(0.1, 0.3), (0.35, 0.5), (0.1, 0.7)], [(0.45, 0.3), (0.7, 0.5), (0.45, 0.7)], [(0.8, 0.1), (0.8, 0.9)]],
]


def _glyph(draw, gi, ox, oy, size, width):
    W = (255, 255, 255, 255)
    for item in GLYPHS[gi % len(GLYPHS)]:
        if isinstance(item, tuple) and item[0] == "o":
            _, cx, cy, r = item
            draw.ellipse([ox + (cx - r) * size, oy + (cy - r) * size, ox + (cx + r) * size, oy + (cy + r) * size],
                         outline=W, width=width)
        elif isinstance(item, tuple) and item[0] == "b":
            _, x0, y0, x1, y1 = item
            L = math.hypot(x1 - x0, y1 - y0)
            ux, uy = (x1 - x0) / L, (y1 - y0) / L
            px, py = -uy, ux
            hw = 0.09
            body = L * 0.7
            pts = [(x0 + px * hw, y0 + py * hw), (x0 + ux * body + px * hw, y0 + uy * body + py * hw), (x1, y1),
                   (x0 + ux * body - px * hw, y0 + uy * body - py * hw), (x0 - px * hw, y0 - py * hw)]
            draw.polygon([(ox + a * size, oy + b * size) for a, b in pts], outline=W, width=max(1, width * 2 // 3))
            draw.line([(ox + (x0 + ux * body * 0.25 - px * hw) * size, oy + (y0 + uy * body * 0.25 - py * hw) * size),
                       (ox + (x0 + ux * body * 0.25 + px * hw) * size, oy + (y0 + uy * body * 0.25 + py * hw) * size)],
                      fill=W, width=max(1, width // 2))
        else:
            pts = [(ox + px * size, oy + py * size) for px, py in item]
            draw.line(pts, fill=W, width=width, joint="curve")


def runes():
    S = 48
    sc = 4
    big = Image.new("RGBA", (S * 8 * sc, S * sc), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for i in range(8):
        _glyph(d, i, i * S * sc + S * sc * 0.18, S * sc * 0.18, S * sc * 0.64, int(3.2 * sc))
    small = big.resize((S * 8, S), Image.LANCZOS)
    glow = small.filter(ImageFilter.GaussianBlur(2.2))
    out = Image.alpha_composite(_alpha_scale(glow, 0.8), small)
    out.save(os.path.join(OUT, "runes.png"), optimize=True)


def _alpha_scale(im, k):
    a = np.array(im).astype(np.float32)
    a[..., 3] *= k
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def sigil():
    S = 512
    sc = 2
    N = S * sc
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2

    def circle(r, w):
        d.ellipse([c - r, c - r, c + r, c + r], outline=(255, 255, 255, 255), width=w)

    circle(N * 0.49, int(5 * sc))
    circle(N * 0.465, int(2 * sc))
    circle(N * 0.36, int(2 * sc))
    circle(N * 0.335, int(4 * sc))
    circle(N * 0.11, int(3 * sc))
    # tick marks between the outer rings
    for i in range(96):
        a = i / 96 * math.tau
        r0, r1 = N * 0.465, N * (0.455 if i % 4 else 0.44)
        d.line([(c + math.cos(a) * r0, c + math.sin(a) * r0), (c + math.cos(a) * r1, c + math.sin(a) * r1)],
               fill=(255, 255, 255, 255), width=int(2 * sc))
    # the rune band
    count = 18
    for i in range(count):
        a = i / count * math.tau
        gs = N * 0.07
        gx = c + math.cos(a) * N * 0.4 - gs / 2
        gy = c + math.sin(a) * N * 0.4 - gs / 2
        g = Image.new("RGBA", (int(gs * 1.6), int(gs * 1.6)), (0, 0, 0, 0))
        gd = ImageDraw.Draw(g)
        _glyph(gd, (i * 5) % 8, gs * 0.3, gs * 0.3, gs, int(3 * sc))
        g = g.rotate(-math.degrees(a) - 90, resample=Image.BICUBIC)
        im.alpha_composite(g, (int(gx - gs * 0.3), int(gy - gs * 0.3)))
    # inner geometry: a gun sight. Crosshair lines with a gap at the centre, mil-dot range marks along them,
    # a centre dot, four chevrons pointing in, and a thin inner range ring with ticks.
    w3 = int(3 * sc)
    R = N * 0.33
    gap = N * 0.06
    for ang in (0, math.pi / 2, math.pi, 3 * math.pi / 2):
        dx, dy = math.cos(ang), math.sin(ang)
        d.line([(c + dx * gap, c + dy * gap), (c + dx * R, c + dy * R)], fill=(255, 255, 255, 255), width=w3)
        for k in range(1, 5):   # mil dots
            q = gap + (R - gap) * k / 5
            rr = N * (0.009 if k % 2 else 0.013)
            d.ellipse([c + dx * q - rr, c + dy * q - rr, c + dx * q + rr, c + dy * q + rr], fill=(255, 255, 255, 255))
        # a chevron pointing inward on each diagonal
        a2 = ang + math.pi / 4
        ex, ey = math.cos(a2), math.sin(a2)
        tip = N * 0.2
        side = N * 0.035
        bx, by = c + ex * (tip + side * 1.6), c + ey * (tip + side * 1.6)
        d.line([(bx - ey * side * 1.2 + ex * side, by + ex * side * 1.2 + ey * side), (c + ex * tip, c + ey * tip),
                (bx + ey * side * 1.2 + ex * side, by - ex * side * 1.2 + ey * side)], fill=(255, 255, 255, 255), width=w3)
    rr = N * 0.022
    d.ellipse([c - rr, c - rr, c + rr, c + rr], fill=(255, 255, 255, 255))
    for i in range(48):
        a = i / 48 * math.tau
        r0, r1 = N * 0.11, N * (0.125 if i % 4 else 0.14)
        d.line([(c + math.cos(a) * r0, c + math.sin(a) * r0), (c + math.cos(a) * r1, c + math.sin(a) * r1)],
               fill=(255, 255, 255, 255), width=int(2 * sc))
    small = im.resize((S, S), Image.LANCZOS)
    glow = small.filter(ImageFilter.GaussianBlur(5))
    out = Image.alpha_composite(_alpha_scale(glow, 0.9), small)
    out.save(os.path.join(OUT, "sigil.png"), optimize=True)


if __name__ == "__main__":
    fire_flipbook()
    smoke_atlas()
    flare()
    streak()
    muzzle_flashes()
    shock_ring()
    scorch()
    runes()
    sigil()
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)))
