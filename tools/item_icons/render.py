"""Renders every item icon to items/icons/<id>.webp and a preview sheet.

  python3 tools/item_icons/render.py [repo_root] [--only id,id] [--sheet out.png]

The art is original: each item gets an object (shapes.py), a backdrop mood and
optional effects, chosen in specs.py from the item's name, stats and theme.
"""
import math
import os
import sys
import json
import random

import cairo
import numpy as np
from PIL import Image, ImageFilter, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from draw import *  # noqa
import shapes
from specs import SPECS, BG

BIG = 512
# long diagonal objects read too thin at the shared 0.86, so they are drawn larger
SHAPE_SCALE = {"sword": 1.12, "scimitar": 1.1, "dagger": 1.32, "twin_daggers": 1.1, "spear": 1.08, "staff": 1.1,
               "wand": 1.22, "rod": 1.1, "scythe": 1.02, "axe": 0.9, "hammer": 0.95, "pickaxe": 0.95, "bow": 0.98,
               "chainsword": 1.08, "whip": 0.95, "jaw": 0.95}
OUT = 128


def surface():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, BIG, BIG)
    c = cairo.Context(s)
    c.scale(BIG / 100.0, BIG / 100.0)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def to_np(s):
    s.flush()
    a = np.ndarray((BIG, BIG, 4), np.uint8, buffer=s.get_data()).copy()
    # cairo is premultiplied BGRA
    rgba = a[..., [2, 1, 0, 3]].astype(np.float32) / 255.0
    al = rgba[..., 3:4]
    rgb = np.where(al > 0, rgba[..., :3] / np.maximum(al, 1e-6), 0)
    return np.concatenate([np.clip(rgb, 0, 1), al], axis=-1)


def over(dst, src):
    a = src[..., 3:4]
    out = dst.copy()
    out[..., :3] = src[..., :3] * a + dst[..., :3] * (1 - a)
    out[..., 3:4] = a + dst[..., 3:4] * (1 - a)
    return out


def add(dst, src, k=1.0):
    out = dst.copy()
    out[..., :3] = np.clip(dst[..., :3] + src[..., :3] * src[..., 3:4] * k, 0, 1)
    return out


def blur_alpha(arr, radius):
    im = Image.fromarray((arr[..., 3] * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(radius))
    return np.asarray(im).astype(np.float32) / 255.0


def background(bgname, seed):
    top, bot, acc = BG[bgname]
    s, c = surface()
    c.rectangle(0, 0, 100, 100)
    c.set_source(rad(c, 50, 42, 2, 78, [(0, lt(top, 0.12)), (0.45, top), (1, bot)]))
    c.fill()
    # soft painterly light streaks
    rnd = random.Random(seed)
    for i in range(7):
        x = rnd.uniform(-10, 110)
        w = rnd.uniform(6, 18)
        c.save()
        rotate_about(c, -0.6)
        c.rectangle(x, -40, w, 180)
        c.set_source(lin(c, x, 0, x + w, 0, [(0, acc, 0), (0.5, acc, rnd.uniform(0.04, 0.1)), (1, acc, 0)]))
        c.fill()
        c.restore()
    # motes
    for i in range(14):
        x, y, r = rnd.uniform(5, 95), rnd.uniform(5, 95), rnd.uniform(0.5, 1.6)
        glow(c, x, y, r * 2.5, acc, rnd.uniform(0.15, 0.45))
    return to_np(s)


def fx_layer(kind, col, front, seed):
    s, c = surface()
    rnd = random.Random(seed * 7 + (1 if front else 0))
    if kind is None:
        return to_np(s)
    if not front:
        if kind in ("fire", "blood", "chem", "holy", "arcane", "void", "frost", "nature", "storm", "shadow", "water", "sun"):
            glow(c, 50, 50, 46, col, 0.55)
        if kind == "fire":
            for i in range(9):
                x = rnd.uniform(18, 82)
                h = rnd.uniform(18, 34)
                c.move_to(x - 7, 96)
                c.curve_to(x - 9, 96 - h * 0.6, x + 2, 96 - h * 0.7, x, 96 - h - 20)
                c.curve_to(x + 6, 96 - h * 0.6, x + 9, 96 - h * 0.3, x + 7, 96)
                c.close_path()
                c.set_source(lin(c, 0, 96 - h - 20, 0, 96, [(0, lt(col, 0.4), 0.0), (0.5, col, 0.45), (1, dk(col, 0.2), 0.7)]))
                c.fill()
        elif kind == "sun":
            for i in range(16):
                ang = i * math.pi / 8
                poly(c, [(50 + 10 * math.cos(ang - 0.08), 50 + 10 * math.sin(ang - 0.08)),
                         (50 + 60 * math.cos(ang), 50 + 60 * math.sin(ang)),
                         (50 + 10 * math.cos(ang + 0.08), 50 + 10 * math.sin(ang + 0.08))])
                c.set_source_rgba(*col, 0.22)
                c.fill()
        elif kind in ("void", "shadow"):
            for i in range(5):
                c.new_sub_path()
                c.arc(50, 50, 18 + i * 7, rnd.uniform(0, 6), rnd.uniform(0, 6) + 2.4)
                c.set_line_width(2.4 - i * 0.3)
                c.set_source_rgba(*col, 0.5 - i * 0.07)
                c.stroke()
        elif kind == "frost":
            for i in range(7):
                x = rnd.uniform(8, 92)
                y = rnd.uniform(60, 92)
                h = rnd.uniform(10, 24)
                poly(c, [(x - 3, y), (x, y - h), (x + 3, y)])
                c.set_source_rgba(*lt(col, 0.3), 0.5)
                c.fill()
        elif kind == "storm":
            for i in range(3):
                x = rnd.uniform(15, 85)
                pts = [(x, 4)]
                for k in range(6):
                    pts.append((pts[-1][0] + rnd.uniform(-8, 8), pts[-1][1] + 15))
                c.move_to(*pts[0])
                for q in pts[1:]:
                    c.line_to(*q)
                c.set_line_width(2.6)
                c.set_source_rgba(*col, 0.35)
                c.stroke_preserve()
                c.set_line_width(0.9)
                c.set_source_rgba(*lt(col, 0.7), 0.8)
                c.stroke()
        elif kind == "nature":
            for i in range(6):
                c.save()
                c.translate(rnd.uniform(8, 92), rnd.uniform(8, 92))
                c.rotate(rnd.uniform(0, 6.3))
                c.move_to(0, -6)
                c.curve_to(5, -2, 5, 2, 0, 6)
                c.curve_to(-5, 2, -5, -2, 0, -6)
                c.restore()
                c.set_source_rgba(*col, 0.45)
                c.fill()
        elif kind == "blood":
            for i in range(6):
                x, y = rnd.uniform(10, 90), rnd.uniform(10, 90)
                c.new_sub_path()
                c.arc(x, y, rnd.uniform(1.5, 4), 0, 6.3)
                c.set_source_rgba(*col, 0.55)
                c.fill()
    else:
        if kind == "blood":
            for i in range(3):
                x, y = rnd.uniform(40, 64), rnd.uniform(30, 55)
                c.move_to(x, y)
                c.curve_to(x - 2.5, y + 6, x - 2.5, y + 10, x, y + 11)
                c.curve_to(x + 2.5, y + 10, x + 2.5, y + 6, x, y)
                c.set_source_rgba(*col, 0.95)
                c.fill_preserve()
                c.set_line_width(0.8)
                c.set_source_rgba(*OUTLINE, 0.8)
                c.stroke()
        if kind in ("fire",):
            for i in range(10):
                glow(c, rnd.uniform(15, 85), rnd.uniform(15, 85), rnd.uniform(1.2, 2.4), lt(col, 0.3), 0.9)
        if kind in ("frost", "holy", "arcane", "sparkle", "sun", "water"):
            for i in range(4):
                sparkle(c, rnd.uniform(14, 86), rnd.uniform(14, 86), rnd.uniform(2.5, 4.5), col, 0.9)
        if kind == "storm":
            for i in range(2):
                x, y = rnd.uniform(20, 80), rnd.uniform(20, 80)
                pts = [(x, y)]
                for k in range(4):
                    pts.append((pts[-1][0] + rnd.uniform(-6, 6), pts[-1][1] + rnd.uniform(3, 7)))
                c.move_to(*pts[0])
                for q in pts[1:]:
                    c.line_to(*q)
                c.set_line_width(1.0)
                c.set_source_rgba(*lt(col, 0.7), 0.9)
                c.stroke()
        if kind in ("chem",):
            for i in range(6):
                x, y, r = rnd.uniform(15, 85), rnd.uniform(15, 85), rnd.uniform(1.2, 3)
                c.new_sub_path()
                c.arc(x, y, r, 0, 6.3)
                c.set_source_rgba(*lt(col, 0.3), 0.7)
                c.fill_preserve()
                c.set_line_width(0.5)
                c.set_source_rgba(*lt(col, 0.7), 0.9)
                c.stroke()
        if kind in ("void", "shadow"):
            for i in range(6):
                glow(c, rnd.uniform(15, 85), rnd.uniform(15, 85), rnd.uniform(1.5, 3), lt(col, 0.2), 0.9)
    return to_np(s)


def render(item_id):
    spec = SPECS[item_id]
    shape, bgname, fx, params = spec
    seed = sum(ord(ch) * (i + 1) for i, ch in enumerate(item_id))
    bgcol = BG[bgname]
    glowcol = params.get("glow", bgcol[2])
    fxcol = params.get("fxc", glowcol)

    img = background(bgname, seed)
    img = over(img, fx_layer(fx, fxcol, False, seed))

    s, c = surface()
    # object fills ~76% of the tile
    c.translate(50, 50)
    sc = params.get("scale", SHAPE_SCALE.get(shape, 0.86))
    c.scale(sc, sc)
    c.translate(-50, -50 + params.get("dy", 0))
    shapes.SHAPES[shape](c, params)
    obj = to_np(s)

    # rim glow behind the object, then a soft drop shadow
    a = blur_alpha(obj, BIG * 0.03)
    g = np.zeros_like(obj)
    g[..., :3] = glowcol
    g[..., 3] = np.clip(a * 1.25, 0, 1) * 0.85
    img = add(img, g, 1.0)
    sh = np.roll(np.roll(blur_alpha(obj, BIG * 0.012), int(BIG * 0.018), 0), int(BIG * 0.012), 1)
    shadow = np.zeros_like(obj)
    shadow[..., 3] = sh * 0.6
    img = over(img, shadow)
    img = over(img, obj)
    img = over(img, fx_layer(fx, fxcol, True, seed))

    # vignette + faint grain for a painted finish
    yy, xx = np.mgrid[0:BIG, 0:BIG] / BIG - 0.5
    vig = 1 - np.clip((np.sqrt(xx ** 2 + yy ** 2) - 0.36) * 1.6, 0, 0.55)
    img[..., :3] *= vig[..., None]
    rng = np.random.default_rng(seed)
    img[..., :3] = np.clip(img[..., :3] + rng.normal(0, 0.012, img[..., :3].shape), 0, 1)
    img[..., 3] = 1.0

    im = Image.fromarray((img * 255).astype(np.uint8), "RGBA").convert("RGB")
    im = im.resize((OUT, OUT), Image.LANCZOS)
    im = im.filter(ImageFilter.UnsharpMask(radius=1.0, percent=60, threshold=1))
    return im


def sheet(ids, path, cols=14, cell=OUT, names=None):
    pad = 26
    rows = (len(ids) + cols - 1) // cols
    W = cols * (cell + 10) + 10
    H = rows * (cell + pad + 10) + 10
    sh = Image.new("RGB", (W, H), (14, 14, 20))
    d = ImageDraw.Draw(sh)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
    for i, iid in enumerate(ids):
        x = 10 + (i % cols) * (cell + 10)
        y = 10 + (i // cols) * (cell + pad + 10)
        sh.paste(Image.open(icon_path(iid)).convert("RGB"), (x, y))
        label = (names or {}).get(iid, iid)
        if len(label) > 20:
            label = label[:19] + "."
        d.text((x + cell / 2, y + cell + 4), label, fill=(220, 214, 196), font=font, anchor="mt")
    sh.save(path)


ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def icon_path(iid):
    return os.path.join(ROOT, "items", "icons", iid + ".webp")


def _save(iid):
    render(iid).save(icon_path(iid), "WEBP", quality=92, method=6)


def main():
    args = sys.argv[1:]
    only = None
    sheet_path = None
    if "--only" in args:
        only = args[args.index("--only") + 1].split(",")
    if "--sheet" in args:
        sheet_path = args[args.index("--sheet") + 1]
    os.makedirs(os.path.join(ROOT, "items", "icons"), exist_ok=True)
    item_ids = sorted(f[:-5] for f in os.listdir(os.path.join(ROOT, "items")) if f.endswith(".json") and not f.startswith("_"))
    missing = [i for i in item_ids if i not in SPECS]
    if missing:
        print("no spec for:", missing)
    ids = [i for i in item_ids if i in SPECS and (only is None or i in only)]
    from multiprocessing import Pool
    with Pool() as pool:
        pool.map(_save, ids)
    names = {}
    for iid in ids:
        with open(os.path.join(ROOT, "items", iid + ".json"), encoding="utf-8") as f:
            names[iid] = json.load(f).get("name", iid)
    if sheet_path:
        sheet(ids, sheet_path, names=names)
    print("rendered", len(ids))


if __name__ == "__main__":
    main()
