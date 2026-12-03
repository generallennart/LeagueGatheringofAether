"""Packs the frames rendered by hackan_blender.py into sprite sheets for characters/hackan.

  python tools/hackan_sprites/pack.py [render dir]      (needs Pillow; default render dir: %TEMP%/hackan_render)

The renders are scaled to CELL x CELL, cropped to the smallest box symmetric around the cell center (the root stays
centered) and saved as compressed WebP into characters/hackan/sprites/ (CELL 200 at scale 2.32 is the
same pixel density as Sir Bonk's sheets). If you change CELL,
scale "scale" and "top" in character.json by the inverse (scale 2.32 and top 69 belong to CELL 200). The frame sizes are written into characters/hackan/character.json
(every animation whose "sheet" is sprites/<name>.webp). The portrait gets a dark red vignette background.
"""
import glob
import json
import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get("TEMP", "/tmp"), "hackan_render")
OUT = os.path.join(HERE, "..", "..", "characters", "hackan", "sprites")
JSON = os.path.join(HERE, "..", "..", "characters", "hackan", "character.json")
DIRS = 8
CELL = 200
ANIMS = ["idle", "run", "attack", "attack2", "cast_q", "cast_q_sweep", "cast_w", "cast_e", "cast_r", "hurt", "stun", "recall",
         "death", "idle_rage", "run_rage", "attack_rage"]
SIZES = {}


def save_sheet(sheet, path):
    alpha = [round(round(i * 31 / 255) * 255 / 31) for i in range(256)]
    sheet.putalpha(sheet.getchannel("A").point(alpha))
    sheet.save(path, "WEBP", quality=80, method=5)


def update_json():
    with open(JSON, encoding="utf-8") as f:
        d = json.load(f)

    def fix(a):
        if isinstance(a, list):
            for x in a:
                fix(x)
            return
        if not isinstance(a, dict):
            return
        name = os.path.splitext(os.path.basename(str(a.get("sheet", ""))))[0]
        if name in SIZES:
            a["frame_width"], a["frame_height"] = SIZES[name]

    for a in d.get("sprite", {}).get("animations", {}).values():
        fix(a)
    with open(JSON, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(d, indent=2, ensure_ascii=False) + "\n")


def pack(anim):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "hackan", anim, "d%d_f*.png" % d)))
        if not fs:
            print("missing", anim)
            return
        rows.append([Image.open(f).convert("RGBA").resize((CELL, CELL), Image.LANCZOS) for f in fs])
    c = CELL // 2
    hx = hy = 1
    for row in rows:
        for im in row:
            b = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            if b:
                hx = max(hx, c - b[0], b[2] - c)
                hy = max(hy, c - b[1], b[3] - c)
    w, h, n = hx * 2, hy * 2, len(rows[0])
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            sheet.paste(im.crop((c - hx, c - hy, c + hx, c + hy)), (i * w, r * h))
    b = rows[2][0].getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox()
    top = c - b[1] if b else 0
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, anim + ".webp")
    save_sheet(sheet, path)
    SIZES[anim] = (w, h)
    print('%-14s "frame_width": %d, "frame_height": %d, "frames": %d   top %d   (%d KB)' % (anim, w, h, n, top, os.path.getsize(path) // 1024))


def main():
    for a in ANIMS:
        pack(a)
    update_json()
    p = os.path.join(SRC, "hackan", "portrait.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(20 + 130 * k), int(6 + 10 * k), int(8 + 12 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(OUT, "..", "portrait.png"), optimize=True)
        print("portrait.png")


if __name__ == "__main__":
    main()
