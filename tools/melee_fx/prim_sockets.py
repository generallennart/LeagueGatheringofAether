"""Weapon sockets + blade path for the primitive Blender characters (tools/<char>_sprites/<char>_blender.py), for the
engine's blade trail, lunge and contact impact (characters/MODDING.md "Sockets").

  python3 tools/melee_fx/prim_sockets.py <char> <out sockets.json> [--render=<dir>] [--clips=attack,attack2] [--sub=4] [--res=<cell px>]

The character script is loaded as a library (its last line, the main() call, is skipped), then each clip's pose
function is evaluated at every frame and at `sub` steps between frames from 1 frame before the strike to 3 after the
hit, and the weapon objects named in WEAPON below are projected through the render camera. With --render it also
renders the clips (8 directions) into <dir>/base/<clip>/d<dir>_f<frame>.png like the character script does.
Coordinates: sheet px relative to the frame centre (the default anchor) = (render px - RES / 2) x frame_width / crop,
where crop is the packer's crop (pass --crop=<px>, default the character's pack crop) - see CROP below."""
import json
import math
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
flags = {a.split("=")[0]: (a.split("=")[1] if "=" in a else "1") for a in sys.argv[1:] if a.startswith("--")}
CHAR, OUTJ = args[0], args[1]
SUB = int(flags.get("--sub", 4))
CLIPS = flags.get("--clips", "attack,attack2").split(",")
RENDER = flags.get("--render", "")

# char -> script, anims table, main fn, scene setup, pose application, and per clip: (tip object, base object)
WEAPON = {
    "maul": {"script": "tools/maul_sprites/maul_blender.py", "anims": "ANIMS", "main": "mmain", "ortho": "maul",
             "build": "build_maul", "apply": "apply_pose", "samples": "MAUL_SAMPLES", "default_samples": 20,
             "socks": {"attack": ("ballR1", "tipR"), "attack2": ("ballL1", "tipL")}},
    "shadowsniper": {"script": "tools/shadow_sprites/shadow_blender.py", "anims": "K_ANIMS", "main": "kmain",
                     "ortho": "shadow", "build": "build_shadow", "apply": "apply_k", "pose_at": "pose_at",
                     "setup": "crimson_rim", "samples": "SHADOW_SAMPLES", "default_samples": 8,
                     "socks": {"attack": ("tanto_tip", "tanto"), "attack2": ("tanto_tip", "tanto")}},
}
W = WEAPON[CHAR]
socks = W["socks"]
src = open(os.path.join(ROOT, W["script"]), encoding="utf-8").read().rstrip()
lines = src.split("\n")
assert lines[-1].strip().startswith(W["main"]), lines[-1]
g = {"__name__": "prim", "__file__": os.path.join(ROOT, W["script"])}
sys.argv = [W["script"], "--", RENDER or "/tmp/prim_sockets", "base", ",".join(CLIPS)]
exec(compile("\n".join(lines[:-1]), W["script"], "exec"), g)

import bpy  # noqa: E402
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402

s = g["reset_scene"]("ava")
s.camera.data.ortho_scale = g["ORTHO"][W["ortho"]]
s.render.resolution_x = s.render.resolution_y = g["RES"]
s.cycles.samples = int(os.environ.get(W["samples"], str(W["default_samples"])))
if W.get("setup"):
    g[W["setup"]](s)
g[W["build"]]()
anims_name = W["anims"]
_apply, _pose_at = g[W["apply"]], g.get(W.get("pose_at", ""))


def apply_pose(p, y):
    _apply(p, y)


def pose(fn, t):
    return _pose_at(fn, t) if _pose_at else fn(t)


RES = g["RES"]
if "--res" in flags:
    # A bigger cell at the same pixels per metre, for clips whose weapon flies out past the normal cell.
    big = int(flags["--res"])
    s.camera.data.ortho_scale *= big / RES
    s.render.resolution_x = s.render.resolution_y = big
    RES = big
DIRS = g.get("DIRS", 8)
anims = g[anims_name]
yaw = g["yaw"]
cam = s.camera


def obj_pos(name):
    o = g["J"].get(name) or g["FX"].get(name) or bpy.data.objects[name]
    if not hasattr(o, "matrix_world"):
        o = bpy.data.objects[name]
    return o.matrix_world.translation.copy()


def proj(v):
    c = world_to_camera_view(s, cam, v)
    return [(c.x - 0.5) * RES, (0.5 - c.y) * RES, -c.z]


if "--probe" in flags:
    # Reach check while posing: forward / side / height in metres of the tip and base per frame (facing dir 0's
    # body space: forward = -y), no render, no file.
    for clip in CLIPS:
        n, fn, loop = anims[clip]
        for f in range(n):
            t = f / n if loop else f / max(n - 1, 1)
            apply_pose(pose(fn, t), 0.0)
            bpy.context.view_layer.update()
            print(clip, f, "  ".join("%s fwd %.2f side %.2f z %.2f" % (nm, -v.y, v.x, v.z)
                                     for nm in socks[clip] for v in [obj_pos(nm)]))
    sys.exit(0)

char_json = json.load(open(os.path.join(ROOT, "characters", CHAR, "character.json")))
out = {"version": 1, "names": ["sword_tip", "sword_base"], "clips": {}}
for clip in CLIPS:
    n, fn, loop = anims[clip]
    spec = char_json["sprite"]["animations"]["attack"]
    lst = spec if isinstance(spec, list) else [spec]
    hit = int(next((x.get("hit", n // 2) for x in lst if x["sheet"].endswith(clip + ".webp")), n // 2))
    f0, f1 = max(hit - 3, 0), min(hit + 3, n - 1)
    tip, base = socks[clip]
    d_rows, b_rows = [], []
    for d in range(DIRS):
        row, brow = [], []
        for f in range(n):
            t = f / n if loop else f / max(n - 1, 1)
            apply_pose(pose(fn, t), yaw(d))
            bpy.context.view_layer.update()  # the chain pivots move after apply_pose's own update
            if RENDER:
                od = os.path.join(RENDER, "base", clip)
                os.makedirs(od, exist_ok=True)
                g["render_to"](os.path.join(od, "d%d_f%02d.png" % (d, f)))
            row += proj(obj_pos(tip)) + proj(obj_pos(base))
        for i in range((f1 - f0) * SUB + 1):
            fr = f0 + i / SUB
            t = fr / n if loop else fr / max(n - 1, 1)
            apply_pose(pose(fn, t), yaw(d))
            bpy.context.view_layer.update()  # the chain pivots move after apply_pose's own update
            brow += proj(obj_pos(tip)) + proj(obj_pos(base))
        d_rows.append(row)
        b_rows.append(brow)
    out["clips"][clip] = {"frames": n, "hit": hit, "d": d_rows, "blade": {"sub": SUB, "from": f0, "to": f1, "d": b_rows},
                          "units": "render px from the cell centre (scale with prim_pack.py)"}
    print("SOCKETS", clip, n, "frames", f0, "-", f1)
json.dump(out, open(OUTJ, "w"))
