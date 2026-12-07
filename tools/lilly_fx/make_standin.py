#!/usr/bin/env python3
"""Stand-in sprite for the Lilly VFX capture harness (not shipped; the real 16-direction sprites replace it):
a tall slender necromancer queen in the PLAN palette: violet split skirt, black-plum bodice, gold trims, pale
shoulders, long black hair, the gold diadem with its tall crest and the silver chain veil band, the fan collar.
One direction (the engine mirrors it), poses: idle (4), cast (4, right hand raised), point (4, right arm forward).
Frame 320x440 at 2x (sprite scale 0.5), feet at (160, 410). LillyFx.FALLBACK sockets use the same coordinates.
    python3 make_standin.py out.png"""
import sys, math
from PIL import Image, ImageDraw

FW, FH, AX, AY, SS = 320, 440, 160, 410, 4
VIO, VIO_SH = (122, 63, 184), (58, 26, 92)
PLUM, PLUM_SH = (58, 36, 72), (21, 11, 28)
GOLD, GOLD_SH = (224, 180, 88), (126, 90, 34)
SILVER = (228, 232, 240)
SKIN, SKIN_SH = (241, 220, 212), (169, 136, 142)
HAIR, HAIR_SH = (46, 36, 56), (13, 10, 18)
BOOT = (42, 34, 48)
LIPS = (142, 47, 82)
EYE = (210, 160, 255)
INK = (18, 10, 24)


def frame(pose, k):
    im = Image.new("RGBA", (FW * SS, FH * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    bob = [0, -1, -1.5, -1][k % 4]
    sw = math.sin(k * math.pi / 2) * 1.5

    def P(x, y):
        return ((AX + x * 2) * SS, (AY + (y + bob) * 2) * SS)

    def poly(pts, col, out=True):
        q = [P(*p) for p in pts]
        d.polygon(q, fill=col, outline=INK if out else None, width=3 * SS if out else 0)

    def line(pts, col, w):
        d.line([P(*p) for p in pts], fill=col, width=int(w * 2 * SS), joint="curve")

    def circ(x, y, r, col, outline=True, ry=None):
        cx, cy = P(x, y)
        rx = r * 2 * SS
        rr = (ry if ry else r) * 2 * SS
        d.ellipse([cx - rx, cy - rr, cx + rx, cy + rr], fill=col, outline=INK if outline else None, width=3 * SS)

    # long hair down the back
    poly([(-9, -128), (9, -128), (12, -96), (10, -70), (-10, -70), (-12, -96)], HAIR_SH)
    # fan collar behind the head: three points
    poly([(-20, -100), (-26, -132), (-12, -116), (0, -140), (12, -116), (26, -132), (20, -100)], PLUM)
    poly([(-16, -102), (-20, -126), (-10, -114), (0, -132), (10, -114), (20, -126), (16, -102)], VIO, False)
    line([(-26, -132), (-12, -116), (0, -140), (12, -116), (26, -132)], GOLD, 1.0)
    # legs (in the split) + boots
    line([(-5, -44), (-6 + sw * 0.3, -4)], BOOT, 4.0)
    line([(5, -44), (6 - sw * 0.3, -4)], BOOT, 4.0)
    circ(-6, -2, 3, GOLD, True, 2)
    circ(6, -2, 3, GOLD, True, 2)
    # skirt panels: split at the front, long back hem
    poly([(-12, -74), (-4, -74), (-8, -30), (-16, 0), (-30, 2), (-24, -40)], VIO)
    poly([(4, -74), (12, -74), (24, -40), (30, 2), (16, 0), (8, -30)], VIO)
    poly([(-24, -40), (-30, 2), (-38, 4), (-30, -30)], VIO_SH)
    line([(-30, 2), (-16, 0)], GOLD, 0.9)
    line([(16, 0), (30, 2)], GOLD, 0.9)
    # bodice + gold chain belt + card case
    poly([(-11, -104), (11, -104), (9, -86), (12, -74), (-12, -74), (-9, -86)], PLUM)
    poly([(-6, -104), (0, -94), (6, -104)], SKIN, False)
    line([(-12, -75), (0, -72), (12, -75)], GOLD, 1.2)
    poly([(-18, -72), (-11, -72), (-11, -60), (-18, -60)], PLUM_SH)
    circ(-14.5, -66, 1.4, (183, 123, 255), False)
    # shoulders
    circ(-10, -104, 4, SKIN)
    circ(10, -104, 4, SKIN)
    # left arm: hand on the hip
    poly([(-12, -104), (-20, -90), (-17, -74), (-13, -76), (-15, -90), (-8, -100)], VIO)
    circ(-15, -74, 2.6, SKIN)
    # right arm by pose
    if pose == "cast":
        poly([(10, -104), (22, -118), (26, -140), (21, -142), (17, -120), (8, -100)], VIO)
        line([(21, -140), (27, -140)], GOLD, 1.2)
        circ(24, -146, 3.2, SKIN)
    elif pose == "point":
        poly([(10, -104), (26, -98), (40, -94), (40, -88), (26, -90), (8, -96)], VIO)
        line([(39, -96), (39, -86)], GOLD, 1.2)
        circ(44, -91, 3.2, SKIN)
    else:
        poly([(12, -104), (20, -92), (24, -80), (20, -78), (15, -90), (8, -100)], VIO)
        line([(19, -80), (25, -82)], GOLD, 1.2)
        circ(23, -76, 2.8, SKIN)
    # neck + head
    line([(0, -106), (0, -112)], SKIN, 3.0)
    circ(0, -121, 7.2, SKIN, True, 8.8)
    # hair cap, centre parting, front locks
    d.chord([*P(-8.5, -131), *P(8.5, -114)], 180, 360, fill=HAIR)
    line([(-7, -124), (-9, -108), (-8, -96)], HAIR, 2.0)
    line([(7, -124), (9, -108), (8, -96)], HAIR, 2.0)
    # diadem band + crest
    line([(-8, -127), (0, -129), (8, -127)], GOLD, 1.4)
    poly([(-3, -128), (0, -150), (3, -128)], GOLD)
    circ(0, -131, 1.2, (183, 123, 255), False)
    # chain veil (inverted shallow V over the eyes) + glowing eyes through it
    circ(-3, -122, 1.3, EYE, False)
    circ(3, -122, 1.3, EYE, False)
    for i in range(7):
        x = -6 + i * 2
        y1 = -118 + (3 - abs(x) * 0.45)
        line([(x, -127), (x, y1)], SILVER, 0.45)
    line([(-7, -126), (0, -118.5), (7, -126)], SILVER, 0.6)
    # lips
    line([(-1.6, -115.5), (1.8, -115.8)], LIPS, 0.9)
    im = im.resize((FW, FH), Image.LANCZOS)
    return im


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "standin.png"
    rows = [("idle", 4), ("cast", 4), ("point", 4)]
    sheet = Image.new("RGBA", (FW * 4, FH * len(rows)), (0, 0, 0, 0))
    for r, (pose, n) in enumerate(rows):
        for k in range(n):
            sheet.paste(frame(pose, k), (k * FW, r * FH))
    sheet.save(out)
    print(out, sheet.size)


main()
