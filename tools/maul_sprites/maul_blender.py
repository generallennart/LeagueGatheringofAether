"""Renders Maul (characters/maul) as 8-direction sprite frames (same camera, lights and format as Ava, G., Null,
the Shadow Sniper King and the leg), her portrait and the rock chunks her particle effects throw.

  blender -b --factory-startup --python tools/maul_sprites/maul_blender.py -- <out dir> <base|preview|portrait|rocks> [anim,...]
  (or, with the bpy module from pip:  python tools/maul_sprites/maul_blender.py -- <out dir> <what> [anims])
Frames go to <out dir>/base/<anim>/d<dir>_f<frame>.png. tools/maul_sprites/pack.py makes the sheets.

The look: a fat tank in full plate. A huge round belly in banded dark steel with brass trim, a broad breastplate,
layered spiked pauldrons, a closed great helm with a glowing ember visor slit and a bronze fin crest,
a dark leather tabard and short stout armored legs. In each hand she grips a short haft with
two spiked iron balls on chains (two morning stars per hand). Her W ("True Juggernaut") makes the seams of her
armor shine bronze-gold. Everything is built from primitives in code and posed per frame from smooth curves.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))    # scene, materials, parts, easing, render helpers

import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "maul_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
RES = 384
ORTHO["maul"] = 5.0          # her flails reach far; pack.py SCALE 1.4 keeps about the pixels per meter of the others
CHAINS = ("L1", "L2", "R1", "R2")
CHAIN_LEN = {"L1": 0.62, "L2": 0.5, "R1": 0.62, "R2": 0.5}
LINKS = 8

BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (3.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (2.0, 0.0, 0.0),
    "shoulder_L": (-12.0, -26.0, 0.0), "elbow_L": (-38.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-12.0, 26.0, 0.0), "elbow_R": (-38.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (0.0, -6.0, 0.0), "knee_L": (4.0, 0.0, 0.0), "ankle_L": (-4.0, 0.0, 0.0),
    "thigh_R": (0.0, 6.0, 0.0), "knee_R": (4.0, 0.0, 0.0), "ankle_R": (-4.0, 0.0, 0.0),
    # Chain directions in body space (Euler X, Y, Z in degrees applied to "straight down").
    # X < 0 swings forward, X > 0 back; Y < 0 toward her left (+x), Y > 0 toward her right.
    "fL1": (4.0, -10.0, 0.0), "fL2": (-6.0, 4.0, 0.0), "fR1": (4.0, 10.0, 0.0), "fR2": (-6.0, -4.0, 0.0),
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0,
    "glow": 0.25, "jugg": 0.0, "spin": 0.0,
    "reachR": 1.0, "reachL": 1.0,   # chain stretch per hand (attacks: the flail flies out at full length)
})

STEEL_D = (0.085, 0.09, 0.105)
STEEL = (0.22, 0.225, 0.245)
BRASS = (0.62, 0.4, 0.15)      # bronze
LEATHER = (0.15, 0.085, 0.045)
EMBER = (1.0, 0.55, 0.12)      # amber
GOLD = (1.0, 0.78, 0.35)       # W's bronze-gold sheen


def P(**kw):
    p = dict(BASE)
    p.update(kw)
    return p


def keyed(t, keys):
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return lerp_pose(p0, p1, ease((t - t0) / max(t1 - t0, 1e-6)))
    return dict(keys[-1][1])


# ------------------------------------------------------------------ model ---

def spikes(name, parent, m, r, n, length, base):
    """`n` cone spikes spread evenly over a sphere of radius r (golden spiral)."""
    ga = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n):
        y = 1.0 - 2.0 * (i + 0.5) / n
        rr = math.sqrt(max(0.0, 1.0 - y * y))
        th = ga * i
        d = Vector((math.cos(th) * rr, math.sin(th) * rr, y))
        rot = d.to_track_quat("Z", "Y").to_euler()
        o = part("cone", "%s_sp%d" % (name, i), (base, base, length), loc=tuple(d * (r + length * 0.4)), parent=parent, m=m,
                 r2=0.0, verts=8)
        o.rotation_euler = rot


def build_maul():
    sd = mat("steel_dark", STEEL_D, 0.8, 0.52)
    st = mat("steel", STEEL, 0.88, 0.47)
    br = mat("brass", BRASS, 0.92, 0.3)
    red = mat("tabard", LEATHER, 0.0, 0.7, sheen=0.15)            # dark leather, no cloth colors
    red_dk = mat("tabard_dk", (0.09, 0.05, 0.03), 0.0, 0.75)
    crest_m = mat("crest", (0.5, 0.32, 0.12), 0.9, 0.35)
    lea = mat("leather", (0.14, 0.085, 0.055), 0.0, 0.62)
    iron = mat("iron", (0.07, 0.07, 0.08), 0.8, 0.42)
    spk = mat("spike", (0.45, 0.45, 0.48), 0.95, 0.22)
    glow = mat("ember", (1.0, 0.5, 0.15), 0.0, 0.4, emit=EMBER, strength=6.0)
    seam = mat("seam", GOLD, 0.0, 0.4, emit=GOLD, strength=0.0)
    FX["glow"] = glow
    FX["seam"] = seam

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 0.72), root)
    # Pelvis, belt and a plate skirt of three lames, the tabard hanging in front and behind.
    part("sphere", "pelvis", (1.0, 0.76, 0.42), (0, 0, 0.0), hips, sd, subd=1)
    part("torus", "belt", (1.06, 0.8, 0.5), (0, 0, 0.1), hips, lea, r2=0.09, verts=40)
    part("cube", "buckle", (0.16, 0.05, 0.12), (0, -0.37, 0.1), hips, br, bev=0.02)
    for i, (z, w) in enumerate([(-0.02, 1.12), (-0.13, 1.20), (-0.24, 1.28)]):
        part("cone", "fauld%d" % i, (w, w * 0.84, 0.14), (0, 0.02, z), hips, sd if i % 2 == 0 else st, r2=0.43, verts=36)
        part("torus", "fauld_trim%d" % i, (w * 0.98, w * 0.8, 0.3), (0, 0.02, z - 0.07), hips, br, r2=0.025, verts=36)
    part("cube", "tabard", (0.34, 0.03, 0.62), (0, -0.42, -0.2), hips, red, rot=(-8, 0, 0), bev=0.01)
    part("cube", "tabard_hem", (0.36, 0.035, 0.05), (0, -0.465, -0.5), hips, br, rot=(-8, 0, 0))
    for side in (-1, 1):
        part("cube", "tabard_edge%d" % side, (0.025, 0.035, 0.57), (side * 0.15, -0.44, -0.2),
             hips, br, rot=(-8, 0, 0))
    part("cube", "tabard_bk", (0.4, 0.03, 0.56), (0, 0.42, -0.18), hips, red_dk, rot=(8, 0, 0), bev=0.01)

    spine = J["spine"] = empty("spine", (0, 0, 0.12), hips)
    # The belly: fat, round, in banded plate (each band can glow at its seam during True Juggernaut).
    part("sphere", "belly", (1.34, 1.06, 0.8), (0, -0.04, 0.14), spine, sd, subd=1, verts=32)
    for i, (z, s) in enumerate([(-0.05, 0.9), (0.08, 1.0), (0.22, 1.0), (0.35, 0.92)]):
        part("torus", "lame%d" % i, (1.34 * s, 1.06 * s, 0.5), (0, -0.04, z), spine, br if i == 1 else sd, r2=0.045, verts=48)
        FX["seam%d" % i] = part("torus", "seam%d" % i, (1.35 * s, 1.07 * s, 0.5), (0, -0.04, z + 0.035), spine, seam, r2=0.012, verts=48)
    # A brass boss on the belly with a red gem: her sigil.
    part("cyl", "boss", (0.3, 0.3, 0.06), (0, -0.55, 0.16), spine, br, rot=(-80, 0, 0), verts=24)
    part("cyl", "boss_in", (0.22, 0.22, 0.07), (0, -0.555, 0.16), spine, sd, rot=(-80, 0, 0), verts=24)
    FX["gem"] = part("sphere", "gem", (0.12, 0.08, 0.12), (0, -0.59, 0.16), spine, mat("gem", (1.0, 0.55, 0.1), 0.0, 0.2, emit=EMBER, strength=2.5), verts=16)
    for j in range(8):
        a = j * TAU / 8.0
        part("cone", "boss_sp%d" % j, (0.05, 0.05, 0.08), (0.15 * math.cos(a), -0.58, 0.16 + 0.15 * math.sin(a)), spine, spk, rot=(-80, 0, 0), r2=0.0, verts=8)
    chest = J["chest"] = empty("chest", (0, 0, 0.28), spine)
    part("sphere", "breast", (1.03, 0.86, 0.56), (0, -0.02, 0.12), chest, st, subd=1, verts=32)
    part("cube", "ridge", (0.06, 0.05, 0.5), (0, -0.42, 0.12), chest, br, rot=(-12, 0, 0), bev=0.02)
    part("torus", "neckline", (0.62, 0.5, 0.4), (0, 0, 0.38), chest, br, r2=0.06, verts=36)
    part("cyl", "gorget", (0.52, 0.46, 0.2), (0, 0.01, 0.44), chest, sd, verts=32)
    for side in (-1, 1):   # brass rivets on the breastplate
        for j in range(3):
            part("sphere", "rivet%d_%d" % (side, j), (0.045, 0.03, 0.045), (side * (0.2 + 0.07 * j), -0.39 + 0.03 * j, 0.2 - 0.05 * j), chest, br, verts=10)

    neck = empty("neck", (0, 0, 0.5), chest)
    head = J["head"] = empty("head", (0, 0, 0.02), neck)
    head.scale = (0.98, 0.98, 0.85)   # a small, squat domed helm on a huge body
    # Closed great helm: barrel, domed top, a flared face plate, the ember visor slits and a crown band.
    part("cyl", "helm", (0.48, 0.5, 0.42), (0, 0, 0.2), head, st, verts=36)
    part("sphere", "helm_top", (0.48, 0.5, 0.34), (0, 0, 0.41), head, st, verts=32)
    part("torus", "crown", (0.5, 0.52, 0.4), (0, 0, 0.36), head, br, r2=0.05, verts=40)
    part("torus", "helm_rim", (0.5, 0.52, 0.4), (0, 0, 0.0), head, br, r2=0.05, verts=40)
    part("cube", "face_ridge", (0.05, 0.06, 0.4), (0, -0.25, 0.2), head, br, bev=0.015)
    FX["visor"] = part("cube", "visor", (0.36, 0.03, 0.045), (0, -0.245, 0.26), head, glow)
    part("cube", "visor_lid", (0.4, 0.06, 0.03), (0, -0.25, 0.3), head, sd)
    for i in range(5):   # breathing holes
        part("sphere", "breath%d" % i, (0.025, 0.02, 0.025), (0.06 + 0.035 * (i % 3), -0.245, 0.12 - 0.04 * (i // 3)), head, glow, verts=8)
        part("sphere", "breathr%d" % i, (0.025, 0.02, 0.025), (-0.06 - 0.035 * (i % 3), -0.245, 0.12 - 0.04 * (i // 3)), head, glow, verts=8)
    # A low bronze fin from brow to nape.
    for i in range(7):
        a = math.radians(-60 + i * 20)
        part("cube", "crest%d" % i, (0.05, 0.12, 0.1), (0, 0.24 * math.sin(a), 0.44 + 0.13 * math.cos(a)), head, crest_m,
             rot=(math.degrees(a), 0, 0), bev=0.015)
    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.58 * sx, 0.0, 0.26), chest)
        # Layered pauldron with spikes.
        for j, (z, s) in enumerate([(0.12, 1.0), (0.04, 0.92), (-0.05, 0.84)]):
            part("sphere", "paul%s%d" % (side, j), (0.54 * s, 0.58 * s, 0.38 * s), (0.08 * sx, 0, z), sh, st if j == 0 else sd, subd=1)
            part("torus", "paultrim%s%d" % (side, j), (0.52 * s, 0.56 * s, 0.3), (0.08 * sx, 0, z - 0.06), sh, br, r2=0.03, verts=32)
        for j in range(3):
            o = part("cone", "paulspike%s%d" % (side, j), (0.09, 0.09, 0.3), (0.1 * sx, -0.14 + 0.14 * j, 0.33), sh, spk, r2=0.0, verts=10)
            o.rotation_euler = (0, math.radians(18 * sx), 0)
        part("cyl", "upper%s" % side, (0.27, 0.27, 0.36), (0, 0, -0.2), sh, sd, verts=20)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.38), sh)
        part("sphere", "couter%s" % side, (0.29, 0.29, 0.26), (0, 0, 0), el, st, verts=20)
        part("cone", "couterspike%s" % side, (0.06, 0.06, 0.16), (0, 0.15, 0.0), el, spk, rot=(-90, 0, 0), r2=0.0, verts=8)
        part("cone", "vambrace%s" % side, (0.27, 0.27, 0.32), (0, 0, -0.17), el, sd, r2=0.8, verts=20)
        part("torus", "cuff%s" % side, (0.24, 0.24, 0.3), (0, 0, -0.3), el, br, r2=0.06, verts=24)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.34), el)
        part("cube", "gauntlet%s" % side, (0.22, 0.24, 0.2), (0, -0.02, -0.07), wr, st, subd=1)
        part("cube", "knuckles%s" % side, (0.2, 0.08, 0.1), (0, -0.12, -0.1), wr, br, bev=0.02)
        # The haft, gripped in the fist, pointing forward and a bit down; chains hang from its end.
        haft = empty("haft%s" % side, (0, -0.04, -0.1), wr, rot=(-80, 0, 0))
        part("cyl", "grip%s" % side, (0.07, 0.07, 0.42), (0, 0, -0.12), haft, lea, verts=12)
        part("sphere", "pommel%s" % side, (0.1, 0.1, 0.1), (0, 0, 0.1), haft, br, verts=12)
        part("cyl", "cap%s" % side, (0.1, 0.1, 0.08), (0, 0, -0.34), haft, st, verts=12)
        J["tip" + side] = empty("tip%s" % side, (0, 0, -0.38), haft)

        th = J["thigh_" + side] = empty("thigh_" + side, (0.36 * sx, 0, -0.1), hips)
        part("cyl", "cuisse%s" % side, (0.36, 0.36, 0.3), (0, 0, -0.14), th, sd, verts=20)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.3), th)
        part("sphere", "poleyn%s" % side, (0.3, 0.3, 0.26), (0, -0.05, 0), kn, st, verts=20)
        part("cone", "poleynwing%s" % side, (0.2, 0.06, 0.18), (0.12 * sx, -0.08, 0.0), kn, br, r2=0.3, verts=12)
        part("cone", "greave%s" % side, (0.32, 0.32, 0.3), (0, 0, -0.16), kn, sd, r2=0.82, verts=20)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.3), kn)
        part("cube", "sabaton%s" % side, (0.3, 0.46, 0.14), (0, -0.07, -0.02), an, st, subd=1)
        part("torus", "sabtrim%s" % side, (0.28, 0.3, 0.3), (0, -0.03, 0.05), an, br, r2=0.05, verts=20)

    # The four chains and balls hang from pivots in body space (re-placed every frame at the haft tips).
    for ch in CHAINS:
        pv = J["piv" + ch] = empty("piv" + ch, parent=root)
        ln = CHAIN_LEN[ch]
        for i in range(LINKS):
            z = -(i + 0.5) * ln / LINKS
            o = part("torus", "link%s%d" % (ch, i), (0.07, 0.04, 0.07), (0, 0, z), pv, st, r2=0.22, verts=12)
            o.rotation_euler = (math.radians(90), math.radians(90 * (i % 2)), 0)
        ball = J["ball" + ch] = empty("ball" + ch, (0, 0, -ln - 0.14), pv)
        part("sphere", "ballm" + ch, (0.3, 0.3, 0.3), (0, 0, 0), ball, iron, verts=20)
        part("torus", "ballband" + ch, (0.29, 0.29, 0.3), (0, 0, 0), ball, br, r2=0.06, verts=24)
        spikes("ball" + ch, ball, spk, 0.14, 16, 0.15, 0.07)

    for name in ["hips", "spine", "chest", "head"]:
        J[name].rotation_mode = "XYZ"


def apply_pose(p, y):
    root = J["root"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), y)
    root.location = (0, 0, p["root_z"])
    J["hips"].location = (0, p["hips_y"], 0.72 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple) and not k.startswith("f"):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    bpy.context.view_layer.update()
    rinv = root.matrix_world.inverted()
    for ch in CHAINS:
        side = ch[0]
        pv = J["piv" + ch]
        pv.location = rinv @ J["tip" + side].matrix_world.translation
        a = p["f" + ch]
        pv.rotation_euler = (R(a[0]), R(a[1]), R(a[2]))
        k = p["reach" + ch[0]]
        pv.scale = (1.0, 1.0, k)
        J["ball" + ch].scale = (1.0, 1.0, 1.0 / k)
        J["ball" + ch].rotation_euler = (0, 0, R(p["spin"] + (37.0 if ch.endswith("2") else 0.0)))
    g = p["glow"]
    FX["glow"].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 3.0 + 9.0 * g
    jg = p["jugg"]
    FX["seam"].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 14.0 * jg
    for i in range(4):
        FX["seam%d" % i].hide_render = jg < 0.03


# ------------------------------------------------------------- animations ---

def legs(p, amp, knee, phase, bob, lean, waddle):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 3.0, -6.0, 0.0), "thigh_R": (amp * s - 3.0, 6.0, 0.0),
        "knee_L": (6.0 + knee * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (6.0 + knee * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, waddle * s, 6.0 * s), "spine": (lean, -0.5 * waddle * s, 0.0), "chest": (2.0, 0.0, -5.0 * s),
        "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    return P(spine=(3.0 + 1.6 * s, 0, 0), chest=(2.0 + 1.0 * s, 0, 0), head=(2.0 - 1.0 * s, 0, 4.0 * math.sin(ph + 1.0)),
             hips_z=0.008 * s, shoulder_L=(-12.0 + 2.0 * s, -26.0 - 1.5 * s, 0), shoulder_R=(-12.0 + 2.0 * math.sin(ph + 0.5), 26.0 + 1.5 * s, 0),
             fL1=(4.0 + 7.0 * math.sin(ph - 0.6), -10.0, 0), fL2=(-6.0 + 6.0 * math.sin(ph - 1.2), 4.0 + 3.0 * s, 0),
             fR1=(4.0 + 7.0 * math.sin(ph - 0.3), 10.0, 0), fR2=(-6.0 + 6.0 * math.sin(ph - 0.9), -4.0 - 3.0 * s, 0),
             glow=0.3 + 0.15 * s, spin=10.0 * s)


def a_run(t):
    ph = t * TAU
    s = math.sin(ph)
    p = legs(P(), 30.0, 44.0, ph, 0.07, 9.0, 5.0)
    p.update(shoulder_L=(-14.0 + 22.0 * s, -28.0, 0), shoulder_R=(-14.0 - 22.0 * s, 28.0, 0),
             elbow_L=(-50.0, 0, 0), elbow_R=(-50.0, 0, 0),
             fL1=(28.0 * math.sin(ph - 1.0) + 14.0, -14.0, 0), fL2=(22.0 * math.sin(ph - 1.5) + 8.0, 6.0, 0),
             fR1=(-28.0 * math.sin(ph - 1.0) + 14.0, 14.0, 0), fR2=(-22.0 * math.sin(ph - 1.5) + 8.0, -6.0, 0),
             head=(-2.0, 0, -4.0 * s), spin=60.0 * t * 6,
             glow=0.35)
    return p


JUGG = P(thigh_L=(-6.0, -18.0, 0), thigh_R=(6.0, 18.0, 0), knee_L=(26.0, 0, 0), knee_R=(26.0, 0, 0), ankle_L=(-14.0, 10.0, 0),
         ankle_R=(-14.0, -10.0, 0), hips_z=-0.12, spine=(14.0, 0, 0), chest=(4.0, 0, 0), head=(-8.0, 0, 0),
         shoulder_L=(-30.0, -44.0, 0), elbow_L=(-30.0, 0, 0), shoulder_R=(-30.0, 44.0, 0), elbow_R=(-30.0, 0, 0),
         fL1=(-8.0, -28.0, 0), fL2=(-18.0, -10.0, 0), fR1=(-8.0, 28.0, 0), fR2=(-18.0, 10.0, 0), glow=1.0, jugg=1.0)


def a_cast_w(t):
    # Slams both flails into the ground at her sides, plants her feet wide, and her armor starts to glow.
    up = P(shoulder_L=(-120.0, -40.0, 0), shoulder_R=(-120.0, 40.0, 0), elbow_L=(-40.0, 0, 0), elbow_R=(-40.0, 0, 0),
           fL1=(150.0, -30.0, 0), fL2=(140.0, -10.0, 0), fR1=(150.0, 30.0, 0), fR2=(140.0, 10.0, 0), spine=(-8.0, 0, 0),
           head=(-14.0, 0, 0), root_z=0.04, glow=0.7, jugg=0.2)
    slam = dict(JUGG)
    slam.update(fL1=(-30.0, -70.0, 0), fL2=(-50.0, -50.0, 0), fR1=(-30.0, 70.0, 0), fR2=(-50.0, 50.0, 0),
                shoulder_L=(-40.0, -55.0, 0), shoulder_R=(-40.0, 55.0, 0), hips_z=-0.16, jugg=0.7)
    return keyed(t, [(0.0, P()), (0.35, up), (0.55, slam), (0.7, slam), (1.0, JUGG)])


def a_idle_jugg(t):
    ph = t * TAU
    s = math.sin(ph)
    p = dict(JUGG)
    p.update(spine=(14.0 + 1.5 * s, 0, 0), hips_z=-0.12 + 0.01 * s, jugg=0.75 + 0.25 * s, glow=0.85 + 0.15 * s,
             fL1=(-8.0 + 5.0 * math.sin(ph - 0.7), -28.0, 0), fR1=(-8.0 + 5.0 * math.sin(ph - 0.4), 28.0, 0))
    return p


def a_run_jugg(t):
    # A slow, braced march: wide steps, low, the glow pulsing with each stomp.
    ph = t * TAU
    s = math.sin(ph)
    p = legs(dict(JUGG), 20.0, 30.0, ph, 0.05, 16.0, 7.0)
    p.update(thigh_L=(p["thigh_L"][0], -16.0, 0), thigh_R=(p["thigh_R"][0], 16.0, 0), hips_z=p["hips_z"] - 0.1,
             jugg=0.8 + 0.2 * abs(s), glow=1.0,
             fL1=(-4.0 + 14.0 * math.sin(ph - 1.0), -28.0, 0), fL2=(-14.0 + 10.0 * math.sin(ph - 1.4), -10.0, 0),
             fR1=(-4.0 - 14.0 * math.sin(ph - 1.0), 28.0, 0), fR2=(-14.0 - 10.0 * math.sin(ph - 1.4), 10.0, 0))
    return p


def a_attack(t):
    # A wide right-handed sweep: the flail trails out behind her right shoulder, then her straight arm whips it
    # across the front at full chain length (the chain flies out, stretched) and on past her left side.
    wind = P(chest=(0, 0, -28.0), spine=(-4.0, 0, 0), hips=(0, 0, -10.0), head=(-4.0, 0, 14.0),
             shoulder_R=(-78.0, 0, -95.0), elbow_R=(-24.0, 0, 0), fR1=(-78.0, 0, -150.0), fR2=(-72.0, 0, -165.0),
             reachR=1.25, shoulder_L=(-40.0, -30.0, 0), elbow_L=(-60.0, 0, 0), fL1=(10.0, -14.0, 0),
             thigh_R=(8.0, 10.0, 0), knee_R=(14.0, 0, 0), glow=0.4)
    hit = P(chest=(4.0, 0, 16.0), spine=(16.0, 0, 0), hips=(0, 0, 8.0), head=(4.0, 0, -6.0),
            shoulder_R=(-90.0, 0, -4.0), elbow_R=(-2.0, 0, 0), fR1=(-93.0, 0, 6.0), fR2=(-90.0, 0, -14.0),
            reachR=1.75, shoulder_L=(-20.0, -50.0, 0), elbow_L=(-30.0, 0, 0), fL1=(-10.0, -30.0, 0),
            hips_z=-0.07, hips_y=-0.06, thigh_L=(-26.0, -8.0, 0), knee_L=(28.0, 0, 0), glow=0.7)
    follow = dict(hit)
    follow.update(chest=(4.0, 0, 30.0), hips=(0, 0, 14.0), shoulder_R=(-84.0, 0, 42.0), elbow_R=(-6.0, 0, 0),
                  fR1=(-86.0, 0, 72.0), fR2=(-84.0, 0, 52.0), reachR=1.5, glow=0.55)
    settle = dict(follow)
    settle.update(shoulder_R=(-50.0, 0, 50.0), elbow_R=(-30.0, 0, 0), fR1=(-30.0, 0, 100.0), fR2=(-24.0, 0, 90.0),
                  reachR=1.1)
    return keyed(t, [(0.0, P()), (0.3, wind), (0.556, hit), (0.72, follow), (0.85, settle), (1.0, P())])


def a_attack2(t):
    # The mirror: a backhand sweep with the left flail, from behind her left shoulder across to her right.
    wind = P(chest=(0, 0, 28.0), spine=(-4.0, 0, 0), hips=(0, 0, 10.0), head=(-4.0, 0, -14.0),
             shoulder_L=(-78.0, 0, 95.0), elbow_L=(-24.0, 0, 0), fL1=(-78.0, 0, 150.0), fL2=(-72.0, 0, 165.0),
             reachL=1.25, shoulder_R=(-40.0, 30.0, 0), elbow_R=(-60.0, 0, 0), fR1=(10.0, 14.0, 0),
             thigh_L=(8.0, -10.0, 0), knee_L=(14.0, 0, 0), glow=0.4)
    hit = P(chest=(4.0, 0, -16.0), spine=(16.0, 0, 0), hips=(0, 0, -8.0), head=(4.0, 0, 6.0),
            shoulder_L=(-90.0, 0, 4.0), elbow_L=(-2.0, 0, 0), fL1=(-93.0, 0, -6.0), fL2=(-90.0, 0, 14.0),
            reachL=1.75, shoulder_R=(-20.0, 50.0, 0), elbow_R=(-30.0, 0, 0), fR1=(-10.0, 30.0, 0),
            hips_z=-0.07, hips_y=-0.06, thigh_R=(-26.0, 8.0, 0), knee_R=(28.0, 0, 0), glow=0.7)
    follow = dict(hit)
    follow.update(chest=(4.0, 0, -30.0), hips=(0, 0, -14.0), shoulder_L=(-84.0, 0, -42.0), elbow_L=(-6.0, 0, 0),
                  fL1=(-86.0, 0, -72.0), fL2=(-84.0, 0, -52.0), reachL=1.5, glow=0.55)
    settle = dict(follow)
    settle.update(shoulder_L=(-50.0, 0, -50.0), elbow_L=(-30.0, 0, 0), fL1=(-30.0, 0, -100.0), fL2=(-24.0, 0, -90.0),
                  reachL=1.1)
    return keyed(t, [(0.0, P()), (0.3, wind), (0.556, hit), (0.72, follow), (0.85, settle), (1.0, P())])


def a_cast_q(t):
    # Skullbashing: all four morning stars whirl up over her head and crash down in front of her.
    up = P(shoulder_L=(-170.0, -20.0, 0), shoulder_R=(-170.0, 20.0, 0), elbow_L=(-30.0, 0, 0), elbow_R=(-30.0, 0, 0),
           fL1=(175.0, -20.0, 0), fL2=(160.0, -6.0, 0), fR1=(175.0, 20.0, 0), fR2=(160.0, 6.0, 0), spine=(-12.0, 0, 0),
           head=(-14.0, 0, 0), root_z=0.06, glow=0.8, knee_L=(0.0, 0, 0), knee_R=(0.0, 0, 0))
    hit = P(shoulder_L=(-64.0, -8.0, 0), shoulder_R=(-64.0, 8.0, 0), elbow_L=(-6.0, 0, 0), elbow_R=(-6.0, 0, 0),
            fL1=(-70.0, -10.0, 0), fL2=(-58.0, 6.0, 0), fR1=(-70.0, 10.0, 0), fR2=(-58.0, -6.0, 0), spine=(30.0, 0, 0),
            chest=(8.0, 0, 0), head=(10.0, 0, 0), hips_z=-0.16, knee_L=(36.0, 0, 0), knee_R=(36.0, 0, 0),
            thigh_L=(-20.0, -10.0, 0), thigh_R=(-20.0, 10.0, 0), glow=1.0, hips_y=-0.06)
    after = dict(hit)
    after.update(fL1=(-64.0, -14.0, 0), fR1=(-64.0, 14.0, 0))
    return keyed(t, [(0.0, P()), (0.36, up), (0.55, hit), (0.72, after), (1.0, P())])


def a_cast_e(t):
    # Seismic Leap: crouch, launch (hit), fly with the flails raised, slam down (land), recover.
    crouch = P(hips_z=-0.26, knee_L=(64.0, 0, 0), knee_R=(64.0, 0, 0), thigh_L=(-44.0, -10.0, 0), thigh_R=(-44.0, 10.0, 0),
               ankle_L=(-20.0, 0, 0), ankle_R=(-20.0, 0, 0), spine=(26.0, 0, 0), shoulder_L=(30.0, -30.0, 0),
               shoulder_R=(30.0, 30.0, 0), elbow_L=(-20.0, 0, 0), elbow_R=(-20.0, 0, 0), fL1=(60.0, -20.0, 0),
               fR1=(60.0, 20.0, 0), fL2=(50.0, -6.0, 0), fR2=(50.0, 6.0, 0), glow=0.6)
    launch = P(root_z=0.35, thigh_L=(10.0, -6.0, 0), thigh_R=(10.0, 6.0, 0), knee_L=(4.0, 0, 0), knee_R=(4.0, 0, 0),
               ankle_L=(30.0, 0, 0), ankle_R=(30.0, 0, 0), spine=(-6.0, 0, 0), shoulder_L=(-150.0, -30.0, 0),
               shoulder_R=(-150.0, 30.0, 0), fL1=(20.0, -20.0, 0), fR1=(20.0, 20.0, 0), fL2=(10.0, -8.0, 0), fR2=(10.0, 8.0, 0),
               glow=0.8)
    apex = P(root_z=1.15, thigh_L=(-60.0, -12.0, 0), thigh_R=(-60.0, 12.0, 0), knee_L=(80.0, 0, 0), knee_R=(80.0, 0, 0),
             spine=(-10.0, 0, 0), shoulder_L=(-175.0, -24.0, 0), shoulder_R=(-175.0, 24.0, 0), elbow_L=(-40.0, 0, 0),
             elbow_R=(-40.0, 0, 0), fL1=(160.0, -20.0, 0), fR1=(160.0, 20.0, 0), fL2=(150.0, -6.0, 0), fR2=(150.0, 6.0, 0),
             glow=1.0, head=(-12.0, 0, 0))
    land = P(root_z=0.0, hips_z=-0.22, knee_L=(56.0, 0, 0), knee_R=(56.0, 0, 0), thigh_L=(-40.0, -16.0, 0), thigh_R=(-40.0, 16.0, 0),
             ankle_L=(-16.0, 0, 0), ankle_R=(-16.0, 0, 0), spine=(34.0, 0, 0), shoulder_L=(-60.0, -16.0, 0),
             shoulder_R=(-60.0, 16.0, 0), elbow_L=(-4.0, 0, 0), elbow_R=(-4.0, 0, 0), fL1=(-80.0, -14.0, 0), fR1=(-80.0, 14.0, 0),
             fL2=(-66.0, 4.0, 0), fR2=(-66.0, -4.0, 0), glow=1.0)
    return keyed(t, [(0.0, P()), (0.2, crouch), (0.3, launch), (0.52, apex), (0.75, land), (0.86, land), (1.0, P())])


def a_cast_r(t):
    # Hands On: rears back, then lunges with both arms out to grab (the flails dangle from her wrists).
    rear = P(spine=(-10.0, 0, 0), chest=(-4.0, 0, 0), shoulder_L=(-40.0, -50.0, 0), shoulder_R=(-40.0, 50.0, 0),
             elbow_L=(-70.0, 0, 0), elbow_R=(-70.0, 0, 0), hips_z=-0.08, knee_L=(24.0, 0, 0), knee_R=(24.0, 0, 0), glow=0.6)
    lunge = P(spine=(32.0, 0, 0), chest=(8.0, 0, 0), head=(-10.0, 0, 0), shoulder_L=(-100.0, 8.0, 0), shoulder_R=(-100.0, -8.0, 0),
              elbow_L=(-12.0, 0, 0), elbow_R=(-12.0, 0, 0), thigh_L=(-40.0, -8.0, 0), knee_L=(40.0, 0, 0), thigh_R=(30.0, 8.0, 0),
              knee_R=(10.0, 0, 0), hips_y=-0.12, hips_z=-0.1, fL1=(50.0, -6.0, 0), fR1=(50.0, 6.0, 0), fL2=(40.0, 8.0, 0),
              fR2=(40.0, -8.0, 0), glow=1.0)
    hold = dict(lunge)
    hold.update(shoulder_L=(-96.0, 14.0, 0), shoulder_R=(-96.0, -14.0, 0), elbow_L=(-40.0, 0, 0), elbow_R=(-40.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.25, rear), (0.4, lunge), (0.8, hold), (1.0, hold)])


def a_death(t):
    stagger = P(spine=(-16.0, 0, 8.0), head=(-20.0, 0, 10.0), hips_y=0.08, shoulder_L=(10.0, -40.0, 0), shoulder_R=(10.0, 40.0, 0),
                fL1=(20.0, -30.0, 0), fR1=(20.0, 30.0, 0), glow=0.4)
    knees = P(hips_z=-0.42, thigh_L=(-80.0, -10.0, 0), knee_L=(100.0, 0, 0), thigh_R=(-80.0, 10.0, 0), knee_R=(100.0, 0, 0),
              ankle_L=(30.0, 0, 0), ankle_R=(30.0, 0, 0), spine=(20.0, 0, 0), head=(30.0, 0, 0), shoulder_L=(10.0, -30.0, 0),
              shoulder_R=(10.0, 30.0, 0), fL1=(-20.0, -40.0, 0), fR1=(-20.0, 40.0, 0), glow=0.2)
    fall = dict(knees)
    fall.update(root_x=80.0, root_z=0.06, hips_z=-0.5, spine=(6.0, 0, 0), head=(10.0, 0, 20.0), shoulder_L=(-160.0, -40.0, 0),
                shoulder_R=(-150.0, 50.0, 0), fL1=(60.0, -40.0, 0), fR1=(70.0, 40.0, 0), fL2=(80.0, -10.0, 0), fR2=(80.0, 10.0, 0),
                glow=0.0)
    return keyed(t, [(0.0, P()), (0.2, stagger), (0.5, knees), (0.82, fall), (1.0, fall)])


ANIMS = {
    "idle": (12, a_idle, True), "run": (12, a_run, True), "attack": (10, a_attack, False), "attack2": (10, a_attack2, False),
    "cast_q": (12, a_cast_q, False), "cast_w": (10, a_cast_w, False), "cast_e": (14, a_cast_e, False),
    "cast_r": (10, a_cast_r, False), "death": (14, a_death, False),
    "idle@jugg": (12, a_idle_jugg, True), "run@jugg": (12, a_run_jugg, True),
}


# ------------------------------------------------------------------ rocks ---

def render_rocks():
    """Four lit rock chunks for the particle effects, side by side (fx/rocks.png, 4 x 64 px)."""
    import random
    s = reset_scene("ava")
    for o in list(s.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o)
    s.render.resolution_x = 256
    s.render.resolution_y = 64
    s.camera.data.ortho_scale = 4.0
    s.camera.location = (0.0, -30.0 * math.cos(R(50.0)), 30.0 * math.sin(R(50.0)))
    rock = mat("rock", (0.2, 0.17, 0.14), 0.0, 0.85)
    rock2 = mat("rock2", (0.15, 0.13, 0.11), 0.0, 0.9)
    random.seed(4)
    for i in range(4):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.36, location=(-1.5 + i, 0, 0))
        o = bpy.context.active_object
        for v in o.data.vertices:
            v.co *= 0.75 + random.random() * 0.45
        o.scale = (1.0, 0.8 + 0.3 * random.random(), 0.75 + 0.3 * random.random())
        o.rotation_euler = (random.random() * 3, random.random() * 3, random.random() * 3)
        o.data.materials.append(rock if i % 2 == 0 else rock2)
        mod = o.modifiers.new("subd", "SUBSURF")
        mod.levels = mod.render_levels = 1
    os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
    render_to(os.path.join(OUT, "base", "rocks.png"))


def mmain():
    if WHAT == "rocks":
        render_rocks()
        return
    s = reset_scene("ava")
    s.camera.data.ortho_scale = ORTHO["maul"]
    s.render.resolution_x = s.render.resolution_y = RES
    s.cycles.samples = int(os.environ.get("MAUL_SAMPLES", "20"))
    build_maul()
    if WHAT == "preview":
        pdir = os.path.join(OUT, "preview")
        os.makedirs(pdir, exist_ok=True)
        pick = [("idle", 0.0), ("run", 0.25), ("attack", 0.34), ("attack", 0.5), ("attack2", 0.5), ("cast_q", 0.36),
                ("cast_q", 0.55), ("cast_w", 1.0), ("cast_e", 0.52), ("cast_e", 0.75), ("cast_r", 0.5), ("death", 1.0),
                ("idle@jugg", 0.0)]
        if ONLY:
            pick = [x for x in pick if x[0] in ONLY]
        dirs = [int(x) for x in os.environ.get("MAUL_DIRS", "1,6").split(",")]
        for name, t in pick:
            for d in dirs:
                apply_pose(ANIMS[name][1](t), yaw(d))
                render_to(os.path.join(pdir, "%s_%.2f_d%d.png" % (name.replace("@", "_"), t, d)))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.ortho_scale = 1.75
        cam.location = (cam.location[0], cam.location[1], cam.location[2] + 1.9)
        s.render.resolution_x = s.render.resolution_y = 192
        apply_pose(a_idle(0.25), yaw(2) + R(22.0))
        os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
        render_to(os.path.join(OUT, "base", "portrait.png"))
        return
    base = os.path.join(OUT, "base")
    dirs = [int(x) for x in os.environ.get("MAUL_DIRS", "0,1,2,3,4,5,6,7").split(",")]
    for name, (n, fn, loop) in ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in dirs:
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_pose(fn(t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", name, n, "frames x", len(dirs))


mmain()
