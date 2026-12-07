#!/usr/bin/env python3
"""Stand-in sprite for the Wynn VFX capture harness (not shipped): a robed elder with a pale crook staff,
a hanging amber lantern, a mint stole loop and a silver bun, in the PLAN palette (section 10 values).
One direction (the engine mirrors it), poses: idle (4), calm (4, levitating, staff floating), omni (4, lantern
held high), pacify (2, left palm forward). Frame 320x440 at 2x (sprite scale 0.5), feet at (160, 410).
The fallback sockets in scripts/vfx/wynn_fx.gd (WynnFx.FALLBACK) are drawn from the same coordinates.
    python3 make_standin.py out.png"""
import sys, math
from PIL import Image, ImageDraw, ImageFilter

FW, FH, AX, AY, SS = 320, 440, 160, 410, 4   # frame, anchor (feet), supersampling
JADE, JADE_SH = (63, 160, 136), (35, 104, 90)
IVORY, IVORY_SH = (237, 230, 211), (185, 174, 149)
SASH, GOLD = (46, 110, 112), (216, 181, 94)
STAFF, STAFF_SH = (184, 154, 112), (122, 98, 70)
MINT, MINT_SH = (143, 227, 200), (79, 175, 149)
HAIR, HAIR_SH = (236, 240, 240), (154, 166, 174)
SKIN = (217, 169, 138)
INK = (16, 32, 28)
AMBER, AMBER_R = (255, 200, 106), (255, 158, 61)


def frame(pose, k):
    im = Image.new("RGBA", (FW * SS, FH * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    bob = [0, -1, -2, -1][k % 4]
    lift = 18 if pose == "calm" else 0
    ph = k * math.pi / 2

    def P(x, y):  # 1x screen coords relative to the feet (y up = negative) -> supersampled pixels
        return ((AX + x * 2) * SS, (AY + (y + bob - lift) * 2) * SS)

    def poly(pts, col, out=True):
        q = [P(*p) for p in pts]
        if out:
            d.polygon(q, fill=col, outline=INK, width=3 * SS)
        else:
            d.polygon(q, fill=col)

    def line(pts, col, w):
        d.line([P(*p) for p in pts], fill=col, width=int(w * 2 * SS), joint="curve")

    def circ(x, y, r, col, outline=True):
        cx, cy = P(x, y)
        rr = r * 2 * SS
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=col, outline=INK if outline else None, width=3 * SS)

    def lantern(x, y):
        line([(x, y - 10), (x, y - 7)], INK, 1)
        poly([(x - 5, y - 7), (x + 5, y - 7), (x + 6, y), (x + 5, y + 7), (x - 5, y + 7), (x - 6, y)], IVORY)
        poly([(x - 3, y - 5), (x + 3, y - 5), (x + 4, y), (x + 3, y + 5), (x - 3, y + 5), (x - 4, y)], AMBER, False)
        circ(x, y, 2, (255, 245, 210), False)
        line([(x, y + 7), (x, y + 13)], JADE, 1.2)

    sw = math.sin(ph) * 2
    # stole loop behind the shoulders (a ring-like halo), ends trailing down
    if pose == "calm":
        cx, cy = P(0, -82)
        rx, ry = 40 * 2 * SS, 16 * 2 * SS
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=MINT_SH, width=9 * SS)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=MINT, width=6 * SS)
    else:
        cx, cy = P(0, -96)
        rx, ry = 24 * 2 * SS, 14 * 2 * SS
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=MINT_SH, width=9 * SS)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=MINT, width=6 * SS)
        line([(-22, -92), (-28 + sw, -64), (-31 + sw, -40)], MINT_SH, 4.5)
        line([(-22, -92), (-28 + sw, -64), (-31 + sw, -40)], MINT, 3)
    # staff (planted at her right) except in calm (floating horizontally in front)
    if pose != "calm":
        line([(27, 2), (30, -150)], INK, 4.4)
        line([(27, 2), (30, -150)], STAFF, 3)
        line([(30, -150), (33, -158), (40, -160), (46, -154), (45, -146)], INK, 4.4)
        line([(30, -150), (33, -158), (40, -160), (46, -154), (45, -146)], STAFF, 3)
        for y in (-120, -112):
            line([(28.5, y), (31.5, y)], GOLD, 1.2)
        if pose != "omni":
            line([(45, -146), (45 + sw * 0.5, -138)], INK, 0.8)
            lantern(44 + sw * 0.5, -128)
    # robe: bell
    if pose == "calm":
        poly([(-14, -92), (14, -92), (26, -60), (36, -40), (30, -32), (-30, -32), (-36, -40), (-26, -60)], JADE)
        poly([(-8, -90), (8, -90), (12, -36), (-12, -36)], IVORY)
    else:
        poly([(-14, -92), (14, -92), (28, -44), (42, -4), (32, 0), (-32, 0), (-42, -4), (-28, -44)], JADE)
        poly([(-8, -90), (8, -90), (15, -2), (-15, -2)], IVORY)
        line([(-41, -4), (-31, -1), (31, -1), (41, -4)], GOLD, 1.2)
    poly([(-15, -70), (15, -70), (16, -62), (-16, -62)], SASH)
    poly([(-16, -94), (16, -94), (10, -84), (-10, -84)], IVORY)  # ivory mantle
    # sleeves and hands
    if pose == "calm":
        poly([(-14, -88), (-30, -70), (-22, -60), (-6, -72)], JADE)
        poly([(14, -88), (30, -70), (22, -60), (6, -72)], JADE)
        circ(-16, -74, 3, SKIN)
        circ(16, -74, 3, SKIN)
        # floating staff, horizontal, crook at the right with the lantern
        line([(-34, -58), (36, -58)], INK, 4.4)
        line([(-34, -58), (36, -58)], STAFF, 3)
        line([(36, -58), (42, -64), (46, -60), (44, -54)], INK, 4.4)
        line([(36, -58), (42, -64), (46, -60), (44, -54)], STAFF, 3)
        lantern(42 + sw * 0.5, -46)
    else:
        poly([(10, -90), (26, -78), (30, -62), (18, -62), (8, -76)], JADE)   # right sleeve to the staff
        poly([(18, -66), (30, -62), (26, -58), (16, -60)], IVORY_SH, False)
        circ(26, -72, 3.2, SKIN)
        if pose == "omni":
            poly([(-10, -90), (-18, -110), (-10, -134), (-4, -130), (-8, -110), (-2, -92)], JADE)
            circ(-10, -138, 3.2, SKIN)
            lantern(-12, -152 + sw * 0.3)
        elif pose == "pacify":
            poly([(-8, -90), (24, -86), (36, -82), (34, -76), (20, -76), (-6, -78)], JADE)
            poly([(24, -86), (34, -82), (32, -77), (22, -78)], IVORY_SH, False)
            circ(38, -80, 3.4, SKIN)
        else:
            poly([(-10, -90), (-26, -76), (-30, -56), (-18, -56), (-8, -72)], JADE)
            poly([(-28, -60), (-18, -56), (-20, -54), (-30, -56)], IVORY_SH, False)
            circ(-20, -58, 3, SKIN)
    # head, hair, bun, pins
    circ(0, -104, 8.5, SKIN)
    d.chord([*P(-9, -114), *P(9, -97)], 180, 360, fill=HAIR)
    circ(0, -117, 6, HAIR)
    line([(-9, -121), (8, -114)], JADE, 1.1)
    line([(-8, -114), (9, -121)], JADE, 1.1)
    circ(0, -117, 2, HAIR_SH, False)
    if pose == "pacify" or pose == "omni":
        circ(3, -104, 1.4, (216, 255, 240), False)
    # braid down the back (left side)
    line([(-9, -100), (-12, -84), (-11, -66)], HAIR_SH, 2.2)
    im = im.resize((FW, FH), Image.LANCZOS)
    return im


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "standin.png"
    rows = [("idle", 4), ("calm", 4), ("omni", 4), ("pacify", 4)]
    sheet = Image.new("RGBA", (FW * 4, FH * len(rows)), (0, 0, 0, 0))
    for r, (pose, n) in enumerate(rows):
        for k in range(n):
            sheet.paste(frame(pose, k), (k * FW, r * FH))
    sheet.save(out)
    print(out, sheet.size)


main()
