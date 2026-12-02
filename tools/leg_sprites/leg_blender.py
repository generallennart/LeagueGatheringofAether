"""Renders the leg (characters/leg) as 8-direction sprite frames (same camera and format as Ava, G., Sniff, Null and
the Shadow Sniper King).

  blender -b --factory-startup --python tools/leg_sprites/leg_blender.py -- <out dir> <base|preview|portrait> [anim,...]
  (or, with the bpy module from pip:  python tools/leg_sprites/leg_blender.py -- <out dir> <what> [anims])
Frames go to <out dir>/base/<anim>/d<dir>_f<frame>.png (320 px). tools/leg_sprites/pack.py makes the sheets.

The look, from the spec's text (no reference picture was attached): a literal leg that hops on its one bare foot.
The lower leg stands straight up from the foot (no knee, no thigh). About halfway up a head grows out of the front,
seen in profile and completely blank. At the top the leg turns into an open hand with the fingers stretched up, and a
shorter limb branches off the back at an angle, ending in a single raised finger. All bare skin, one piece.
The head is an original, generic bald head (dot eyes, flat mouth). It is NOT any existing character's likeness.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))

import bpy  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "leg_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
RES = 320
ORTHO["leg"] = 3.4
SKIN = (0.80, 0.52, 0.38)
SKIN_DARK = (0.62, 0.36, 0.26)
NAIL = (0.93, 0.80, 0.76)

BASE.clear()
BASE.update({
    "hop": 0.0,        # height above the ground
    "tilt": 0.0,       # degrees, + leans the whole leg forward (toward where it faces)
    "lean_x": 0.0,     # degrees, sideways sway
    "squash": 1.0,     # vertical scale (landing squash < 1, stretch > 1)
    "toe": 0.0,        # 0 flat foot, 1 toes pointed down (in the air)
    "spread": 0.2,     # hand: 0 fingers together, 1 fanned out
    "branch": 0.0,     # side limb wave (-1..1)
    "glow": 0.0,       # white glow in the hand (casts, White Beam)
    "head_turn": 0.0,  # degrees the blank head turns (it never shows any expression)
    "sink": 0.0,       # death: sinks into the ground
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


def capsule(name, radius, length, parent, m, loc=(0, 0, 0), rot=(0, 0, 0)):
    """A rounded rod from its base (at loc) along +Z of its own empty, length `length`."""
    e = empty(name, loc=loc, parent=parent, rot=rot)
    part("cyl", name + "_c", (radius * 2, radius * 2, length), loc=(0, 0, length / 2), parent=e, m=m, verts=16)
    part("sphere", name + "_t", (radius * 2, radius * 2, radius * 2), loc=(0, 0, length), parent=e, m=m, verts=16)
    part("sphere", name + "_b", (radius * 2, radius * 2, radius * 2), loc=(0, 0, 0), parent=e, m=m, verts=16)
    nail = mat("nail", NAIL, rough=0.25, coat=0.4)
    part("sphere", name + "_n", (radius * 1.3, radius * 0.6, radius * 1.1), loc=(0, -radius * 0.75, length - radius * 0.1), parent=e, m=nail, verts=12)
    return e


def build_leg():
    skin = mat("skin", SKIN, rough=0.55, sheen=0.15)
    dark = mat("skin_dark", SKIN_DARK, rough=0.6)
    eye = mat("eye", (0.05, 0.03, 0.03), rough=0.3)
    glow = mat("glow", (1.0, 1.0, 1.0), emit=(1.0, 0.98, 0.9), strength=0.0, alpha=1.0)
    root = empty("root")
    J["root"] = root
    ankle = empty("ankle", loc=(0, 0, 0.1), parent=root)
    J["ankle"] = ankle
    body = empty("body", parent=ankle)       # squash happens here
    J["body"] = body

    # Foot: flat on the ground, heel at the back (+Y), toes in front (-Y).
    part("sphere", "foot", (0.30, 0.66, 0.17), loc=(0, -0.16, -0.02), parent=body, m=skin, subd=1, verts=20)
    part("sphere", "heel", (0.26, 0.26, 0.2), loc=(0, 0.1, 0.0), parent=body, m=skin, subd=1, verts=16)
    toes = empty("toes", loc=(0, -0.42, -0.02), parent=body)
    J["toes"] = toes
    for i, (x, s) in enumerate([(-0.085, 0.085), (-0.035, 0.07), (0.01, 0.064), (0.052, 0.058), (0.09, 0.05)]):
        part("sphere", "toe%d" % i, (s, s * 1.15, s * 0.9), loc=(x, -0.06 - 0.012 * (2 - abs(i - 0)), 0.0), parent=toes, m=skin, verts=12)
    for side in (-1, 1):
        part("sphere", "ankle_bone%d" % side, (0.07, 0.07, 0.07), loc=(side * 0.12, 0.0, 0.14), parent=body, m=skin, verts=12)

    # Shin: straight up, a calf at the back, no knee.
    part("cyl", "shin", (0.25, 0.25, 1.2), loc=(0, 0.0, 0.66), parent=body, m=skin, verts=32)
    part("sphere", "shin_base", (0.27, 0.3, 0.26), loc=(0, 0.02, 0.1), parent=body, m=skin, subd=1, verts=20)
    part("sphere", "calf", (0.27, 0.29, 0.6), loc=(0, 0.04, 0.6), parent=body, m=skin, subd=1, verts=20)
    part("sphere", "shin_top", (0.26, 0.26, 0.2), loc=(0, 0, 1.24), parent=body, m=skin, verts=16)

    # The head, grown out of the front about halfway up, in profile. Bald and blank.
    head = empty("head", loc=(0, -0.12, 0.76), parent=body)
    J["head"] = head
    part("cyl", "neck", (0.17, 0.17, 0.26), loc=(0, -0.1, -0.02), parent=head, m=skin, rot=(90, 0, 0), verts=16)
    part("sphere", "skull", (0.4, 0.42, 0.44), loc=(0, -0.3, 0.06), parent=head, m=skin, subd=1, verts=24)
    part("sphere", "jaw", (0.3, 0.3, 0.24), loc=(0, -0.36, -0.08), parent=head, m=skin, subd=1, verts=16)
    part("cone", "nose", (0.07, 0.07, 0.13), loc=(0, -0.52, 0.04), parent=head, m=skin, rot=(-100, 0, 0), r2=0.15, verts=12)
    for side in (-1, 1):
        part("sphere", "ear%d" % side, (0.05, 0.1, 0.13), loc=(side * 0.2, -0.27, 0.06), parent=head, m=dark, verts=12)
        part("sphere", "eye%d" % side, (0.035, 0.03, 0.035), loc=(side * 0.085, -0.49, 0.11), parent=head, m=eye, verts=10)
    part("cube", "mouth", (0.09, 0.012, 0.01), loc=(0, -0.495, -0.06), parent=head, m=dark)

    # The open hand at the top: palm, four fingers straight up, thumb out to the side.
    hand = empty("hand", loc=(0, 0, 1.3), parent=body)
    J["hand"] = hand
    part("cube", "palm", (0.3, 0.13, 0.3), loc=(0, 0, 0.12), parent=hand, m=skin, bev=0.05)
    FX["glow"] = part("sphere", "glow_orb", (0.3, 0.3, 0.3), loc=(0, -0.05, 0.35), parent=hand, m=glow, verts=16)
    for i, (x, ln) in enumerate([(-0.105, 0.26), (-0.035, 0.3), (0.035, 0.29), (0.105, 0.23)]):
        J["finger%d" % i] = capsule("finger%d" % i, 0.034, ln, hand, skin, loc=(x, 0, 0.26))
    J["thumb"] = capsule("thumb", 0.04, 0.18, hand, skin, loc=(0.15, -0.02, 0.1), rot=(0, 55, 0))

    # The shorter limb: branches off the back at an angle, ends in a fist with one raised finger.
    limb = empty("limb", loc=(0, 0.1, 0.98), parent=body, rot=(50, 0, 0))
    J["limb"] = limb
    part("cyl", "limb_arm", (0.13, 0.13, 0.42), loc=(0, 0, 0.21), parent=limb, m=skin, verts=16)
    fist = empty("fist", loc=(0, 0, 0.44), parent=limb, rot=(-50, 0, 0))
    J["fist"] = fist
    part("sphere", "fist_ball", (0.15, 0.13, 0.13), loc=(0, 0, 0), parent=fist, m=skin, subd=1, verts=16)
    capsule("one_finger", 0.032, 0.2, fist, skin, loc=(0, -0.02, 0.05))
    FX["glow_mat"] = glow


def apply_leg(p, y):
    J["root"].rotation_euler = (0, 0, y)
    J["root"].location = (0, 0, p["hop"] - 0.04 * p["sink"])
    J["ankle"].rotation_euler = (R(p["tilt"]), R(p["lean_x"]), 0)
    J["body"].scale = (1.0 / math.sqrt(max(p["squash"], 0.3)), 1.0 / math.sqrt(max(p["squash"], 0.3)), p["squash"])
    J["toes"].rotation_euler = (R(-35.0 * p["toe"]), 0, 0)
    for i in range(4):
        J["finger%d" % i].rotation_euler = (0, R((i - 1.5) * 10.0 * p["spread"]), 0)
    J["thumb"].rotation_euler = (0, R(55.0 + 20.0 * p["spread"]), 0)
    J["limb"].rotation_euler = (R(50.0 + 12.0 * p["branch"]), 0, 0)
    J["fist"].rotation_euler = (R(-50.0 - 12.0 * p["branch"]), 0, 0)
    J["head"].rotation_euler = (0, 0, R(p["head_turn"]))
    g = p["glow"]
    FX["glow"].hide_render = g < 0.02
    FX["glow"].scale = (0.26 * (0.5 + 0.6 * g),) * 3
    b = FX["glow_mat"].node_tree.nodes.get("Principled BSDF")
    b.inputs["Emission Strength"].default_value = 6.0 * g


# ------------------------------------------------------------- animations ---

def a_idle(t):
    ph = t * TAU
    return P(tilt=2.0 * math.sin(ph), lean_x=1.5 * math.sin(ph * 2), squash=1.0 - 0.02 * math.sin(ph * 2),
             spread=0.2 + 0.12 * math.sin(ph), branch=math.sin(ph))


def a_run(t):
    # One hop per cycle: crouch, push off with the toes, fly, land, squash.
    ph = t * TAU
    h = max(math.sin(ph), 0.0)
    down = max(-math.sin(ph), 0.0)
    return P(hop=0.38 * h, tilt=10.0 + 5.0 * math.sin(ph + 0.6), squash=1.0 - 0.14 * down + 0.05 * h, toe=0.9 * h,
             spread=0.25, branch=math.sin(ph * 2) * 0.8)


def a_attack(t):
    # A hop-kick: rear back, then the whole leg snaps forward, then settles.
    return keyed(t, [(0.0, P()), (0.35, P(tilt=-16.0, hop=0.08, squash=0.94, branch=0.8)),
                     (0.5, P(tilt=34.0, hop=0.12, toe=1.0, squash=1.05, branch=-1.0, spread=0.5)),
                     (0.75, P(tilt=18.0, toe=0.4, branch=-0.4)), (1.0, P())])


def a_cast(t):
    return keyed(t, [(0.0, P()), (0.4, P(squash=0.9, glow=0.4, spread=0.7)), (0.6, P(hop=0.12, squash=1.06, glow=1.0, spread=1.0, branch=1.0)),
                     (1.0, P(glow=0.1))])


def a_cast_w(t):
    # Jump: a deep crouch, then it shoots up out of the picture.
    return keyed(t, [(0.0, P()), (0.45, P(squash=0.72, tilt=-4.0, spread=0.6, branch=1.0)), (0.7, P(squash=1.3, hop=0.5, toe=1.0)),
                     (1.0, P(squash=1.25, hop=2.4, toe=1.0))])


def a_cast_e(t):
    # Kick wind-up: leans far back on its heel, toes up, then holds it.
    return keyed(t, [(0.0, P()), (0.5, P(tilt=-24.0, toe=-0.6, squash=0.95, branch=1.0, spread=0.5)), (1.0, P(tilt=-28.0, toe=-0.7, squash=0.93, branch=1.0))])


def a_cast_r(t):
    # White Beam: the open hand blazes.
    ph = t * TAU
    return P(tilt=-6.0, glow=0.85 + 0.15 * math.sin(ph * 2), spread=1.0, branch=0.6 + 0.2 * math.sin(ph), squash=1.02)


def a_death(t):
    return keyed(t, [(0.0, P()), (0.3, P(tilt=-20.0, squash=0.9, spread=0.8)), (0.75, P(tilt=-88.0, hop=0.0, spread=1.0, toe=0.8)),
                     (1.0, P(tilt=-92.0, sink=1.0, spread=0.3, toe=1.0))])


L_ANIMS = {
    "idle": (12, a_idle, True), "run": (12, a_run, True), "attack": (10, a_attack, False), "cast": (10, a_cast, False),
    "cast_w": (10, a_cast_w, False), "cast_e": (10, a_cast_e, False), "cast_r": (8, a_cast_r, True),
    "death": (12, a_death, False),
}


def lmain():
    s = reset_scene("ava")
    s.camera.data.ortho_scale = ORTHO["leg"]
    s.render.resolution_x = s.render.resolution_y = RES
    s.cycles.samples = int(os.environ.get("LEG_SAMPLES", "20"))
    build_leg()
    if WHAT == "preview":
        pdir = os.path.join(OUT, "preview")
        os.makedirs(pdir, exist_ok=True)
        pick = [("idle", 0.0), ("run", 0.25), ("attack", 0.5), ("cast_r", 0.2), ("cast_e", 1.0), ("death", 1.0)]
        if ONLY:
            pick = [x for x in pick if x[0] in ONLY]
        for name, t in pick:
            for d in (0, 1, 2, 6):
                apply_leg(L_ANIMS[name][1](t), yaw(d))
                render_to(os.path.join(pdir, "%s_d%d.png" % (name, d)))
        return
    if WHAT == "portrait":
        # The sprite camera and lights, zoomed in on the hand and the head.
        cam = s.camera
        cam.data.ortho_scale = 1.9
        cam.location = (cam.location[0] + 0.1, cam.location[1], cam.location[2] + 1.0)
        s.render.resolution_x = s.render.resolution_y = 192
        apply_leg(a_idle(0.25), yaw(1) + R(12.0))
        os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
        render_to(os.path.join(OUT, "base", "portrait.png"))
        return
    base = os.path.join(OUT, "base")
    for name, (n, fn, loop) in L_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_leg(fn(t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", name, n, "frames x", DIRS)


lmain()
