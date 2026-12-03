"""Renders Hackan the Slasher as 8-direction sprite frames (same camera, light and format as Ava, G. and Sir Bonk).

  blender -b --factory-startup --python tools/hackan_sprites/hackan_blender.py -- <out dir> <hackan|preview|portrait> [anim,anim...]
  (or: python tools/hackan_sprites/hackan_blender.py -- ...  with the "bpy" package from pip)
Frames go to <out dir>/hackan/<anim>/d<dir>_f<frame>.png (320 px). tools/hackan_sprites/pack.py makes the sheets.

The model is an original design built from primitives: a towering executioner-swordsman in a crimson hood with
two glowing eye slits, bare scarred arms in blood-stained wraps, a leather harness over a bare chest, an iron
pauldron, a tattered red sash and a huge single-edged, notched greatsword with a blood-red fuller. Poses come from
smooth curves (no keyframes). Particle pools (blood droplets, sparks, embers, mist) are placed per frame from
fixed random seeds, so every frame of a clip is reproducible. "rage" (his R) lights the eyes, the runes in the
fuller and the cracks in his skin and wraps him in rising embers.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))    # scene, materials, parts, easing, render helpers

import bpy  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hackan_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []
SAMPLES = int(os.environ.get("HACKAN_SAMPLES", "20"))

J.clear()
FX.clear()
# A big canvas (same pixels per meter as G.): the greatsword reaches far.
RES = 320
ORTHO["hackan"] = 3.8 * 320 / 256
BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (4.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (6.0, 0.0, 0.0),
    "shoulder_L": (-20.0, -14.0, 0.0), "elbow_L": (-30.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-14.0, 14.0, 0.0), "elbow_R": (-38.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-3.0, -8.0, 0.0), "knee_L": (6.0, 0.0, 0.0), "ankle_L": (-3.0, 0.0, 0.0),
    "thigh_R": (3.0, 8.0, 0.0), "knee_R": (6.0, 0.0, 0.0), "ankle_R": (-9.0, 0.0, 0.0),
    "sash1": (8.0, 0.0, 0.0), "sash2": (4.0, 0.0, 0.0), "flap1": (-6.0, 0.0, 0.0), "flap2": (-3.0, 0.0, 0.0),
    "blade": (-0.15, -0.35, -0.92), "sword_twist": 0.0,
    "blood": 0.0, "sparks": 0.0, "embers": 0.0, "mist": 0.0, "fx_t": 0.0,
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "spin": 0.0,
    "rage": 0.0, "trail": 0.0, "trail_rot": 0.0, "trail_tilt": 0.0, "trail_span": 140.0, "burst": 0.0, "shield": 0.0,
    "stab": 0.0,
})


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

def build_hackan():
    skin = mat("hk_skin", (0.62, 0.43, 0.34), 0.0, 0.48, sheen=0.05)
    skin_dk = mat("hk_skin_dk", (0.42, 0.26, 0.2), 0.0, 0.55)
    scar = mat("hk_scar", (0.55, 0.18, 0.16), 0.0, 0.5)
    hood = mat("hk_hood", (0.17, 0.008, 0.016), 0.0, 0.78, sheen=0.3)   # the dark red half-cloak
    hood_dk = mat("hk_hood_dk", (0.075, 0.004, 0.008), 0.0, 0.82)
    leather = mat("hk_leather", (0.07, 0.045, 0.035), 0.0, 0.55, coat=0.15)
    leather_lt = mat("hk_leather_lt", (0.16, 0.1, 0.07), 0.0, 0.6)
    cloth = mat("hk_cloth", (0.05, 0.045, 0.05), 0.0, 0.85)
    wrap = mat("hk_wrap", (0.7, 0.66, 0.57), 0.0, 0.85)   # bone-white bandages
    wrap_blood = mat("hk_wrap_blood", (0.32, 0.03, 0.03), 0.0, 0.55)
    iron = mat("hk_iron", (0.12, 0.115, 0.12), 0.9, 0.38)
    iron_dk = mat("hk_iron_dk", (0.045, 0.043, 0.047), 0.85, 0.48)
    bone = mat("hk_bone", (0.78, 0.74, 0.65), 0.2, 0.5)
    steel = mat("hk_steel", (0.2, 0.195, 0.2), 1.0, 0.3)   # blackened blade
    blood_m = mat("hk_blood", (0.3, 0.0, 0.01), 0.0, 0.12, coat=0.6)
    eye = mat("hk_eye", (1.0, 0.15, 0.1), 0.0, 0.4, emit=(1.0, 0.1, 0.05), strength=6.0)
    rune = mat("hk_rune", (0.6, 0.02, 0.02), 0.0, 0.4, emit=(1.0, 0.04, 0.02), strength=0.0)
    FX["rune_mat"] = rune
    FX["eye_mat"] = eye
    ember = mat("hk_ember", (1.0, 0.08, 0.04), 0.0, 0.4, emit=(1.0, 0.06, 0.03), strength=4.0)
    ember_soft = mat("hk_ember_soft", (0.9, 0.08, 0.05), 0.0, 0.4, emit=(1.0, 0.05, 0.04), strength=2.2)

    root = J["root"] = empty("root")
    FX["body_scale"] = 1.1
    hips = J["hips"] = empty("hips", (0, 0, 1.0), root)
    # Hips: dark trousers, a broad belt with a skull-less round iron buckle, the tattered red sash.
    part("cube", "pelvis", (0.42, 0.28, 0.2), (0, 0, 0), hips, cloth, subd=2)
    part("cyl", "belt", (0.47, 0.33, 0.1), (0, 0, 0.07), hips, leather, subd=1)
    part("cyl", "buckle", (0.13, 0.13, 0.04), (0, -0.165, 0.07), hips, iron, rot=(90, 0, 0), verts=16, bev=0.008)
    part("torus", "buckle_ring", (0.09, 0.09, 0.09), (0, -0.19, 0.07), hips, iron_dk, rot=(90, 0, 0), r2=0.15, verts=16)

    def strip(name, parent, w0, w1, h, m, curve=0.04):
        verts = []
        for z, w in ((0.0, w0), (-h, w1)):
            for k in range(5):
                u = k / 4.0 - 0.5
                verts.append((u * w, -curve * (1.0 - (2.0 * u) ** 2), z))
        faces = [(i, i + 1, i + 6, i + 5) for i in range(4)]
        return poly(name, verts, faces, parent, m, solidify=0.02)

    # Front flap (red sash, ragged hem) and the long back sash.
    f1 = J["flap1"] = empty("flap1", (0, -0.17, 0.02), hips)
    strip("flapm1", f1, 0.26, 0.24, 0.28, leather_lt)
    f2 = J["flap2"] = empty("flap2", (0, 0, -0.28), f1)
    strip("flapm2", f2, 0.24, 0.2, 0.2, leather_lt)
    for i, x in enumerate((-0.08, 0.0, 0.08)):
        part("cone", "flaprag%d" % i, (0.07, 0.02, 0.09), (x, 0.0, -0.22), f2, leather_lt, rot=(0, 0, 0), r2=0.0, verts=4)
    s1 = J["sash1"] = empty("sash1", (0.06, 0.17, 0.05), hips)
    strip("sashm1", s1, 0.3, 0.32, 0.36, hood, curve=-0.04)
    s2 = J["sash2"] = empty("sash2", (0, 0, -0.36), s1)
    strip("sashm2", s2, 0.32, 0.3, 0.3, hood, curve=-0.04)
    for i, x in enumerate((-0.11, 0.0, 0.11)):
        part("cone", "sashrag%d" % i, (0.08, 0.02, 0.12), (x, 0.0, -0.33), s2, hood, r2=0.0, verts=4)

    spine = J["spine"] = empty("spine", (0, 0, 0.1), hips)
    # A heavy, bare upper body: belly, broad chest, scars; a crossed leather harness with iron rings.
    part("cube", "abdomen", (0.38, 0.26, 0.24), (0, 0, 0.08), spine, leather, subd=2)
    for k in range(3):
        part("cube", "tasset%d" % k, (0.36 - 0.03 * k, 0.28, 0.07), (0, -0.01, 0.12 - 0.07 * k), spine, iron_dk if k % 2 else iron, bev=0.015)
    chest = J["chest"] = empty("chest", (0, 0, 0.2), spine)
    part("cube", "torso", (0.58, 0.36, 0.38), (0, 0, 0.11), chest, leather, subd=2)
    part("sphere", "breastplate", (0.5, 0.3, 0.36), (0, -0.07, 0.14), chest, iron_dk, subd=1)
    part("cube", "plate_ridge", (0.04, 0.05, 0.3), (0, -0.215, 0.14), chest, iron, bev=0.01)
    part("cube", "trap", (0.4, 0.26, 0.12), (0, 0.02, 0.3), chest, iron_dk, subd=2)
    part("torus", "gorget", (0.24, 0.24, 0.24), (0, 0, 0.36), chest, iron, r2=0.22, verts=20)
    for i, (x, z, r) in enumerate(((0.08, 0.2, 35), (-0.1, 0.06, -25), (0.15, 0.0, 60))):
        part("cube", "chest_scar%d" % i, (0.16, 0.015, 0.014), (x, -0.225, z), chest, bone, rot=(0, r, 0))   # bright scratches in the plate
    for sx, nm in ((1.0, "a"), (-1.0, "b")):
        part("cube", "harness_" + nm, (0.07, 0.4, 0.66), (0.0, 0.0, 0.14), chest, leather, rot=(0, 34 * sx, 0), bev=0.01)
    part("cube", "harness_f", (0.07, 0.04, 0.66), (0.0, -0.19, 0.14), chest, leather, rot=(0, 34, 0), bev=0.008)
    part("cube", "harness_f2", (0.07, 0.04, 0.66), (0.0, -0.19, 0.14), chest, leather, rot=(0, -34, 0), bev=0.008)
    part("torus", "harness_ring", (0.09, 0.09, 0.09), (0, -0.215, 0.15), chest, iron, rot=(90, 0, 0), r2=0.18, verts=16)
    # Skin cracks that glow during his R ("rage").
    FX["cracks"] = []
    for i, (x, z, r) in enumerate(((0.1, 0.12, 70), (-0.08, 0.2, -50), (0.0, 0.0, 10), (-0.15, 0.05, 80))):
        FX["cracks"].append(part("cube", "crack%d" % i, (0.12, 0.012, 0.012), (x, -0.226, z), chest, ember_soft, rot=(0, r, 0)))

    # The hood's mantle draped over his shoulders and upper back, with a ragged hem.
    part("sphere", "mantle", (0.42, 0.46, 0.3), (-0.17, 0.06, 0.3), chest, hood, rot=(0, -14, 0), subd=1)
    part("sphere", "mantle_dk", (0.38, 0.44, 0.22), (-0.18, 0.07, 0.24), chest, hood_dk, rot=(0, -14, 0), subd=1)
    for i in range(7):
        a = math.radians(200 + 12 * i)
        part("cone", "mantle_rag%d" % i, (0.09, 0.03, 0.12), (math.cos(a) * 0.24 - 0.12, math.sin(a) * -0.2 + 0.12, 0.12), chest, hood_dk,
             rot=(180, 0, 0), r2=0.0, verts=4)
    neck = empty("neck", (0, 0, 0.34), chest)
    part("cyl", "neckm", (0.17, 0.17, 0.12), (0, 0, 0.03), neck, leather)
    head = J["head"] = empty("head", (0, 0, 0.08), neck)
    head.scale = (1.05, 1.05, 1.05)
    # Executioner's hood: a crimson cowl over the head and shoulders, two burning eye slits.
    # A blackened, dented great helm with a bone-white crest ridge, a dark visor slit and burning eyes.
    part("cyl", "helm", (0.27, 0.29, 0.34), (0, 0.0, 0.1), head, iron_dk, verts=20, bev=0.02)
    part("sphere", "helm_top", (0.27, 0.29, 0.16), (0, 0.0, 0.26), head, iron_dk, subd=1)
    part("cube", "helm_crest", (0.03, 0.3, 0.035), (0, 0.0, 0.335), head, iron, bev=0.01)
    part("cube", "visor", (0.25, 0.04, 0.05), (0, -0.142, 0.125), head, mat("hk_visor", (0.01, 0.0, 0.0), 0.0, 0.9), bev=0.005)
    part("cube", "helm_brow", (0.27, 0.05, 0.035), (0, -0.15, 0.165), head, iron, bev=0.008)
    for k in range(4):
        part("cube", "breath%d" % k, (0.012, 0.03, 0.07), (-0.06 + 0.04 * k, -0.15, 0.02), head, iron)
    part("cube", "helm_dent", (0.08, 0.02, 0.012), (0.08, -0.145, 0.22), head, bone, rot=(0, 30, 0))
    for sx, nm in ((1.0, "L"), (-1.0, "R")):
        FX["eye_" + nm] = part("cube", "eye_" + nm, (0.065, 0.02, 0.022), (0.06 * sx, -0.162, 0.125), head, eye, rot=(0, -12 * sx, 0))


    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.33 * sx, 0, 0.24), chest)
        part("sphere", "delt_" + side, (0.24, 0.24, 0.22), (0.02 * sx, 0, 0.0), sh, leather if side == "L" else hood)
        if side == "L":
            # One big iron pauldron with three plates and a spike, strapped on.
            part("sphere", "pauldron", (0.38, 0.4, 0.16), (0.06, 0, 0.08), sh, iron, rot=(0, 22, 0), subd=1)
            part("sphere", "pauldron2", (0.34, 0.36, 0.13), (0.11, 0, -0.01), sh, iron_dk, rot=(0, 34, 0), subd=1)
            part("sphere", "pauldron3", (0.3, 0.32, 0.11), (0.15, 0, -0.08), sh, iron, rot=(0, 46, 0), subd=1)
            for k in range(3):
                part("sphere", "rivet%d" % k, (0.035, 0.035, 0.035), (0.04 + 0.05 * k, -0.15, 0.1 - 0.06 * k), sh, iron_dk, verts=8)
            part("cone", "pspike", (0.07, 0.07, 0.22), (0.12, 0, 0.2), sh, iron, rot=(0, 28, 0), r2=0.0, verts=12)
            part("cone", "pspike2", (0.05, 0.05, 0.15), (0.12, 0.1, 0.16), sh, iron, rot=(-25, 28, 0), r2=0.0, verts=12)
        part("cyl", "upperarm_" + side, (0.17, 0.17, 0.3), (0, 0, -0.15), sh, cloth)
        part("sphere", "bicep_" + side, (0.15, 0.13, 0.2), (0, -0.04, -0.14), sh, leather)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.3), sh)
        part("sphere", "elb_" + side, (0.14, 0.14, 0.13), (0, 0, 0), el, iron)
        # Forearms wrapped in cloth, stained with blood toward the hands.
        part("cone", "forearm_" + side, (0.15, 0.15, 0.27), (0, 0, -0.13), el, wrap, r2=0.72)
        for k in range(3):
            part("torus", "wrapband%d_%s" % (k, side), (0.15 - 0.012 * k, 0.15 - 0.012 * k, 0.1), (0, 0, -0.06 - 0.07 * k), el,
                 wrap_blood if k == 2 else wrap, r2=0.12, verts=16)
        part("cube", "bracer_" + side, (0.13, 0.08, 0.12), (0, -0.06, -0.17), el, leather, bev=0.01)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.28), el)
        part("sphere", "hand_" + side, (0.12, 0.11, 0.13), (0, 0, -0.04), wr, leather)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.13 * sx, 0, -0.05), hips)
        part("cyl", "thighm_" + side, (0.21, 0.21, 0.46), (0, 0, -0.22), th, cloth)
        part("cube", "thighstrap_" + side, (0.22, 0.22, 0.05), (0, 0, -0.3), th, leather, bev=0.01)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.46), th)
        part("sphere", "kneecap_" + side, (0.16, 0.16, 0.15), (0, -0.05, 0), kn, iron)
        part("cone", "greave_" + side, (0.18, 0.18, 0.42), (0, 0, -0.2), kn, iron_dk, r2=0.78)
        part("cube", "greave_ridge_" + side, (0.04, 0.05, 0.34), (0, -0.09, -0.19), kn, iron, bev=0.008)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.43), kn)
        part("cube", "boot_" + side, (0.17, 0.3, 0.12), (0, -0.06, -0.01), an, leather, bev=0.025)
        part("cube", "toecap_" + side, (0.17, 0.08, 0.1), (0, -0.19, 0.0), an, iron_dk, bev=0.02)

    # The greatsword in the right hand: grip along +y of the wrist (pommel), blade along -y.
    sw = FX["sword"] = empty("sword", (0, 0, -0.05), J["wrist_R"])
    sw.scale = (0.9, 0.9, 0.9)
    part("cyl", "grip", (0.055, 0.055, 0.5), (0, 0.12, 0), sw, leather, rot=(90, 0, 0), verts=12)
    for k in range(4):
        part("torus", "gripwrap%d" % k, (0.065, 0.065, 0.065), (0, -0.04 + 0.1 * k, 0), sw, leather_lt, rot=(90, 0, 0), r2=0.18, verts=12)
    part("sphere", "pommel", (0.11, 0.11, 0.11), (0, 0.4, 0), sw, iron)
    part("cone", "pommel_spike", (0.05, 0.05, 0.1), (0, 0.48, 0), sw, iron, rot=(-90, 0, 0), r2=0.0, verts=8)
    part("cube", "guard", (0.5, 0.09, 0.08), (0, -0.14, 0), sw, iron_dk, bev=0.02)
    for sx in (1.0, -1.0):
        part("cone", "guard_tip%d" % int(sx), (0.07, 0.07, 0.1), (0.27 * sx, -0.17, 0), sw, iron, rot=(0, 0, 90 * sx + 20 * sx), r2=0.0, verts=8)
    # Blade: broad, single-edged, a notched spine (+x) and a clipped tip; outline in the x-y plane.
    L = 1.65
    out = [(-0.16, -0.18), (-0.19, -0.6), (-0.2, -1.1), (-0.18, -1.5), (-0.1, -1.72), (0.02, -1.86), (0.11, -1.62)]
    spine_pts = []
    n_notch = 7
    for k in range(n_notch * 2 + 1):
        y = -1.55 + (1.37 * k / (n_notch * 2))
        x = 0.13 if k % 2 == 0 else 0.095
        spine_pts.append((x, y))
    spine_pts.append((0.13, -0.18))
    outline = out + spine_pts
    verts = [(x, y, 0.0) for x, y in outline]
    b = poly("blade", verts, [tuple(range(len(verts)))], sw, steel, solidify=0.045)
    b.modifiers["solid"].offset = 0.0
    # Edge bevel strip and blood on the cutting edge, a red fuller with runes (lit by "rage").
    FX["edge_mat"] = mat("hk_edge", (0.9, 0.2, 0.2), 0.6, 0.15, emit=(1.0, 0.06, 0.05), strength=2.5)
    part("cube", "edge", (0.03, 1.3, 0.05), (-0.185, -0.92, 0), sw, FX["edge_mat"])
    part("cube", "fuller", (0.05, 1.15, 0.052), (0.0, -0.85, 0), sw, mat("hk_fuller", (0.03, 0.0, 0.0), 0.6, 0.3))
    FX["runes"] = []
    for k in range(5):
        FX["runes"].append(part("cube", "rune%d" % k, (0.035, 0.08, 0.056), (0.0, -0.42 - 0.22 * k, 0), sw, rune, rot=(0, 0, 18 if k % 2 else -18)))
    for k, (y, s) in enumerate(((-1.25, 0.12), (-0.95, 0.09), (-1.5, 0.08), (-0.7, 0.07))):
        part("sphere", "bloodstain%d" % k, (s, s * 1.6, 0.06), (-0.14, y, 0), sw, blood_m)
    FX["sword_glow"] = part("cube", "sword_glow", (0.36, 1.6, 0.03), (-0.02, -0.98, 0), sw,
                            mat("hk_sword_glow", (0.8, 0.05, 0.05), 0.0, 0.5, emit=(1.0, 0.05, 0.05), strength=1.2, alpha=0.35))

    # Swing trail: a flat blood-red arc around him, shown during big swings (span set per pose).
    tr = FX["trail_root"] = empty("trail_root", (0, 0, 1.15), root)
    FX["trail_m"] = mat("hk_trail", (0.5, 0.0, 0.02), 0.0, 0.5, emit=(0.9, 0.02, 0.04), strength=2.0, alpha=0.32)
    FX["trail_core_m"] = mat("hk_trail_core", (1.0, 0.55, 0.5), 0.0, 0.5, emit=(1.0, 0.45, 0.4), strength=3.0, alpha=0.55)
    FX["trail"] = None
    FX["burst"] = part("torus", "hkburst", (1.0, 1.0, 1.0), (0, 0, 0.03), root, ember, r2=0.035, verts=48)
    FX["aura"] = part("sphere", "hkaura", (1.35, 1.35, 1.7), (0, 0, 1.05), root, mat("hk_aura", (0.9, 0.05, 0.05), 0.0, 0.2,
                      emit=(1.0, 0.05, 0.04), strength=0.35, alpha=0.07))

    # Particle pools: each particle has fixed random seeds; apply_particles places them every frame.
    rnd = random.Random(11)
    drop_dk = mat("hk_drop_dk", (0.18, 0.0, 0.01), 0.0, 0.1, coat=0.8)
    spark_m = mat("hk_spark", (1.0, 0.35, 0.25), 0.0, 0.4, emit=(1.0, 0.3, 0.2), strength=4.0)
    PS["blood"] = [(part("sphere", "bld%d" % i, (0.03, 0.03, 0.03), (0, 0, 0), tr, blood_m if i % 3 else drop_dk, verts=10),
                    [rnd.random() for _ in range(6)]) for i in range(140)]
    PS["sparks"] = [(part("sphere", "spk%d" % i, (0.03, 0.03, 0.03), (0, 0, 0), tr, spark_m if i % 3 else ember, verts=8),
                     [rnd.random() for _ in range(5)]) for i in range(80)]
    PS["embers"] = [(part("sphere", "emb%d" % i, (0.03, 0.03, 0.03), (0, 0, 0), root, ember if i % 3 else ember_soft, verts=8),
                     [rnd.random() for _ in range(5)]) for i in range(90)]
    PS["mist"] = []   # red mist is drawn in the game (HackanFx); hard-edged spheres looked like blobs in the sheets
    PS["eruption"] = [(part("sphere", "eru%d" % i, (0.04, 0.04, 0.04), (0, 0, 0), root, blood_m if i % 2 else drop_dk, verts=10),
                       [rnd.random() for _ in range(6)]) for i in range(90)]


PS = {}
_trail_key = [None]


def make_trail(span, inner=0.5, outer=1.35):
    """The swing arc mesh for a span in degrees (rebuilt only when the span changes)."""
    key = round(span)
    if _trail_key[0] == key and FX.get("trail") is not None:
        return
    for k in ("trail", "trail_core"):
        o = FX.get(k)
        if o is not None:
            bpy.data.objects.remove(o, do_unlink=True)
    n = 30
    for k, (r0, r1, m) in (("trail", (inner, outer, FX["trail_m"])), ("trail_core", (outer - 0.12, outer - 0.03, FX["trail_core_m"]))):
        pts = []
        for i in range(n + 1):
            a = math.radians(-span * 0.5 + span * i / n)
            # Thicker toward the leading edge (+span), thin at the tail.
            w = (i / n) ** 0.7
            pts.append((math.cos(a) * (r1 - (r1 - r0) * w), math.sin(a) * (r1 - (r1 - r0) * w), 0.0))
            pts.append((math.cos(a) * r1, math.sin(a) * r1, 0.0))
        faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)]
        FX[k] = poly(k, pts, faces, FX["trail_root"], m)
    _trail_key[0] = key


def apply_particles(p):
    if os.environ.get("HACKAN_NO_PARTICLES"):
        # The game draws blood, sparks and embers itself (scripts/vfx/hackan_fx.gd); leaving them out of the sheets
        # keeps the frames tight and the files small.
        for pool in PS.values():
            for o, _r in pool:
                o.hide_render = True
        return
    t = p["fx_t"]
    # Blood flung off the blade along the swing (radially outward, falling).
    bl = min(p["blood"], 1.4)
    pool = PS["blood"]
    n = int(len(pool) * bl / 1.4) if bl > 0.04 else 0
    span = p["trail_span"]
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        a = R(-span * 0.5 + span * r[0])
        fly = (r[1] + 1.6 * t) % 1.0
        rad = 0.7 + 0.7 * r[2] + 1.1 * fly
        o.location = (math.cos(a) * rad, math.sin(a) * rad, (r[3] - 0.4) * 0.35 + 0.45 * fly * (1.0 - fly) * 2.0 - 0.9 * fly * fly)
        s = (0.028 + 0.05 * r[4]) * (1.1 - 0.5 * fly)
        o.scale = (s * (1.0 + 2.2 * r[5]), s, s)
        o.rotation_euler = (0, 0, a + R(90.0))
    spk = min(p["sparks"], 1.4)
    pool = PS["sparks"]
    n = int(len(pool) * spk / 1.4) if spk > 0.05 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        a = R(-span * 0.5 + span * r[0])
        fly = (r[1] + 2.0 * t) % 1.0
        rad = 0.9 + 0.5 * r[2] + 0.6 * fly
        o.location = (math.cos(a) * rad, math.sin(a) * rad, (r[3] - 0.5) * 0.4 + 0.25 * fly * (r[4] - 0.3))
        s = (0.018 + 0.025 * r[4]) * (1.15 - fly)
        o.scale = (s * 3.5, s, s)
        o.rotation_euler = (0, 0, a + R(25.0))
    # Embers rise around him while he rages (the loop closes at t = 1).
    rage = max(p["rage"], p["embers"])
    pool = PS["embers"]
    n = int(len(pool) * 0.65 * min(rage, 1.0)) if rage > 0.12 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        h = (r[0] + t * (1 + i % 2)) % 1.0
        a = TAU * r[1] + 1.8 * h * (1 if i % 2 else -1)
        rad = 0.28 + 0.6 * r[2] + 0.2 * h
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.1 + 2.4 * h)
        s = (0.03 + 0.035 * r[3]) * (1.0 - h) ** 0.6
        o.scale = (s, s, s * 1.8)
    # Red mist hanging around him (W roar, R, death).
    mi = p["mist"]
    pool = PS["mist"]
    n = int(len(pool) * min(mi, 1.0)) if mi > 0.05 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        a = TAU * r[0] + t * 0.8
        rad = 0.5 + 0.7 * r[1]
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.2 + 1.4 * r[2])
        s = (0.18 + 0.22 * r[3]) * (0.7 + 0.5 * mi)
        o.scale = (s, s, s * 0.8)
    # Eruption: a fountain of blood around him (W, R): "burst" 0 -> 1 is the flight.
    b = p["burst"]
    pool = PS["eruption"]
    show = 0.02 < b < 0.98
    for i, (o, r) in enumerate(pool):
        o.hide_render = not show
        if not show:
            continue
        a = TAU * r[0]
        rad = (0.2 + 1.6 * b) * (0.35 + 0.65 * r[1])
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.6 + (0.8 + 1.6 * r[2]) * 4.0 * b * (1.0 - b) - 0.6 * b)
        s = (0.035 + 0.05 * r[3]) * (1.0 - 0.4 * b)
        o.scale = (s, s, s * (1.0 + 1.5 * r[4]))


def apply_hackan(p, yaw_):
    root = J["root"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), yaw_ + R(p["spin"]))
    root.location = (0, 0, p["root_z"])
    root.scale = (FX["body_scale"],) * 3
    J["hips"].location = (0, p["hips_y"], 1.0 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    # The blade points along "blade" (a direction in his own space: -y forward, +z up, -x his right), whatever the
    # arm does: the wrist turns the sword so its tip (-y) follows the direction and its flat faces up.
    sw = FX["sword"]
    bpy.context.view_layer.update()
    d = Vector(p["blade"])
    if d.length < 1e-4:
        d = Vector((0.0, -1.0, 0.0))
    d.normalize()
    w_rot = J["wrist_R"].matrix_world.to_quaternion()
    r_rot = root.matrix_world.to_quaternion()
    d_local = w_rot.inverted() @ (r_rot @ d)
    q = d_local.to_track_quat("-Y", "Z")
    sw.rotation_euler = (q.to_matrix() @ Matrix.Rotation(R(p["sword_twist"]), 3, "Y")).to_euler("XYZ")
    sw.location = (0, -0.45 * p["stab"], -0.05)
    rage = p["rage"]
    FX["rune_mat"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.4 + 9.0 * rage
    FX["eye_mat"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 4.0 + 10.0 * rage
    FX["edge_mat"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 2.5 + 14.0 * rage
    for c in FX["cracks"]:
        c.hide_render = rage < 0.3
    FX["sword_glow"].hide_render = rage < 0.25 and p["trail"] < 0.3
    FX["aura"].hide_render = p["shield"] < 0.05
    FX["aura"].scale = (1.35 * p["shield"], 1.35 * p["shield"], 1.7 * p["shield"])
    make_trail(p["trail_span"])
    for k in ("trail", "trail_core"):
        FX[k].hide_render = p["trail"] < 0.05
    tr = FX["trail_root"]
    tr.rotation_euler = (R(p["trail_tilt"]), 0, R(p["trail_rot"]))
    s = 0.8 + 0.3 * p["trail"]
    tr.scale = (s, s, s)
    b = p["burst"]
    FX["burst"].hide_render = b < 0.02 or b > 0.97
    FX["burst"].scale = (0.3 + 1.6 * b, 0.3 + 1.6 * b, 1.0)
    apply_particles(p)


# ------------------------------------------------------------- animation ---

def legs(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 5.0, -8.0, 0.0), "thigh_R": (amp * s - 5.0, 8.0, 0.0),
        "knee_L": (8.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (8.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 9.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -8.0 * s), "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


def cloth(p, base, amp, ph):
    p.update(sash1=(base + amp * math.sin(ph), 0, 0), sash2=(base * 0.5 + amp * math.sin(ph - 0.9), 0, 0),
             flap1=(-base * 0.5 - amp * 0.6 * math.sin(ph + 0.4), 0, 0), flap2=(-base * 0.3 - amp * 0.6 * math.sin(ph - 0.5), 0, 0))
    return p


def a_idle(t):
    # A slow, heavy breath; the greatsword hangs from his right hand, its tip near the ground.
    ph = t * TAU
    s = math.sin(ph)
    p = P(spine=(4.0 + 2.0 * s, 0, 0), chest=(2.0 - 1.0 * s, 0, 0), head=(6.0 - 1.5 * s, 0, 3.0 * math.sin(ph + 1)), hips_z=0.008 * s,
          shoulder_R=(-14.0 + 2.0 * s, 14.0, 0), shoulder_L=(-20.0 + 2.5 * s, -14.0, 0), blade=(-0.15, -0.35 + 0.03 * s, -0.92))
    return cloth(p, 8.0, 2.0, ph)


def a_idle_rage(t):
    p = a_idle(t)
    ph = t * TAU
    p.update(rage=1.0, spine=(10.0 + 1.5 * math.sin(ph * 2), 0, 0), head=(-2.0, 0, 4.0 * math.sin(ph)), shoulder_L=(-40.0, -30.0, 0),
             elbow_L=(-70.0, 0, 0), blade=(-0.3, -0.4, -0.86), hips_z=-0.04, thigh_L=(-14.0, -12.0, 0), thigh_R=(10.0, 12.0, 0), knee_L=(16.0, 0, 0), knee_R=(14.0, 0, 0))
    return p


def a_run(t):
    ph = t * TAU
    p = legs(P(), 46.0, 84.0, 18.0, 0.065, ph)
    s = math.sin(ph)
    # The sword trails behind him at the hip, edge down.
    p.update(shoulder_R=(25.0 - 18.0 * s, 26.0, 0), elbow_R=(-25.0, 0, 0), blade=(-0.2, 0.75, -0.6),
             shoulder_L=(-30.0 + 42.0 * s, -12.0, 0), elbow_L=(-80.0, 0, 0), head=(-6.0, 0, -6.0 * s), hips_z=0.03 - 0.075 * abs(s))
    return cloth(p, 50.0, 9.0, 2 * ph)


def a_run_rage(t):
    p = a_run(t)
    p.update(rage=1.0)
    return p


def a_attack(t):
    # A heavy diagonal down-slash from over his right shoulder to his left hip.
    wind = P(shoulder_R=(-150.0, 50.0, 0), elbow_R=(-70.0, 0, 0), blade=(-0.35, 0.45, 0.82), chest=(0, 0, -30.0), hips=(0, 0, -10.0),
             spine=(-4.0, 0, 0), shoulder_L=(-60.0, -10.0, 0), elbow_L=(-60.0, 0, 0), head=(2.0, 0, 14.0), thigh_R=(16.0, 9.0, 0),
             knee_R=(20.0, 0, 0))
    hit = P(shoulder_R=(-60.0, -40.0, 0), elbow_R=(-8.0, 0, 0), blade=(0.6, -0.6, -0.5), chest=(8.0, 0, 34.0), hips=(0, 0, 12.0),
            spine=(22.0, 0, 0), shoulder_L=(-40.0, -40.0, 0), elbow_L=(-40.0, 0, 0), thigh_L=(-26.0, -9.0, 0), knee_L=(28.0, 0, 0),
            hips_z=-0.07, trail=0.7, trail_rot=-60.0, trail_tilt=45.0, trail_span=130.0, sword_twist=90.0, blood=0.5)
    after = dict(hit)
    after.update(chest=(8.0, 0, 42.0), trail=0.0, blade=(0.75, -0.3, -0.55), blood=0.9, sparks=0.4)
    return keyed(t, [(0.0, P()), (0.32, wind), (0.47, hit), (0.62, after), (1.0, P())])


def a_attack2(t):
    # A flat backhand sweep from left to right.
    wind = P(shoulder_R=(-80.0, -60.0, 0), elbow_R=(-60.0, 0, 0), blade=(0.85, -0.3, 0.1), chest=(0, 0, 36.0), hips=(0, 0, 12.0),
             shoulder_L=(-50.0, -20.0, 0), elbow_L=(-60.0, 0, 0), head=(4.0, 0, -16.0), thigh_L=(14.0, -9.0, 0), knee_L=(18.0, 0, 0))
    hit = P(shoulder_R=(-85.0, 60.0, 0), elbow_R=(-10.0, 0, 0), blade=(-0.85, -0.45, 0.0), chest=(6.0, 0, -36.0), hips=(0, 0, -12.0),
            spine=(12.0, 0, 0), shoulder_L=(-30.0, -20.0, 0), elbow_L=(-40.0, 0, 0), thigh_R=(-22.0, 9.0, 0), knee_R=(24.0, 0, 0),
            hips_z=-0.05, trail=0.65, trail_rot=60.0, trail_span=130.0, blood=0.5)
    after = dict(hit)
    after.update(chest=(6.0, 0, -44.0), trail=0.0, blood=0.9, sparks=0.5)
    return keyed(t, [(0.0, P()), (0.3, wind), (0.46, hit), (0.6, after), (1.0, P())])


def a_attack_rage(t):
    p = a_attack(t)
    p.update(rage=1.0, blood=p["blood"] * 1.3)
    return p


# Q: the ready pose (the sweep comes 1s later as cast_q_recast).
CHARGE = P(shoulder_R=(-60.0, 80.0, 0), elbow_R=(-20.0, 0, 0), blade=(-0.6, 0.75, 0.1), chest=(0, 0, -50.0), hips=(0, 0, -16.0),
           spine=(14.0, 0, 0), shoulder_L=(-70.0, 20.0, 0), elbow_L=(-70.0, 0, 0), head=(6.0, 0, 30.0), hips_z=-0.12,
           thigh_L=(-30.0, -14.0, 0), knee_L=(38.0, 0, 0), thigh_R=(20.0, 14.0, 0), knee_R=(30.0, 0, 0), ankle_L=(-8.0, 0, 0),
           sash1=(30.0, 0, 0), embers=0.35)


def a_cast_q(t):
    return keyed(t, [(0.0, P()), (0.45, CHARGE), (1.0, dict(CHARGE, embers=0.6))])


def a_cast_q_sweep(t):
    # The 180-degree sweep: from far right around the front to far left, a spray of blood off the blade.
    mid = P(shoulder_R=(-88.0, 10.0, 0), elbow_R=(-4.0, 0, 0), blade=(0.0, -1.0, 0.05), chest=(8.0, 0, 0.0), hips=(0, 0, 0.0),
            spine=(18.0, 0, 0), shoulder_L=(-50.0, -30.0, 0), elbow_L=(-40.0, 0, 0), hips_z=-0.12, thigh_L=(-28.0, -14.0, 0),
            knee_L=(34.0, 0, 0), thigh_R=(20.0, 14.0, 0), knee_R=(26.0, 0, 0), trail=1.0, trail_rot=-20.0, trail_span=110.0,
            blood=1.0, sparks=0.8)
    end = P(shoulder_R=(-85.0, -70.0, 0), elbow_R=(-6.0, 0, 0), blade=(0.8, 0.5, 0.0), chest=(6.0, 0, 52.0), hips=(0, 0, 18.0),
            spine=(16.0, 0, 0), shoulder_L=(-20.0, -40.0, 0), elbow_L=(-30.0, 0, 0), hips_z=-0.1, thigh_L=(-20.0, -14.0, 0),
            knee_L=(26.0, 0, 0), thigh_R=(24.0, 14.0, 0), knee_R=(30.0, 0, 0), trail=1.2, trail_rot=0.0, trail_span=180.0,
            blood=1.4, sparks=1.0, sword_twist=0.0)
    settle = dict(end)
    settle.update(trail=0.0, blood=1.0, sparks=0.2)
    return keyed(t, [(0.0, dict(CHARGE)), (0.18, mid), (0.36, end), (0.55, settle), (1.0, P())])


# W: Massacre - a roar, blood bursting around him, the red shell flaring.
def a_cast_w(t):
    roar = P(spine=(-16.0, 0, 0), chest=(-8.0, 0, 0), head=(-28.0, 0, 0), shoulder_R=(-40.0, 75.0, 0), elbow_R=(-30.0, 0, 0),
             blade=(-0.8, 0.0, 0.6), shoulder_L=(-40.0, -75.0, 0), elbow_L=(-30.0, 0, 0), shield=1.25, rage=0.6, mist=0.8,
             thigh_L=(-10.0, -16.0, 0), thigh_R=(10.0, 16.0, 0), hips_z=-0.05)
    return keyed(t, [(0.0, P()), (0.25, dict(roar, burst=0.05)), (0.5, dict(roar, burst=0.45)), (0.75, dict(roar, burst=0.9, shield=1.0)),
                     (1.0, P(shield=0.0, rage=0.0, mist=0.2))])


# E: Bleed with me - the sword rises overhead (wind-up, frames 0-6), then comes down in one straight cut.
def a_cast_e(t):
    up = P(shoulder_R=(-178.0, 6.0, 0), elbow_R=(-30.0, 0, 0), blade=(0.0, 0.45, 0.9), shoulder_L=(-170.0, -6.0, 0),
           elbow_L=(-34.0, 0, 0), spine=(-12.0, 0, 0), head=(-12.0, 0, 0), chest=(-4.0, 0, 0), 
           thigh_L=(-14.0, -10.0, 0), knee_L=(16.0, 0, 0), embers=0.4)
    cut = P(shoulder_R=(-55.0, 6.0, 0), elbow_R=(-4.0, 0, 0), blade=(0.0, -0.8, -0.6), shoulder_L=(-50.0, -6.0, 0), elbow_L=(-10.0, 0, 0),
            spine=(34.0, 0, 0), head=(18.0, 0, 0), hips_z=-0.12, thigh_L=(-36.0, -9.0, 0), knee_L=(40.0, 0, 0), ankle_L=(-10.0, 0, 0),
            trail=1.0, trail_rot=-90.0, trail_tilt=85.0, trail_span=120.0, sword_twist=90.0, sparks=0.8, blood=0.8)
    after = dict(cut)
    after.update(trail=0.0, blood=1.2, sparks=0.5)
    return keyed(t, [(0.0, P()), (0.43, up), (0.5, cut), (0.66, after), (1.0, P())])


# R: Hackan will Hacken - he drives the blade into the ground, a fountain of blood, then rises burning.
def a_cast_r(t):
    raise_ = P(shoulder_R=(-175.0, 10.0, 0), elbow_R=(-20.0, 0, 0), blade=(0.0, 0.1, 1.0), shoulder_L=(-170.0, -10.0, 0),
               elbow_L=(-24.0, 0, 0), spine=(-16.0, 0, 0), head=(-24.0, 0, 0), sword_twist=90.0, rage=0.4, root_z=0.06)
    plunge = P(shoulder_R=(-40.0, 6.0, 0), elbow_R=(-4.0, 0, 0), blade=(0.0, -0.3, -0.95), spine=(40.0, 0, 0), hips_z=-0.32,
               thigh_L=(-60.0, -10.0, 0), knee_L=(82.0, 0, 0), thigh_R=(30.0, 10.0, 0), knee_R=(70.0, 0, 0), ankle_L=(-20.0, 0, 0),
               shoulder_L=(-38.0, -6.0, 0), elbow_L=(-8.0, 0, 0), rage=1.0, sword_twist=90.0, burst=0.05, sparks=1.0, mist=0.6)
    rise = P(rage=1.0, spine=(-10.0, 0, 0), head=(-20.0, 0, 0), shoulder_R=(-40.0, 70.0, 0), elbow_R=(-20.0, 0, 0), blade=(-0.6, 0.1, 0.8),
             shoulder_L=(-40.0, -70.0, 0), elbow_L=(-20.0, 0, 0), burst=0.75, mist=1.0, shield=0.9)
    return keyed(t, [(0.0, P()), (0.3, raise_), (0.45, plunge), (0.6, dict(plunge, burst=0.35)), (0.85, rise), (1.0, P(rage=1.0, mist=0.4))])


def a_hurt(t):
    hit = P(spine=(-14.0, 0, 6.0), head=(-20.0, 0, 10.0), hips_y=0.05, shoulder_L=(-10.0, -30.0, 0), knee_L=(14.0, 0, 0),
            knee_R=(14.0, 0, 0), hips_z=-0.03, blade=(-0.1, -0.3, -0.95), blood=0.3)
    return keyed(t, [(0.0, P()), (0.18, hit), (0.35, hit), (1.0, P())])


def a_stun(t):
    sway = 0.0 if t < 0.4 else math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(20.0, 0, 6.0 * sway), head=(28.0, 0, 14.0 * sway), shoulder_R=(4.0, 10.0, 0), elbow_R=(-14.0, 0, 0),
             blade=(-0.1, -0.2, -0.97), shoulder_L=(0.0, -10.0, 0), elbow_L=(-10.0, 0, 0), hips=(0, 0, 5.0 * sway),
             knee_L=(18.0, 0, 0), knee_R=(14.0, 0, 0), hips_z=-0.04, hips_y=0.02 * sway)
    return keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze


KNEEL = P(thigh_L=(-85.0, -8.0, 0), knee_L=(88.0, 0, 0), ankle_L=(-6.0, 0, 0), thigh_R=(12.0, 9.0, 0), knee_R=(112.0, 0, 0),
          ankle_R=(40.0, 0, 0), hips_z=-0.44, spine=(10.0, 0, 0), head=(22.0, 0, 0), shoulder_R=(-62.0, 10.0, 0),
          elbow_R=(-30.0, 0, 0), blade=(0.0, -0.25, -0.97), shoulder_L=(-50.0, -10.0, 0), elbow_L=(-60.0, 0, 0), sash1=(30.0, 0, 0),
          sash2=(30.0, 0, 0))


def a_recall(t):
    if t < 0.3:
        return keyed(t / 0.3, [(0.0, P()), (1.0, KNEEL)])
    s = math.sin((t - 0.3) / 0.7 * TAU)
    p = dict(KNEEL)
    p.update(spine=(10.0 + 2.0 * s, 0, 0), mist=0.4 + 0.2 * s, embers=0.3)
    return p


def a_death(t):
    buckle = P(thigh_L=(-30.0, -8.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-20.0, 8.0, 0), knee_R=(80.0, 0, 0), hips_z=-0.34,
               spine=(30.0, 0, 0), head=(30.0, 0, 0), shoulder_R=(0.0, 30.0, 0), elbow_R=(-10.0, 0, 0), blade=(-0.5, 0.3, -0.8),
               shoulder_L=(-10.0, -20.0, 0), elbow_L=(-30.0, 0, 0), sash1=(30.0, 0, 0), blood=0.4, mist=0.5)
    fall = dict(buckle)
    fall.update(root_y=-84.0, root_z=0.14, spine=(10.0, 0, 0), head=(-10.0, 0, -20.0), knee_L=(40.0, 0, 0), knee_R=(50.0, 0, 0),
                hips_z=-0.5, shoulder_R=(-40.0, 80.0, 0), blade=(-0.9, 0.3, -0.2), shoulder_L=(20.0, -60.0, 0), sash1=(60.0, 0, 0), sash2=(20.0, 0, 0),
                blood=0.0, mist=0.2)
    return keyed(t, [(0.0, P()), (0.3, buckle), (0.75, fall), (1.0, fall)])


HK_ANIMS = {
    "idle": (15, a_idle, True), "run": (15, a_run, True),
    "attack": (15, a_attack, False), "attack2": (15, a_attack2, False),
    "cast_q": (12, a_cast_q, False), "cast_q_sweep": (15, a_cast_q_sweep, False),
    "cast_w": (15, a_cast_w, False), "cast_e": (15, a_cast_e, False), "cast_r": (15, a_cast_r, False),
    "hurt": (12, a_hurt, False), "stun": (12, a_stun, False), "recall": (15, a_recall, False), "death": (15, a_death, False),
    "idle_rage": (15, a_idle_rage, True), "run_rage": (15, a_run_rage, True), "attack_rage": (15, a_attack_rage, False),
}


def add_ground(s):
    bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.is_shadow_catcher = True


def hmain():
    s = reset_scene("hackan")
    s.cycles.samples = SAMPLES
    add_ground(s)
    build_hackan()
    if WHAT == "preview":
        os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
        picks = [("idle", 0.0), ("run", 0.25), ("attack", 0.5), ("cast_q", 1.0), ("cast_q_sweep", 0.3), ("cast_w", 0.55),
                 ("cast_e", 0.43), ("cast_e", 0.55), ("cast_r", 0.6), ("idle_rage", 0.3)]
        if ONLY:
            picks = [(n, float(t)) for n, t in (x.split("@") for x in ONLY)]
        for name, t in picks:
            for d in (1, 6):
                apply_hackan(dict(HK_ANIMS[name][1](t), fx_t=t), yaw(d))
                render_to(os.path.join(OUT, "preview", "%s_%02d_d%d.png" % (name, int(t * 100), d)))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.type = "PERSP"
        cam.data.lens = 85.0
        cam.location = (0.9, -3.4, 2.45)
        cam.rotation_euler = (R(80.0), 0, R(15.0))
        s.render.resolution_x = s.render.resolution_y = 192
        for o in s.objects:
            if o.is_shadow_catcher:
                o.hide_render = True
        p = a_idle(0.25)
        p.update(rage=0.5, shoulder_R=(-150.0, 30.0, 0), elbow_R=(-110.0, 0, 0), blade=(-0.3, 0.3, 0.9))
        apply_hackan(p, yaw(2) + R(-25.0))
        os.makedirs(os.path.join(OUT, "hackan"), exist_ok=True)
        render_to(os.path.join(OUT, "hackan", "portrait.png"))
        return
    base = os.path.join(OUT, "hackan")
    for name, (n, fn, loop) in HK_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                path = os.path.join(d_out, "d%d_f%02d.png" % (d, f))
                if os.path.exists(path) and os.environ.get("HACKAN_RESUME"):
                    continue
                t = f / n if loop else f / max(n - 1, 1)
                apply_hackan(dict(fn(t), fx_t=t), yaw(d))
                render_to(path)
        print("RENDERED hackan", name, n, "frames x", DIRS, flush=True)


hmain()
