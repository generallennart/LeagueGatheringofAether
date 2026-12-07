"""Packs attack clips rendered by prim_sockets.py --render into a primitive character's sheets, and turns the
sockets it wrote into the engine's sheet-pixel sockets.json with a blade path (characters/MODDING.md "Sockets").

  python3 tools/melee_fx/prim_pack.py <char> <render dir> <sockets from prim_sockets.py> [--shrink=0.8] [--q=88]
                                      [--trail=<json>] [--lunge=<json>] [--no-json]

Each frame is the whole render cell scaled by `shrink` (the packer's pixels per metre), so a cell rendered bigger
with --res keeps the size of the body and only gains room for the weapon: the clip's frame_width/height change and
its anchor stays the cell centre. Adds a smear "trail" to the clips, sprite "sockets", and the attack's "lunge" and
"impact": "contact" (the hit lands where the weapon is)."""
import collections
import glob
import json
import os
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
flags = {a.split("=")[0]: (a.split("=", 1)[1] if "=" in a else "1") for a in sys.argv[1:] if a.startswith("--")}
CHAR, SRC, SOCK = args[:3]
SHRINK = float(flags.get("--shrink", 0.8))
Q = int(flags.get("--q", 88))
TRAIL = json.loads(flags.get("--trail", json.dumps({
    "from": 3, "to": 7, "fade": 0.24, "width": 0.75, "style": "smear",
    "color": "#c8ccd4d0", "rim": "#ff9a42e0", "core": "#fff6e8", "glow": 12})))
LUNGE = json.loads(flags.get("--lunge", json.dumps({"max": 40, "max_vertical": 60, "bite": 14})))
CDIR = os.path.join(ROOT, "characters", CHAR)
CJ = os.path.join(CDIR, "character.json")

text = open(CJ, encoding="utf-8").read()
cj = json.loads(text, object_pairs_hook=collections.OrderedDict)
socks = json.load(open(SOCK))
anims = cj["sprite"]["animations"]


def entry(clip):
    for v in anims.values():
        for e in (v if isinstance(v, list) else [v]):
            if e["sheet"].endswith("/" + clip + ".webp"):
                return e
    raise KeyError(clip)


def q(v):
    return round(v, 1)


eng = {"version": 1, "names": ["sword_tip", "sword_base"], "clips": {}}
old = os.path.join(CDIR, "sockets.json")
if os.path.exists(old):
    eng = json.load(open(old))
for clip, sc in socks["clips"].items():
    dirs = sorted(glob.glob(os.path.join(SRC, "base", clip, "d*_f00.png")))
    nd, n = len(dirs), sc["frames"]
    cell = Image.open(dirs[0]).size[0]
    w = 2 * round(cell / 2 * SHRINK)
    k = w / cell
    sheet = Image.new("RGBA", (w * n, w * nd), (0, 0, 0, 0))
    for d in range(nd):
        for f in range(n):
            im = Image.open(os.path.join(SRC, "base", clip, "d%d_f%02d.png" % (d, f))).convert("RGBA")
            bb = im.getchannel("A").point(lambda a: 255 if a > 12 else 0).getbbox()
            if bb and (bb[0] <= 0 or bb[1] <= 0 or bb[2] >= cell or bb[3] >= cell):
                print("WARNING %s d%d f%d touches the cell edge %s" % (clip, d, f, bb))
            sheet.paste(im.resize((w, w), Image.LANCZOS), (f * w, d * w))
    alpha = [round(round(i * 31 / 255) * 255 / 31) for i in range(256)]
    sheet.putalpha(sheet.getchannel("A").point(alpha))
    out = os.path.join(CDIR, "sprites", clip + ".webp")
    sheet.save(out, "WEBP", quality=Q, method=5)
    e = entry(clip)
    e["frame_width"] = e["frame_height"] = w
    e["trail"] = TRAIL
    # render px from the cell centre -> sheet px from the anchor (the frame centre)
    eng["clips"][clip] = {
        "frames": n,
        "d": [[q(v * k) for v in row] for row in sc["d"]],
        "blade": {"sub": sc["blade"]["sub"], "from": sc["blade"]["from"], "to": sc["blade"]["to"],
                  "d": [[q(v * k) for v in row] for row in sc["blade"]["d"]]},
    }
    print("%-8s %dx%d x %d x %d dirs  %d KB" % (clip, w, w, n, nd, os.path.getsize(out) // 1024))
json.dump(eng, open(old, "w"), separators=(",", ":"))
if "--no-json" in flags:
    # character.json in a hand-kept layout: print the keys instead of rewriting the file
    print("ADD by hand: sprite.sockets = sockets.json; attack.lunge =", json.dumps(LUNGE), '; attack.impact = "contact";',
          "on", ", ".join(socks["clips"]), ": frame_width/height", w, "and trail", json.dumps(TRAIL))
    sys.exit(0)
cj["sprite"]["sockets"] = "sockets.json"
cj["attack"]["lunge"] = LUNGE
cj["attack"]["impact"] = "contact"
new = json.dumps(cj, indent=1, ensure_ascii=False) + "\n"
# keep one-line inline objects the file already had
for line in text.split("\n"):
    s = line.strip().rstrip(",")
    if s.startswith("{") and s.endswith("}") and len(s) > 2:
        exp = json.dumps(json.loads(s), indent=1, ensure_ascii=False)
        ind = line[:len(line) - len(line.lstrip())]
        new = new.replace("\n".join(ind + x if i else x for i, x in enumerate(exp.split("\n"))), s, 1)
open(CJ, "w", encoding="utf-8").write(new)
print("character.json + sockets.json updated")
