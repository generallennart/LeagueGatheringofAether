"""Packs the frames rendered by maul_blender.py for characters/maul.

  python tools/maul_sprites/pack.py [render dir]
      (needs Pillow; default: %TEMP%/maul_render)

Frames use the original centered crop and 0.8 packing scale inferred from the
existing cell sizes. This leaves character.json untouched, including concurrent edits.
The portrait is updated if a portrait render is present.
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
SHRINK = 0.8
QUALITY = int(os.environ.get("MAUL_WEBP_Q", "88"))
# anim: extra keys for character.json (fps, hit frame, loops).
ANIMS = {
    "idle": {"fps": 10}, "run": {"fps": 14, "speed": 340}, "attack": {"fps": 16, "hit": 5}, "attack2": {"fps": 16, "hit": 5},
    "cast_q": {"fps": 16, "hit": 6}, "cast_w": {"fps": 14, "hit": 5}, "cast_e": {"fps": 14, "hit": 4, "land": 10},
    "cast_r": {"fps": 14, "hit": 4, "land": 9}, "death": {"fps": 12},
    "idle@jugg": {"fps": 10}, "run@jugg": {"fps": 12, "speed": 238},
}


def original_half_extent(size):
    candidates = [i for i in range(1, CELL // 2 + 1) if 2 * round(i * SHRINK) == size]
    if len(candidates) != 1:
        raise ValueError(f"{size}: original crop cannot be inferred uniquely")
    return candidates[0]


def pack(anim, spec):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "base", anim, "d%d_f*.png" % d)))
        if not fs:
            return None
        rows.append([Image.open(f).convert("RGBA") for f in fs])
    w, h, n = spec["frame_width"], spec["frame_height"], spec["frames"]
    if any(len(row) != n for row in rows):
        raise ValueError(f"{anim}: render count does not match character metadata")
    cx = CELL // 2
    hx, hy = original_half_extent(w), original_half_extent(h)
    crop = (cx - hx, cx - hy, cx + hx, cx + hy)
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            if im.size != (CELL, CELL):
                raise ValueError(f"{anim}: expected {CELL}x{CELL} renders, got {im.size}")
            # Values through 12 quantize to at most 8/255 in the output.
            bounds = im.getchannel("A").point(lambda a: 255 if a > 12 else 0).getbbox()
            if bounds and (bounds[0] < crop[0] or bounds[1] < crop[1] or bounds[2] > crop[2] or bounds[3] > crop[3]):
                raise ValueError(f"{anim}: original crop would clip frame {r}/{i}")
            sheet.paste(im.crop(crop).resize((w, h), Image.LANCZOS), (i * w, r * h))
    os.makedirs(OUT, exist_ok=True)
    fname = anim.replace("@", "_") + ".webp"
    path = os.path.join(OUT, fname)
    alpha = [round(round(i * 31 / 255) * 255 / 31) for i in range(256)]
    sheet.putalpha(sheet.getchannel("A").point(alpha))
    sheet.save(path, "WEBP", quality=QUALITY, method=5)
    print("%-18s %dx%d x %d   (%d KB)" % (anim, w, h, n, os.path.getsize(path) // 1024))
    return True


def main():
    path = os.path.join(CHAR, "character.json")
    with open(path, encoding="utf-8") as f:
        sprite = json.load(f)["sprite"]
    specs = {}
    for value in sprite["animations"].values():
        for clip in value if isinstance(value, list) else [value]:
            specs[os.path.basename(clip["sheet"])] = clip
    for a in ANIMS:
        filename = a.replace("@", "_") + ".webp"
        if filename not in specs:
            raise ValueError(f"{filename}: missing sprite metadata")
        for direction in range(DIRS):
            files = glob.glob(os.path.join(SRC, "base", a, "d%d_f*.png" % direction))
            if len(files) != specs[filename]["frames"]:
                raise ValueError(f"{a}: direction {direction} has {len(files)} renders; expected {specs[filename]['frames']}")
    for a in ANIMS:
        filename = a.replace("@", "_") + ".webp"
        if not pack(a, specs[filename]):
            raise ValueError(f"{a}: missing renders")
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
