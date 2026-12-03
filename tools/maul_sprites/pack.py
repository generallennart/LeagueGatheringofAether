"""Packs the frames rendered by maul_blender.py for characters/maul.

  python tools/maul_sprites/pack.py [render dir]
      (needs Pillow; default: %TEMP%/maul_render)

Cells cropped to the smallest box symmetric around the cell center (the root stays centered), scaled by SHRINK
(about the frame size of the other champions) and saved as lossy WebP into characters/maul/sprites/. Writes the "sprite" block into character.json, the portrait and
the rock chunks of her particle effects (fx/rocks.png).
"""
import glob
import json
import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TMP = os.environ.get("TEMP", "/tmp")
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(TMP, "maul_render")
CHAR = os.path.join(HERE, "..", "..", "characters", "maul")
OUT = os.path.join(CHAR, "sprites")
DIRS = 8
CELL = 384
SCALE = 1.4          # on-screen scale of a full-resolution cell
SHRINK = 0.8         # stored frames are this much smaller; character.json gets SCALE / SHRINK, so she looks the same
QUALITY = int(os.environ.get("MAUL_WEBP_Q", "88"))
ALPHA_Q = int(os.environ.get("MAUL_WEBP_AQ", "80"))
# anim: extra keys for character.json (fps, hit frame, loops).
ANIMS = {
    "idle": {"fps": 10}, "run": {"fps": 14, "speed": 340}, "attack": {"fps": 16, "hit": 5}, "attack2": {"fps": 16, "hit": 5},
    "cast_q": {"fps": 16, "hit": 6}, "cast_w": {"fps": 14, "hit": 5}, "cast_e": {"fps": 14, "hit": 4, "land": 10},
    "cast_r": {"fps": 14, "hit": 4, "land": 9}, "death": {"fps": 12},
    "idle@jugg": {"fps": 10}, "run@jugg": {"fps": 12, "speed": 238},
}
LISTS = {"attack": ["attack", "attack2"]}


def pack(anim):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "base", anim, "d%d_f*.png" % d)))
        if not fs:
            return None
        rows.append([Image.open(f).convert("RGBA") for f in fs])
    c = CELL // 2
    hx = hy = 1
    for row in rows:
        for im in row:
            b = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            if b:
                hx = max(hx, c - b[0], b[2] - c)
                hy = max(hy, c - b[1], b[3] - c)
    w, h, n = 2 * round(hx * SHRINK), 2 * round(hy * SHRINK), len(rows[0])
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            sheet.paste(im.crop((c - hx, c - hy, c + hx, c + hy)).resize((w, h), Image.LANCZOS), (i * w, r * h))
    b = rows[2][0].getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox()
    top = round((c - b[1]) * SHRINK) if b else 0
    os.makedirs(OUT, exist_ok=True)
    fname = anim.replace("@", "_") + ".webp"
    path = os.path.join(OUT, fname)
    sheet.save(path, "WEBP", quality=QUALITY, alpha_quality=ALPHA_Q, method=6)
    print("%-18s %dx%d x %d   top %d   (%d KB)" % (anim, w, h, n, top, os.path.getsize(path) // 1024))
    spec = {"sheet": "sprites/" + fname, "frame_width": w, "frame_height": h, "frames": n}
    spec.update(ANIMS[anim])
    return spec, top


def main():
    anims, top = {}, 0
    for a in ANIMS:
        r = pack(a)
        if r is None:
            continue
        spec, t = r
        anims[a] = spec
        if a == "idle":
            top = t
    for k, names in LISTS.items():   # swings that take turns
        if all(n in anims for n in names):
            lst = [anims.pop(n) for n in names]
            anims[k] = lst
    order = [k for k in ANIMS.keys() if k not in sum(LISTS.values(), [])] + list(LISTS.keys())
    anims = {k: anims[k] for k in order if k in anims}
    path = os.path.join(CHAR, "character.json")
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
    d["sprite"] = {"directions": 8, "scale": round(SCALE / SHRINK, 3), "offset": [0, 30], "top": top, "filter": "linear", "blend": 0.12,
                   "animations": anims}
    out = {}
    for k, v in d.items():      # keep "sprite" where it was
        out[k] = d["sprite"] if k == "sprite" else v
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    print("character.json sprite block updated")
    p = os.path.join(SRC, "base", "portrait.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(34 + 150 * k), int(22 + 80 * k), int(18 + 40 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(CHAR, "portrait.png"), optimize=True)
        print("portrait.png")
    r = os.path.join(SRC, "base", "rocks.png")
    if os.path.exists(r):
        os.makedirs(os.path.join(CHAR, "fx"), exist_ok=True)
        Image.open(r).convert("RGBA").save(os.path.join(CHAR, "fx", "rocks.png"), optimize=True)
        print("fx/rocks.png")


if __name__ == "__main__":
    main()
