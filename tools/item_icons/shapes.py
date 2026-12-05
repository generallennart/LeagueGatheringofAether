"""Item objects. Each shape(c, p) draws one object in 100x100 units, centred on (50, 50).

p keys used across shapes (all optional):
  m  main material colour (blade, cover, cloth ...)   a  secondary (hilt, trim, leather ...)
  g  gem colour                                     e  energy colour (runes, glowing edges)
  v  variant string, specific to the shape
"""
import math
from draw import *

STEEL = hx("cfd8e3")
GOLD = hx("e8b64a")
BRONZE = hx("b07a3c")
LEATHER = hx("6b3f22")
WOOD = hx("8a5a30")
DARKSTEEL = hx("4a5160")
DIAG = -math.pi / 4  # most weapons lean like this: tip to the top right


def P(p, k, d):
    v = p.get(k)
    return d if v is None else v


# ------------------------------------------------------------ bladed ---


def _hilt(c, p, y, guard_w, grip_len, guard="bar"):
    a = P(p, "a", GOLD)
    gcol = P(p, "g", None)
    # grip
    rrect(c, 46.6, y + 2, 6.8, grip_len, 1.5)
    fill_stroke(c, lin(c, 46.6, 0, 53.4, 0, [(0, dk(LEATHER, 0.4)), (0.4, lt(LEATHER, 0.25)), (1, dk(LEATHER, 0.6))]))
    c.save()
    rrect(c, 46.6, y + 2, 6.8, grip_len, 1.5)
    c.clip()
    stripes(c, 46, y + 2, 54, y + 2 + grip_len, max(3, int(grip_len / 3)), dk(LEATHER, 0.7), 0.8, 0.9)
    c.restore()
    # pommel
    ball(c, 50, y + 3.5 + grip_len, 3.6, a)
    # guard
    if guard == "wings":
        pts = [(50 - guard_w / 2, y - 5), (50 - 5, y - 0.5), (50, y - 2), (50 + 5, y - 0.5), (50 + guard_w / 2, y - 5),
               (50 + guard_w / 2 - 2, y + 2.5), (50, y + 3.5), (50 - guard_w / 2 + 2, y + 2.5)]
        metal_poly(c, pts, a, horizontal=False)
    elif guard == "crescent":
        c.move_to(50 - guard_w / 2, y - 6)
        c.curve_to(50 - guard_w / 3, y + 3, 50 + guard_w / 3, y + 3, 50 + guard_w / 2, y - 6)
        c.curve_to(50 + guard_w / 4, y + 6, 50 - guard_w / 4, y + 6, 50 - guard_w / 2, y - 6)
        c.close_path()
        fill_stroke(c, lin(c, 0, y - 6, 0, y + 6, metal_stops(a)))
    elif guard == "spiky":
        pts = [(50 - guard_w / 2, y - 3), (50 - guard_w / 2 + 3, y - 0.5), (50 - 4, y - 1.5), (50, y - 4), (50 + 4, y - 1.5),
               (50 + guard_w / 2 - 3, y - 0.5), (50 + guard_w / 2, y - 3), (50 + guard_w / 2 - 1, y + 3), (50 + 4, y + 2.5),
               (50, y + 4.5), (50 - 4, y + 2.5), (50 - guard_w / 2 + 1, y + 3)]
        metal_poly(c, pts, a, horizontal=False)
    else:
        metal_rect(c, 50 - guard_w / 2, y - 1.8, guard_w, 4.6, a, r=2.2)
        ball(c, 50 - guard_w / 2, y + 0.5, 2.4, a)
        ball(c, 50 + guard_w / 2, y + 0.5, 2.4, a)
    if gcol is not None:
        gem(c, 50, y + 0.6, 3.6, gcol)


def _blade(c, p, tip, base, w, v=""):
    m = P(p, "m", STEEL)
    e = P(p, "e", None)
    hw = w / 2
    if "curved" in v:
        c.move_to(50 - hw, base)
        c.curve_to(50 - hw - 2, base - 25, 50 + hw + 8, tip + 18, 50 + hw + 6, tip)
        c.curve_to(50 + hw + 4, tip + 20, 50 + hw + 5, base - 20, 50 + hw, base)
        c.close_path()
        fill_stroke(c, lin(c, 50 - hw - 2, 0, 50 + hw + 8, 0, metal_stops(m)))
        return
    if "serrated" in v:
        pts = [(50, tip)]
        n = 6
        for i in range(n):
            y = tip + 10 + (base - tip - 12) * i / n
            pts += [(50 + hw, y), (50 + hw + 2.2, y + (base - tip) / n * 0.5)]
        pts += [(50 + hw, base), (50 - hw, base)]
        for i in reversed(range(n)):
            y = tip + 10 + (base - tip - 12) * i / n
            pts += [(50 - hw - 2.2, y + (base - tip) / n * 0.5), (50 - hw, y)]
    elif "broad" in v:
        pts = [(50, tip), (50 + hw * 1.1, tip + 9), (50 + hw, base - 8), (50 + hw * 1.25, base), (50 - hw * 1.25, base),
               (50 - hw, base - 8), (50 - hw * 1.1, tip + 9)]
    elif "leaf" in v:
        c.move_to(50, tip)
        c.curve_to(50 + hw * 1.8, tip + (base - tip) * 0.45, 50 + hw * 0.9, base - 4, 50 + hw * 0.6, base)
        c.line_to(50 - hw * 0.6, base)
        c.curve_to(50 - hw * 0.9, base - 4, 50 - hw * 1.8, tip + (base - tip) * 0.45, 50, tip)
        c.close_path()
        fill_stroke(c, lin(c, 50 - hw * 1.8, 0, 50 + hw * 1.8, 0, metal_stops(m)))
        pts = None
    else:
        pts = [(50, tip), (50 + hw, tip + w * 1.1), (50 + hw, base), (50 - hw, base), (50 - hw, tip + w * 1.1)]
    if pts:
        metal_poly(c, pts, m)
    # fuller / rune line
    c.move_to(50, tip + w * 1.4)
    c.line_to(50, base - 2)
    if e is not None:
        c.set_line_width(2.4)
        c.set_source_rgba(*e, 0.45)
        c.stroke_preserve()
        c.set_line_width(1.0)
        c.set_source_rgba(*lt(e, 0.7), 1)
        c.stroke()
    else:
        c.set_line_width(0.9)
        c.set_source_rgba(*dk(m, 0.45), 0.8)
        c.stroke()
    # edge glint
    c.move_to(50 - hw * 0.65, tip + w * 1.3)
    c.line_to(50 - hw * 0.65, tip + (base - tip) * 0.5)
    c.set_line_width(0.8)
    c.set_source_rgba(1, 1, 1, 0.75)
    c.stroke()


def sword(c, p):
    v = P(p, "v", "")
    c.save()
    rotate_about(c, DIAG)
    big = "great" in v
    short = "short" in v
    if short:
        c.translate(0, -5)
    w = 13 if big else (7 if short else 9)
    tip = 26 if short else (6 if big else 10)
    base = 66 if short else 63
    _blade(c, p, tip, base, w, v)
    _hilt(c, p, base + 1, 30 if big else (18 if short else 24), 12 if not short else 10, P(p, "guard", "bar"))
    c.restore()


def scimitar(c, p):
    sword(c, dict(p, v="curved " + P(p, "v", ""), guard=P(p, "guard", "crescent")))


def dagger(c, p):
    sword(c, dict(p, v="short " + P(p, "v", "")))


def twin_daggers(c, p):
    c.save()
    rotate_about(c, -0.35, 50, 50)
    c.translate(-9, 2)
    dagger(c, p)
    c.restore()
    c.save()
    rotate_about(c, 0.35, 50, 50)
    c.translate(9, 2)
    c.scale(-1, 1)
    c.translate(-100, 0)
    dagger(c, p)
    c.restore()


def spear(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", WOOD)
    v = P(p, "v", "")
    c.save()
    rotate_about(c, DIAG)
    # shaft
    rrect(c, 47.8, 30, 4.4, 64, 2)
    fill_stroke(c, lin(c, 47.8, 0, 52.2, 0, [(0, dk(a, 0.5)), (0.4, lt(a, 0.3)), (1, dk(a, 0.6))]))
    for y in (36, 60, 84):
        metal_rect(c, 47, y, 6, 3, P(p, "t", GOLD), r=1)
    if "glaive" in v:
        c.move_to(52, 34)
        c.curve_to(64, 26, 66, 12, 56, 4)
        c.curve_to(58, 16, 52, 22, 47, 24)
        c.line_to(48, 34)
        c.close_path()
        fill_stroke(c, lin(c, 46, 0, 66, 0, metal_stops(m)))
    elif "trident" in v:
        for dx in (-8, 0, 8):
            metal_poly(c, [(50 + dx, 8 + abs(dx) * 0.8), (52.4 + dx, 18 + abs(dx)), (52 + dx, 30), (48 + dx, 30), (47.6 + dx, 18 + abs(dx))], m)
        metal_rect(c, 40, 28, 20, 4, P(p, "t", GOLD), r=2)
    else:
        _blade(c, p, 6, 33, 10, "leaf")
    if P(p, "ribbon", None):
        rc = p["ribbon"]
        c.move_to(52, 36)
        c.curve_to(62, 40, 58, 50, 66, 56)
        c.line_to(62, 58)
        c.curve_to(56, 50, 58, 44, 50, 40)
        c.close_path()
        fill_stroke(c, lin(c, 50, 36, 66, 58, [(0, lt(rc, 0.3)), (1, dk(rc, 0.4))]), 1.0)
    if P(p, "g", None):
        gem(c, 50, 36, 3.4, p["g"])
    c.restore()


def axe(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", WOOD)
    v = P(p, "v", "")
    c.save()
    rotate_about(c, DIAG + 0.15)
    rrect(c, 47.5, 14, 5, 80, 2.2)
    fill_stroke(c, lin(c, 47.5, 0, 52.5, 0, [(0, dk(a, 0.5)), (0.4, lt(a, 0.3)), (1, dk(a, 0.6))]))
    c.save()
    rrect(c, 47.5, 70, 5, 22, 2.2)
    c.clip()
    stripes(c, 46, 70, 54, 92, 6, dk(LEATHER, 0.4), 0.9, 1.2)
    c.restore()

    def head(sign):
        c.save()
        if sign < 0:
            c.translate(100, 0)
            c.scale(-1, 1)
        c.move_to(52, 18)
        c.curve_to(62, 16, 70, 8, 74, 4)
        c.curve_to(84, 18, 84, 38, 74, 52)
        c.curve_to(70, 46, 62, 40, 52, 38)
        c.close_path()
        fill_stroke(c, lin(c, 52, 0, 84, 0, metal_stops(m)))
        # edge bevel
        c.move_to(74, 7)
        c.curve_to(81, 19, 81, 37, 74, 49)
        c.set_line_width(1.2)
        c.set_source_rgba(1, 1, 1, 0.7)
        c.stroke()
        if P(p, "e", None):
            c.move_to(58, 22)
            c.line_to(66, 26)
            c.line_to(58, 33)
            c.set_line_width(1.6)
            c.set_source_rgba(*lt(p["e"], 0.5), 1)
            c.stroke()
        c.restore()
    head(1)
    if "double" in v:
        head(-1)
    elif "spike" in v:
        metal_poly(c, [(47.5, 22), (36, 28), (47.5, 34)], m)
    metal_rect(c, 46, 15, 8, 26, P(p, "t", DARKSTEEL), r=2)
    if P(p, "g", None):
        gem(c, 50, 28, 3.8, p["g"])
    c.restore()


def hammer(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", WOOD)
    c.save()
    rotate_about(c, DIAG + 0.1)
    rrect(c, 47.5, 26, 5, 68, 2.2)
    fill_stroke(c, lin(c, 47.5, 0, 52.5, 0, [(0, dk(a, 0.5)), (0.4, lt(a, 0.3)), (1, dk(a, 0.6))]))
    c.save()
    rrect(c, 47.5, 72, 5, 20, 2)
    c.clip()
    stripes(c, 46, 72, 54, 92, 6, dk(LEATHER, 0.3), 0.9, 1.2)
    c.restore()
    metal_rect(c, 30, 10, 40, 20, m, r=3, horizontal=False)
    metal_rect(c, 28, 8, 6, 24, P(p, "t", GOLD), r=1.5, horizontal=True)
    metal_rect(c, 66, 8, 6, 24, P(p, "t", GOLD), r=1.5, horizontal=True)
    if P(p, "g", None):
        gem(c, 50, 20, 5, p["g"], shape="hex")
    c.restore()


def pickaxe(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", WOOD)
    c.save()
    rotate_about(c, DIAG + 0.1)
    rrect(c, 47.5, 18, 5, 76, 2.2)
    fill_stroke(c, lin(c, 47.5, 0, 52.5, 0, [(0, dk(a, 0.5)), (0.4, lt(a, 0.3)), (1, dk(a, 0.6))]))
    c.move_to(14, 34)
    c.curve_to(26, 16, 74, 16, 86, 34)
    c.curve_to(72, 26, 28, 26, 14, 34)
    c.close_path()
    fill_stroke(c, lin(c, 0, 16, 0, 34, metal_stops(m)))
    metal_rect(c, 45, 17, 10, 12, P(p, "t", DARKSTEEL), r=2)
    c.restore()


def scythe(c, p):
    m, a, e = P(p, "m", DARKSTEEL), P(p, "a", hx("3a2a4a")), P(p, "e", hx("9a6cff"))
    c.save()
    rotate_about(c, 0.35)
    rrect(c, 47.5, 12, 5, 82, 2.2)
    fill_stroke(c, lin(c, 47.5, 0, 52.5, 0, [(0, dk(a, 0.5)), (0.4, lt(a, 0.3)), (1, dk(a, 0.6))]))
    c.move_to(50, 14)
    c.curve_to(30, 6, 12, 14, 6, 34)
    c.curve_to(18, 22, 34, 20, 50, 26)
    c.close_path()
    fill_stroke(c, lin(c, 6, 0, 50, 0, metal_stops(m)))
    c.move_to(9, 31)
    c.curve_to(18, 20, 34, 16, 48, 22)
    c.set_line_width(1.4)
    c.set_source_rgba(*lt(e, 0.4), 1)
    c.stroke()
    if P(p, "g", None):
        gem(c, 50, 20, 4, p["g"])
    c.restore()


def chainsword(c, p):
    m, e = P(p, "m", DARKSTEEL), P(p, "e", hx("7cff4a"))
    c.save()
    rotate_about(c, DIAG)
    rrect(c, 42, 8, 16, 56, 7)
    fill_stroke(c, lin(c, 42, 0, 58, 0, metal_stops(m)))
    # teeth
    for i in range(12):
        y = 12 + i * 4.4
        poly(c, [(58, y), (61.5, y + 1.6), (58, y + 3.2)])
        fill_stroke(c, STEEL, 0.7)
        poly(c, [(42, y + 2), (38.5, y + 3.6), (42, y + 5.2)])
        fill_stroke(c, STEEL, 0.7)
    rrect(c, 46, 14, 8, 44, 4)
    c.set_source_rgba(*e, 0.9)
    c.fill()
    metal_rect(c, 38, 62, 24, 10, P(p, "a", hx("5a6a3a")), r=2.5)
    ball(c, 50, 67, 3.5, e)
    rrect(c, 46.5, 72, 7, 16, 1.5)
    fill_stroke(c, dk(LEATHER, 0.2))
    c.restore()


def bow(c, p):
    m, a = P(p, "m", WOOD), P(p, "a", GOLD)
    e = P(p, "e", None)
    c.save()
    rotate_about(c, -0.25)
    c.move_to(36, 10)
    c.curve_to(72, 22, 72, 78, 36, 90)
    c.curve_to(62, 72, 62, 28, 36, 10)
    c.close_path()
    fill_stroke(c, lin(c, 36, 0, 72, 0, [(0, dk(m, 0.4)), (0.5, lt(m, 0.35)), (1, dk(m, 0.5))]))
    metal_rect(c, 60, 42, 8, 16, a, r=2, horizontal=True)
    # string
    c.move_to(37, 11)
    c.line_to(37, 89)
    c.set_line_width(0.9)
    c.set_source_rgba(*(lt(e, 0.6) if e else (0.95, 0.92, 0.85)), 1)
    c.stroke()
    # arrow
    if "arrow" in P(p, "v", "arrow"):
        c.move_to(26, 50)
        c.line_to(84, 50)
        c.set_line_width(1.8)
        c.set_source_rgb(*dk(m, 0.3))
        c.stroke()
        poly(c, [(90, 50), (82, 46), (84, 50), (82, 54)])
        fill_stroke(c, STEEL, 1.0)
        poly(c, [(26, 50), (21, 45.5), (30, 47), (30, 53), (21, 54.5)])
        fill_stroke(c, P(p, "f", hx("d84a3a")), 0.9)
    if P(p, "g", None):
        gem(c, 64, 50, 3.4, p["g"])
    c.restore()


def cannon(c, p):
    m, a = P(p, "m", BRONZE), P(p, "a", hx("5a3a22"))
    c.save()
    rotate_about(c, -0.5)
    rrect(c, 22, 38, 60, 22, 9)
    fill_stroke(c, lin(c, 0, 38, 0, 60, metal_stops(m)))
    for x in (30, 50, 70):
        metal_rect(c, x, 36, 5, 26, P(p, "t", GOLD), r=1.5, horizontal=True)
    ellipse(c, 82, 49, 4.5, 11)
    fill_stroke(c, dk(m, 0.75), 1.2)
    ball(c, 34, 66, 9, a)
    c.restore()


def whip(c, p):
    m, a = P(p, "m", DARKSTEEL), P(p, "a", LEATHER)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.move_to(30, 74)
    c.curve_to(10, 50, 34, 18, 60, 26)
    c.curve_to(86, 34, 80, 66, 58, 62)
    c.curve_to(42, 58, 48, 42, 62, 44)
    c.set_line_width(7.5)
    c.set_source_rgb(*OUTLINE)
    c.stroke_preserve()
    c.set_line_width(5)
    c.set_source_rgb(*m)
    c.stroke_preserve()
    c.set_line_width(1.6)
    c.set_source_rgba(*lt(m, 0.5), 1)
    c.stroke()
    for t in range(10):
        ang = t * 0.62 + 2.2
        x = 50 + 22 * math.cos(ang) * (1 - t * 0.03)
        y = 46 + 20 * math.sin(ang) * (1 - t * 0.03)
        poly(c, [(x - 1.6, y), (x + 1.6, y), (x, y - 4)])
        fill_stroke(c, STEEL, 0.6)
    rrect(c, 24, 70, 9, 20, 2)
    fill_stroke(c, lin(c, 24, 0, 33, 0, [(0, dk(a, 0.4)), (0.5, lt(a, 0.2)), (1, dk(a, 0.5))]))
    ball(c, 28.5, 91, 3, GOLD)


def claw(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", DARKSTEEL)
    metal_rect(c, 26, 58, 42, 26, a, r=6)
    for i, dx in enumerate((-14, 0, 14)):
        x = 47 + dx
        c.move_to(x - 4, 60)
        c.curve_to(x - 6, 40, x + 2, 22, x + 14, 12 + i * 2)
        c.curve_to(x + 6, 26, x + 4, 44, x + 4, 60)
        c.close_path()
        fill_stroke(c, lin(c, x - 6, 0, x + 14, 0, metal_stops(m)))
    if P(p, "g", None):
        gem(c, 47, 71, 5, p["g"])


# ------------------------------------------------------------ magic ---


def book(c, p):
    m, a = P(p, "m", hx("3c4fb0")), P(p, "a", GOLD)
    v = P(p, "v", "")
    # pages block
    poly(c, [(26, 22), (76, 16), (80, 82), (30, 88)])
    fill_stroke(c, lin(c, 26, 0, 80, 0, [(0, hx("efe4c8")), (1, hx("b9a882"))]))
    # cover
    poly(c, [(20, 20), (70, 14), (74, 80), (24, 86)])
    fill_stroke(c, lin(c, 20, 14, 74, 86, [(0, lt(m, 0.25)), (0.5, m), (1, dk(m, 0.55))]), 1.6)
    # spine band
    poly(c, [(20, 20), (27, 19.2), (31, 85.2), (24, 86)])
    c.set_source_rgba(*dk(m, 0.4), 1)
    c.fill()
    # corners
    for (x, y, s) in ((70, 14, -1), (74, 80, -1)):
        poly(c, [(x, y), (x - 9, y + (1 if y < 50 else -1) * 1), (x, y + (8 if y < 50 else -8))])
        fill_stroke(c, lin(c, x - 9, y, x, y, metal_stops(a)), 1.0)
    # emblem
    emb = P(p, "emb", "gem")
    cx, cy = 48, 50
    if emb == "skull":
        ball(c, cx, cy - 2, 9, hx("e8e2d0"))
        ellipse(c, cx - 3.5, cy - 2, 2.4, 2.8)
        ellipse(c, cx + 3.5, cy - 2, 2.4, 2.8)
        c.set_source_rgb(*P(p, "e", hx("201828")))
        c.fill()
        rrect(c, cx - 4.5, cy + 5, 9, 4, 1)
        fill_stroke(c, hx("d8d0bc"), 0.8)
    elif emb == "eye":
        ellipse(c, cx, cy, 11, 6.5)
        fill_stroke(c, hx("f0e8d8"), 1.2)
        ball(c, cx, cy, 4.5, P(p, "g", hx("d03a3a")), 0.8)
    elif emb == "rune":
        c.new_sub_path()
        c.arc(cx, cy, 11, 0, 2 * math.pi)
        c.set_line_width(2.2)
        c.set_source_rgb(*a)
        c.stroke()
        poly(c, [(cx, cy - 9), (cx + 7, cy + 5), (cx - 7, cy + 5)], close=True)
        c.set_line_width(1.6)
        c.stroke()
        gem(c, cx, cy + 1, 3.4, P(p, "g", hx("7ad8ff")))
    else:
        poly(c, [(cx, cy - 14), (cx + 10, cy), (cx, cy + 14), (cx - 10, cy)])
        fill_stroke(c, lin(c, cx - 10, 0, cx + 10, 0, metal_stops(a)), 1.2)
        gem(c, cx, cy, 6.5, P(p, "g", hx("7ad8ff")))
    if "clasp" in v:
        metal_rect(c, 66, 42, 12, 8, a, r=1.5, horizontal=False)


def staff(c, p):
    m, a = P(p, "m", WOOD), P(p, "a", GOLD)
    v = P(p, "v", "")
    c.save()
    rotate_about(c, DIAG + 0.3)
    rrect(c, 47.6, 30, 4.8, 64, 2.2)
    fill_stroke(c, lin(c, 47.6, 0, 52.4, 0, [(0, dk(m, 0.5)), (0.4, lt(m, 0.35)), (1, dk(m, 0.6))]))
    for y in (52, 76):
        metal_rect(c, 46.5, y, 7, 3, a, r=1)
    top = P(p, "top", "orb")
    if top == "crystal":
        c.move_to(44, 32)
        c.curve_to(36, 22, 40, 12, 46, 8)
        c.move_to(56, 32)
        c.curve_to(64, 22, 60, 12, 54, 8)
        c.set_line_width(3.2)
        c.set_source_rgb(*OUTLINE)
        c.stroke_preserve()
        c.set_line_width(2)
        c.set_source_rgb(*a)
        c.stroke()
        gem(c, 50, 18, 11, P(p, "g", hx("68b8ff")), shape="diamond")
    elif top == "wings":
        for s in (-1, 1):
            c.move_to(50, 30)
            c.curve_to(50 + s * 10, 26, 50 + s * 22, 14, 50 + s * 24, 4)
            c.curve_to(50 + s * 16, 14, 50 + s * 14, 18, 50 + s * 6, 20)
            c.close_path()
            fill_stroke(c, lin(c, 50, 0, 50 + s * 24, 0, metal_stops(a)), 1.1)
        ball(c, 50, 22, 7.5, P(p, "g", hx("68b8ff")), glow=True)
    else:
        metal_poly(c, [(42, 32), (58, 32), (55, 26), (45, 26)], a)
        ball(c, 50, 18, 10, P(p, "g", hx("68b8ff")), glow=True)
        c.new_sub_path()
        c.arc(50, 18, 12.5, math.pi * 0.85, math.pi * 2.15)
        c.set_line_width(2.6)
        c.set_source_rgb(*OUTLINE)
        c.stroke_preserve()
        c.set_line_width(1.5)
        c.set_source_rgb(*a)
        c.stroke()
    c.restore()


def wand(c, p):
    m, a = P(p, "m", hx("3b2a55")), P(p, "a", GOLD)
    c.save()
    rotate_about(c, DIAG)
    poly(c, [(48, 36), (52, 36), (51.2, 88), (48.8, 88)])
    fill_stroke(c, lin(c, 48, 0, 52, 0, [(0, dk(m, 0.4)), (0.5, lt(m, 0.4)), (1, dk(m, 0.5))]))
    for y in (46, 70):
        metal_rect(c, 46.5, y, 7, 3, a, r=1)
    metal_poly(c, [(44, 38), (56, 38), (58, 30), (50, 33), (42, 30)], a, horizontal=False)
    gem(c, 50, 20, 11, P(p, "g", hx("ff7a3a")), shape="diamond")
    c.restore()


def rod(c, p):
    """Needlessly large: a fat club-like rod."""
    m, a = P(p, "m", hx("5a3a8a")), P(p, "a", GOLD)
    c.save()
    rotate_about(c, DIAG)
    poly(c, [(43, 30), (57, 30), (54, 88), (46, 88)])
    fill_stroke(c, lin(c, 43, 0, 57, 0, [(0, dk(m, 0.5)), (0.45, lt(m, 0.35)), (1, dk(m, 0.6))]))
    for y in (40, 58, 76):
        metal_rect(c, 44, y, 12, 4, a, r=1.5)
    ball(c, 50, 22, 13, P(p, "g", hx("b46cff")), glow=True)
    for ang in range(0, 360, 60):
        x = 50 + 13.5 * math.cos(math.radians(ang))
        y = 22 + 13.5 * math.sin(math.radians(ang))
        poly(c, [(x, y), (x + 3 * math.cos(math.radians(ang + 90)), y + 3 * math.sin(math.radians(ang + 90))),
                 (50 + 18 * math.cos(math.radians(ang)), 22 + 18 * math.sin(math.radians(ang)))])
        fill_stroke(c, a, 0.8)
    c.restore()


def orb(c, p):
    g = P(p, "g", hx("8a5cff"))
    a = P(p, "a", GOLD)
    v = P(p, "v", "")
    if "stand" in v:
        metal_poly(c, [(36, 86), (64, 86), (58, 74), (42, 74)], a, horizontal=True)
    ball(c, 50, 48, 26, g, width=1.8, glow=True)
    # swirl
    c.save()
    c.new_sub_path()
    c.arc(50, 48, 25, 0, 2 * math.pi)
    c.clip()
    c.set_line_width(2)
    for i in range(3):
        c.new_sub_path()
        c.arc(50 + i * 3, 50 - i * 2, 8 + i * 6, 0.4 + i, 3.2 + i)
        c.set_source_rgba(*lt(g, 0.7), 0.7 - i * 0.15)
        c.stroke()
    c.restore()
    if "ring" in v:
        c.save()
        c.translate(50, 48)
        c.rotate(-0.35)
        c.scale(1, 0.3)
        c.new_sub_path()
        c.arc(0, 0, 36, 0, 2 * math.pi)
        c.restore()
        c.set_line_width(4.2)
        c.set_source_rgb(*OUTLINE)
        c.stroke_preserve()
        c.set_line_width(2.6)
        c.set_source_rgb(*a)
        c.stroke()


def crystal(c, p):
    g = P(p, "g", hx("ff4a5a"))
    v = P(p, "v", "")

    def one(cx, cy, w, h, col):
        pts = [(cx, cy - h / 2), (cx + w / 2, cy - h / 2 + w * 0.45), (cx + w / 2, cy + h / 2 - w * 0.3), (cx, cy + h / 2),
               (cx - w / 2, cy + h / 2 - w * 0.3), (cx - w / 2, cy - h / 2 + w * 0.45)]
        poly(c, pts)
        fill_stroke(c, lin(c, cx - w / 2, 0, cx + w / 2, 0, [(0, lt(col, 0.35)), (0.48, lt(col, 0.1)), (0.52, dk(col, 0.25)), (1, dk(col, 0.6))]), 1.5)
        c.move_to(cx, cy - h / 2)
        c.line_to(cx, cy + h / 2)
        c.set_line_width(0.6)
        c.set_source_rgba(*lt(col, 0.7), 0.8)
        c.stroke()
        c.move_to(cx - w * 0.3, cy - h / 2 + w * 0.6)
        c.line_to(cx - w * 0.3, cy + h * 0.15)
        c.set_line_width(1.1)
        c.set_source_rgba(1, 1, 1, 0.8)
        c.stroke()
    if "cluster" in v:
        one(34, 58, 14, 40, dk(g, 0.15))
        one(66, 60, 13, 34, dk(g, 0.1))
        one(50, 46, 20, 62, g)
    elif "tear" in v:
        c.move_to(50, 12)
        c.curve_to(62, 34, 72, 46, 72, 62)
        c.curve_to(72, 76, 62, 86, 50, 86)
        c.curve_to(38, 86, 28, 76, 28, 62)
        c.curve_to(28, 46, 38, 34, 50, 12)
        c.close_path()
        fill_stroke(c, rad(c, 50, 62, 0, 28, [(0, lt(g, 0.7)), (0.5, g), (1, dk(g, 0.5))], fx=42, fy=54), 1.6)
        ellipse(c, 41, 56, 4, 7)
        c.set_source_rgba(1, 1, 1, 0.7)
        c.fill()
    else:
        one(50, 50, 30, 70, g)
    if P(p, "a", None):
        metal_poly(c, [(36, 80), (64, 80), (60, 88), (40, 88)], p["a"])


def gemstone(c, p):
    a = P(p, "a", GOLD)
    c.new_sub_path()
    c.arc(50, 50, 30, 0, 2 * math.pi)
    fill_stroke(c, rad(c, 50, 50, 20, 32, [(0, dk(a, 0.3)), (0.5, lt(a, 0.4)), (1, dk(a, 0.5))]), 1.6)
    for i in range(8):
        ang = i * math.pi / 4
        ball(c, 50 + 26 * math.cos(ang), 50 + 26 * math.sin(ang), 2.3, lt(a, 0.2), 0.8)
    gem(c, 50, 50, 22, P(p, "g", hx("3ac0ff")), width=1.6, shape=P(p, "shape", "hex"))


def ring(c, p):
    a, g = P(p, "a", GOLD), P(p, "g", hx("3a8cff"))
    c.save()
    c.translate(50, 58)
    c.scale(1, 0.85)
    c.new_sub_path()
    c.arc(0, 0, 26, 0, 2 * math.pi)
    c.new_sub_path()
    c.arc_negative(0, 0, 18, 2 * math.pi, 0)
    c.restore()
    fill_stroke(c, lin(c, 24, 0, 76, 0, metal_stops(a)), 1.6)
    metal_poly(c, [(38, 36), (62, 36), (58, 24), (42, 24)], a)
    gem(c, 50, 22, 11, g, width=1.5, shape=P(p, "shape", "oval"))


def pendant(c, p):
    a, g = P(p, "a", GOLD), P(p, "g", hx("ff5a6a"))
    c.move_to(26, 12)
    c.curve_to(30, 40, 42, 50, 50, 52)
    c.curve_to(58, 50, 70, 40, 74, 12)
    c.set_line_width(2.6)
    c.set_source_rgb(*OUTLINE)
    c.stroke_preserve()
    c.set_line_width(1.5)
    c.set_source_rgb(*a)
    c.set_dash([2.2, 1.0])
    c.stroke()
    c.set_dash([])
    shape = P(p, "shape", "round")
    if shape == "leaf":
        c.move_to(50, 50)
        c.curve_to(70, 58, 68, 80, 50, 90)
        c.curve_to(32, 80, 30, 58, 50, 50)
        c.close_path()
        fill_stroke(c, lin(c, 30, 50, 70, 90, metal_stops(a)), 1.6)
        gem(c, 50, 70, 10, g, shape="tear")
    else:
        c.new_sub_path()
        c.arc(50, 68, 18, 0, 2 * math.pi)
        fill_stroke(c, rad(c, 50, 68, 12, 19, [(0, dk(a, 0.3)), (0.6, lt(a, 0.35)), (1, dk(a, 0.5))]), 1.6)
        gem(c, 50, 68, 12, g, shape=P(p, "gshape", "hex"))


def chalice(c, p):
    a, liq = P(p, "a", hx("d8dce8")), P(p, "g", hx("5ad0ff"))
    c.move_to(26, 24)
    c.curve_to(26, 50, 40, 58, 50, 58)
    c.curve_to(60, 58, 74, 50, 74, 24)
    c.close_path()
    fill_stroke(c, lin(c, 26, 0, 74, 0, metal_stops(a)), 1.6)
    ellipse(c, 50, 24, 24, 5.5)
    fill_stroke(c, rad(c, 50, 24, 0, 24, [(0, lt(liq, 0.6)), (1, liq)]), 1.2)
    metal_rect(c, 46.5, 56, 7, 18, a, r=1.5, horizontal=True)
    ellipse(c, 50, 79, 17, 5)
    fill_stroke(c, lin(c, 33, 0, 67, 0, metal_stops(a)), 1.4)
    gem(c, 50, 42, 5, P(p, "e", hx("ffd04a")))


def hourglass(c, p):
    a, sand = P(p, "a", GOLD), P(p, "g", hx("ffd27a"))
    for y in (14, 80):
        metal_rect(c, 26, y, 48, 7, a, r=2)
    for x in (30, 66):
        metal_rect(c, x, 20, 4, 60, a, r=1.5, horizontal=True)
    c.move_to(36, 21)
    c.curve_to(36, 40, 47, 46, 49, 50)
    c.curve_to(47, 54, 36, 60, 36, 80)
    c.line_to(64, 80)
    c.curve_to(64, 60, 53, 54, 51, 50)
    c.curve_to(53, 46, 64, 40, 64, 21)
    c.close_path()
    c.set_source_rgba(0.85, 0.95, 1.0, 0.28)
    c.fill_preserve()
    c.set_line_width(1.2)
    c.set_source_rgb(*OUTLINE)
    c.stroke()
    poly(c, [(40, 32), (60, 32), (51, 47), (49, 47)])
    c.set_source_rgb(*sand)
    c.fill()
    poly(c, [(38, 79), (62, 79), (54, 66), (46, 66)])
    c.set_source_rgb(*dk(sand, 0.1))
    c.fill()
    c.move_to(50, 48)
    c.line_to(50, 66)
    c.set_line_width(1)
    c.set_source_rgb(*sand)
    c.stroke()
    c.move_to(39, 25)
    c.line_to(41, 36)
    c.set_line_width(1.2)
    c.set_source_rgba(1, 1, 1, 0.7)
    c.stroke()


def stopwatch(c, p):
    a = P(p, "a", GOLD)
    metal_rect(c, 46, 10, 8, 8, a, r=1.5)
    c.new_sub_path()
    c.arc(50, 54, 33, 0, 2 * math.pi)
    fill_stroke(c, rad(c, 50, 54, 26, 34, [(0, dk(a, 0.3)), (0.5, lt(a, 0.4)), (1, dk(a, 0.5))]), 1.6)
    c.new_sub_path()
    c.arc(50, 54, 27, 0, 2 * math.pi)
    fill_stroke(c, rad(c, 50, 50, 0, 27, [(0, hx("fbf6e8")), (1, hx("c9bea0"))]), 1.2)
    for i in range(12):
        ang = i * math.pi / 6
        c.move_to(50 + 22 * math.cos(ang), 54 + 22 * math.sin(ang))
        c.line_to(50 + 25 * math.cos(ang), 54 + 25 * math.sin(ang))
    c.set_line_width(1.4)
    c.set_source_rgb(*OUTLINE)
    c.stroke()
    c.move_to(50, 54)
    c.line_to(50, 34)
    c.move_to(50, 54)
    c.line_to(63, 60)
    c.set_line_width(2.2)
    c.stroke()
    ball(c, 50, 54, 2.5, a, 0.8)


def gear(c, p):
    m, e = P(p, "m", BRONZE), P(p, "e", hx("3ad8ff"))
    n, R, r = 10, 34, 27
    pts = []
    for i in range(n * 2):
        ang = i * math.pi / n
        rr = R if i % 2 == 0 else r
        pts.append((50 + rr * math.cos(ang - 0.12), 50 + rr * math.sin(ang - 0.12)))
        pts.append((50 + rr * math.cos(ang + 0.12), 50 + rr * math.sin(ang + 0.12)))
    poly(c, pts)
    fill_stroke(c, rad(c, 50, 50, 10, R, [(0, lt(m, 0.4)), (0.6, m), (1, dk(m, 0.5))], fx=44, fy=42), 1.6)
    c.new_sub_path()
    c.arc(50, 50, 16, 0, 2 * math.pi)
    fill_stroke(c, dk(m, 0.5), 1.2)
    ball(c, 50, 50, 11, e, glow=True)
    for i in range(4):
        ang = i * math.pi / 2 + math.pi / 4
        ball(c, 50 + 21 * math.cos(ang), 50 + 21 * math.sin(ang), 2.2, lt(m, 0.4), 0.7)


def rocket(c, p):
    m, e = P(p, "m", BRONZE), P(p, "e", hx("3ad8ff"))
    c.save()
    rotate_about(c, 0.6)
    for dx in (-11, 11):
        rrect(c, 50 + dx - 7, 26, 14, 44, 7)
        fill_stroke(c, lin(c, 50 + dx - 7, 0, 50 + dx + 7, 0, metal_stops(m)), 1.5)
        poly(c, [(50 + dx - 7, 66), (50 + dx + 7, 66), (50 + dx + 4, 74), (50 + dx - 4, 74)])
        fill_stroke(c, DARKSTEEL, 1.2)
        # flame
        c.move_to(50 + dx - 4, 74)
        c.curve_to(50 + dx - 5, 84, 50 + dx, 92, 50 + dx, 96)
        c.curve_to(50 + dx, 92, 50 + dx + 5, 84, 50 + dx + 4, 74)
        c.close_path()
        c.set_source(lin(c, 0, 74, 0, 96, [(0, (1, 1, 1)), (0.3, lt(e, 0.4)), (1, e, 0)]))
        c.fill()
    metal_rect(c, 34, 40, 32, 8, DARKSTEEL, r=2)
    ball(c, 50, 44, 4.5, e, glow=True)
    c.restore()


def heart(c, p):
    g = P(p, "g", hx("e8323f"))
    v = P(p, "v", "")
    c.move_to(50, 84)
    c.curve_to(22, 64, 12, 46, 18, 32)
    c.curve_to(24, 18, 42, 16, 50, 30)
    c.curve_to(58, 16, 76, 18, 82, 32)
    c.curve_to(88, 46, 78, 64, 50, 84)
    c.close_path()
    if "steel" in v:
        fill_stroke(c, lin(c, 18, 20, 82, 80, metal_stops(hx("c7ccd6"))), 2)
        c.move_to(50, 80)
        c.curve_to(28, 62, 22, 48, 26, 36)
        c.curve_to(30, 26, 44, 26, 50, 36)
        c.curve_to(56, 26, 70, 26, 74, 36)
        c.curve_to(78, 48, 72, 62, 50, 80)
        c.close_path()
        fill_stroke(c, rad(c, 44, 44, 0, 36, [(0, lt(g, 0.5)), (0.5, g), (1, dk(g, 0.5))]), 1.2)
        for (x, y) in ((50, 30), (20, 34), (80, 34), (50, 84)):
            ball(c, x, y, 2.6, STEEL, 0.8)
    else:
        fill_stroke(c, rad(c, 42, 40, 0, 44, [(0, lt(g, 0.55)), (0.45, g), (1, dk(g, 0.55))]), 2)
    ellipse(c, 34, 38, 6, 4)
    c.set_source_rgba(1, 1, 1, 0.55)
    c.fill()
    if "veins" in v:
        c.move_to(50, 34)
        c.curve_to(46, 46, 56, 54, 50, 70)
        c.move_to(36, 44)
        c.curve_to(42, 50, 40, 58, 46, 62)
        c.set_line_width(1.2)
        c.set_source_rgba(*dk(g, 0.5), 0.9)
        c.stroke()


def flame(c, p):
    e = P(p, "e", hx("ff6a1a"))

    def tongue(s, col, a=1.0):
        c.save()
        c.translate(50, 86)
        c.scale(s, s)
        c.move_to(0, 0)
        c.curve_to(-26, -4, -28, -30, -12, -46)
        c.curve_to(-14, -34, -6, -30, -4, -32)
        c.curve_to(-10, -50, 2, -66, 10, -72)
        c.curve_to(6, -56, 20, -48, 18, -36)
        c.curve_to(24, -40, 26, -46, 24, -52)
        c.curve_to(34, -36, 28, -6, 0, 0)
        c.close_path()
        c.restore()
        c.set_source(lin(c, 0, 14, 0, 86, [(0, lt(col, 0.4), a), (1, col, a)]))
        c.fill_preserve()
        c.set_line_width(1.4)
        c.set_source_rgba(*OUTLINE, 0.9 * a)
        c.stroke()
    tongue(1.0, dk(e, 0.1))
    c.save()
    c.translate(0, 18)
    tongue(0.62, lt(e, 0.35))
    c.restore()
    c.save()
    c.translate(0, 34)
    tongue(0.35, (1, 0.96, 0.8))
    c.restore()


def snowflake(c, p):
    e = P(p, "e", hx("9ae6ff"))
    c.save()
    c.translate(50, 50)
    for i in range(6):
        c.save()
        c.rotate(i * math.pi / 3)
        poly(c, [(0, -3), (2.6, -6), (2.4, -32), (0, -38), (-2.4, -32), (-2.6, -6)])
        fill_stroke(c, lin(c, -3, 0, 3, 0, [(0, lt(e, 0.5)), (1, dk(e, 0.2))]), 1.2)
        for y, l in ((-16, 9), (-26, 6)):
            for s in (-1, 1):
                poly(c, [(0, y), (s * l, y - l * 0.9), (s * (l - 2), y - l * 0.9 - 2), (0, y - 4)])
                fill_stroke(c, lt(e, 0.25), 0.9)
        c.restore()
    c.restore()
    gem(c, 50, 50, 8, lt(e, 0.2), shape="hex")


def bolt(c, p):
    e = P(p, "e", hx("ffd84a"))
    poly(c, [(58, 8), (28, 52), (46, 52), (36, 92), (74, 40), (54, 40), (66, 8)])
    fill_stroke(c, lin(c, 28, 8, 74, 92, [(0, (1, 1, 0.9)), (0.4, lt(e, 0.3)), (1, dk(e, 0.2))]), 1.8)
    c.move_to(58, 14)
    c.line_to(36, 48)
    c.set_line_width(1.4)
    c.set_source_rgba(1, 1, 1, 0.85)
    c.stroke()


def star(c, p):
    e = P(p, "e", hx("ffe27a"))
    pts = []
    for i in range(10):
        ang = i * math.pi / 5 - math.pi / 2
        rr = 38 if i % 2 == 0 else 16
        pts.append((50 + rr * math.cos(ang), 52 + rr * math.sin(ang)))
    poly(c, pts)
    fill_stroke(c, rad(c, 50, 50, 0, 38, [(0, (1, 1, 1)), (0.4, lt(e, 0.3)), (1, dk(e, 0.3))]), 1.8)


def bead(c, p):
    g, a = P(p, "g", hx("5aff9a")), P(p, "a", WOOD)
    c.move_to(20, 30)
    c.curve_to(30, 80, 70, 80, 80, 30)
    c.set_line_width(1.4)
    c.set_source_rgb(*dk(a, 0.3))
    c.stroke()
    for i in range(7):
        t = i / 6
        x = 20 + 60 * t
        y = 30 + 37 * math.sin(math.pi * t)
        ball(c, x, y, 5.5, a if i != 3 else g, 1.1)
    ball(c, 50, 67, 11, g, 1.4, glow=True)


def chain(c, p):
    m, e = P(p, "m", DARKSTEEL), P(p, "e", hx("b03aff"))
    c.save()
    rotate_about(c, DIAG)
    for i in range(5):
        y = 14 + i * 16
        c.save()
        c.translate(50, y)
        if i % 2:
            c.scale(0.45, 1)
        ellipse(c, 0, 0, 10, 11)
        c.restore()
        c.set_line_width(6.4)
        c.set_source_rgb(*OUTLINE)
        c.stroke_preserve()
        c.set_line_width(4.2)
        c.set_source(lin(c, 40, 0, 60, 0, metal_stops(m)))
        c.stroke()
    c.restore()
    ball(c, 50, 50, 7, e, glow=True)


def eye_ward(c, p):
    e = P(p, "e", hx("ff3a5a"))
    m = P(p, "m", hx("6a4a3a"))
    poly(c, [(38, 90), (62, 90), (58, 40), (42, 40)])
    fill_stroke(c, lin(c, 38, 0, 62, 0, [(0, dk(m, 0.4)), (0.5, lt(m, 0.3)), (1, dk(m, 0.5))]))
    metal_rect(c, 36, 84, 28, 6, DARKSTEEL, r=2)
    c.move_to(26, 40)
    c.curve_to(30, 18, 70, 18, 74, 40)
    c.curve_to(70, 46, 30, 46, 26, 40)
    c.close_path()
    fill_stroke(c, lin(c, 0, 18, 0, 46, metal_stops(DARKSTEEL)))
    ellipse(c, 50, 34, 13, 7.5)
    fill_stroke(c, hx("f0e6d8"), 1.2)
    ball(c, 50, 34, 5.5, e, 0.9, glow=True)
    ellipse(c, 50, 34, 1.4, 4)
    c.set_source_rgb(*OUTLINE)
    c.fill()


def mask(c, p):
    m, e = P(p, "m", hx("3a4a6a")), P(p, "e", hx("c04aff"))
    c.move_to(50, 12)
    c.curve_to(76, 12, 84, 34, 80, 54)
    c.curve_to(76, 74, 62, 90, 50, 92)
    c.curve_to(38, 90, 24, 74, 20, 54)
    c.curve_to(16, 34, 24, 12, 50, 12)
    c.close_path()
    fill_stroke(c, lin(c, 20, 0, 80, 0, metal_stops(m)), 1.8)
    for s in (-1, 1):
        c.move_to(50 + s * 6, 46)
        c.curve_to(50 + s * 12, 38, 50 + s * 22, 38, 50 + s * 26, 42)
        c.curve_to(50 + s * 22, 52, 50 + s * 12, 54, 50 + s * 6, 46)
        c.close_path()
        c.set_source_rgb(*dk(m, 0.85))
        c.fill_preserve()
        c.set_line_width(1.2)
        c.set_source_rgb(*OUTLINE)
        c.stroke()
        glow(c, 50 + s * 16, 45, 7, e, 1.0)
    c.move_to(50, 14)
    c.line_to(50, 90)
    c.set_line_width(1)
    c.set_source_rgba(*dk(m, 0.5), 0.9)
    c.stroke()
    poly(c, [(42, 66), (58, 66), (56, 74), (44, 74)])
    c.set_source_rgb(*dk(m, 0.8))
    c.fill()
    gem(c, 50, 26, 5, P(p, "g", e), shape="diamond")


def crown(c, p):
    a, g = P(p, "a", GOLD), P(p, "g", hx("c04aff"))
    v = P(p, "v", "")
    pts = [(20, 72), (16, 30), (32, 48), (40, 20), (50, 42), (60, 20), (68, 48), (84, 30), (80, 72)]
    poly(c, pts)
    fill_stroke(c, lin(c, 16, 20, 84, 72, metal_stops(a)), 1.7)
    metal_rect(c, 18, 66, 64, 12, a, r=2)
    for x, y in ((16, 30), (40, 20), (60, 20), (84, 30)):
        ball(c, x, y, 3, lt(a, 0.2), 1)
    for x in (32, 50, 68):
        gem(c, x, 72, 4, g)
    gem(c, 50, 52, 7, g, shape="diamond")
    if "shatter" in v:
        c.move_to(62, 22)
        c.line_to(58, 36)
        c.line_to(64, 44)
        c.line_to(60, 60)
        c.set_line_width(1.5)
        c.set_source_rgb(*OUTLINE)
        c.stroke()


def wing(c, p):
    m, a = P(p, "m", hx("f4f0e6")), P(p, "a", GOLD)
    v = P(p, "v", "")

    def one(s):
        c.save()
        if s < 0:
            c.translate(100, 0)
            c.scale(-1, 1)
        for i in range(5):
            y0 = 30 + i * 9
            c.move_to(52, y0 - 4)
            c.curve_to(64, y0 - 10 - i * 2, 80, y0 - 16 - i * 2, 92 - i * 5, y0 - 22 + i * 7)
            c.curve_to(78, y0 + 2, 64, y0 + 6, 52, y0 + 6)
            c.close_path()
            fill_stroke(c, lin(c, 52, 0, 92, 0, [(0, dk(m, 0.15)), (0.5, m), (1, lt(m, 0.4))]), 1.2)
        c.restore()
    one(1)
    if "pair" in v:
        one(-1)
    if "plate" in v:
        metal_poly(c, [(38, 30), (62, 30), (66, 58), (50, 76), (34, 58)], P(p, "t", STEEL))
    gem(c, 50, 44, 7, P(p, "g", hx("ffe07a")), shape="tear")


def gauntlet(c, p):
    m, g = P(p, "m", STEEL), P(p, "g", hx("ff4a3a"))
    # cuff
    metal_poly(c, [(32, 66), (68, 66), (72, 92), (28, 92)], dk(m, 0.15))
    # fist
    rrect(c, 28, 26, 44, 44, 10)
    fill_stroke(c, lin(c, 28, 0, 72, 0, metal_stops(m)), 1.7)
    for i in range(4):
        rrect(c, 30 + i * 10, 20, 10, 18, 4)
        fill_stroke(c, lin(c, 0, 20, 0, 38, metal_stops(m)), 1.3)
    rrect(c, 20, 40, 14, 22, 6)
    fill_stroke(c, lin(c, 20, 0, 34, 0, metal_stops(m)), 1.3)
    gem(c, 52, 52, 8, g, shape="hex")
    e = P(p, "e", None)
    if e is not None:
        for (x, y) in ((30, 30), (70, 64), (24, 70)):
            sparkle(c, x, y, 5, e)


def bracer(c, p):
    m, g = P(p, "m", hx("8ad8ff")), P(p, "g", hx("3aff9a"))
    c.save()
    rotate_about(c, -0.4)
    poly(c, [(30, 24), (70, 20), (74, 80), (26, 84)])
    fill_stroke(c, lin(c, 26, 0, 74, 0, metal_stops(m)), 1.8)
    for y in (32, 74):
        metal_rect(c, 26, y, 48, 5, P(p, "a", STEEL), r=2)
    gem(c, 50, 52, 12, g, shape="hex")
    c.restore()


def mirror(c, p):
    a, g = P(p, "a", GOLD), P(p, "g", hx("8ad8ff"))
    c.save()
    rotate_about(c, 0.5)
    metal_rect(c, 46, 60, 8, 30, a, r=2, horizontal=True)
    ellipse(c, 50, 36, 24, 28)
    fill_stroke(c, lin(c, 26, 0, 74, 0, metal_stops(a)), 1.8)
    ellipse(c, 50, 36, 19, 23)
    fill_stroke(c, lin(c, 30, 14, 70, 58, [(0, lt(g, 0.7)), (0.5, g), (1, dk(g, 0.4))]), 1.2)
    c.move_to(40, 22)
    c.line_to(46, 48)
    c.set_line_width(2.4)
    c.set_source_rgba(1, 1, 1, 0.6)
    c.stroke()
    c.restore()


def censer(c, p):
    a, e = P(p, "a", GOLD), P(p, "e", hx("ffb43a"))
    c.move_to(50, 6)
    c.line_to(50, 26)
    c.set_line_width(1.8)
    c.set_source_rgb(*dk(a, 0.3))
    c.stroke()
    ball(c, 50, 54, 24, a)
    c.save()
    c.new_sub_path()
    c.arc(50, 54, 23, 0, 2 * math.pi)
    c.clip()
    for i in range(5):
        x = 34 + i * 8
        rrect(c, x, 40, 4, 22, 2)
        c.set_source_rgb(*dk(a, 0.7))
        c.fill()
        rrect(c, x + 0.8, 44, 2.4, 14, 1.2)
        c.set_source_rgb(*lt(e, 0.3))
        c.fill()
    c.restore()
    metal_poly(c, [(38, 30), (62, 30), (58, 24), (42, 24)], a)
    metal_poly(c, [(40, 78), (60, 78), (64, 86), (36, 86)], a)
    for i in range(3):
        c.move_to(44 + i * 6, 24)
        c.curve_to(40 + i * 6, 16, 50 + i * 6, 12, 46 + i * 6, 4)
        c.set_line_width(1.6)
        c.set_source_rgba(*lt(e, 0.5), 0.7)
        c.stroke()


def idol(c, p):
    m, e = P(p, "m", hx("e0c8a0")), P(p, "e", hx("ffe27a"))
    c.move_to(50, 14)
    c.curve_to(62, 14, 64, 28, 58, 34)
    c.curve_to(70, 40, 72, 64, 66, 76)
    c.line_to(70, 86)
    c.line_to(30, 86)
    c.line_to(34, 76)
    c.curve_to(28, 64, 30, 40, 42, 34)
    c.curve_to(36, 28, 38, 14, 50, 14)
    c.close_path()
    fill_stroke(c, lin(c, 30, 0, 70, 0, [(0, dk(m, 0.35)), (0.4, lt(m, 0.3)), (1, dk(m, 0.5))]), 1.7)
    ellipse(c, 45.5, 24, 1.8, 1.4)
    ellipse(c, 54.5, 24, 1.8, 1.4)
    c.set_source_rgb(*e)
    c.fill()
    c.move_to(38, 50)
    c.curve_to(44, 58, 56, 58, 62, 50)
    c.set_line_width(2)
    c.set_source_rgb(*dk(m, 0.5))
    c.stroke()
    gem(c, 50, 64, 6, P(p, "g", e), shape="diamond")


def hat(c, p):
    m, a = P(p, "m", hx("4a3aa0")), P(p, "a", GOLD)
    c.move_to(46, 8)
    c.curve_to(56, 10, 62, 18, 58, 26)
    c.curve_to(66, 36, 72, 50, 72, 62)
    c.line_to(28, 62)
    c.curve_to(30, 44, 40, 30, 44, 22)
    c.curve_to(36, 18, 38, 10, 46, 8)
    c.close_path()
    fill_stroke(c, lin(c, 28, 0, 72, 0, [(0, dk(m, 0.5)), (0.4, lt(m, 0.3)), (1, dk(m, 0.6))]), 1.7)
    ellipse(c, 50, 66, 40, 10)
    fill_stroke(c, lin(c, 0, 56, 0, 76, [(0, lt(m, 0.2)), (1, dk(m, 0.6))]), 1.7)
    rrect(c, 28, 56, 44, 7, 2)
    fill_stroke(c, lin(c, 0, 56, 0, 63, metal_stops(a)), 1.2)
    gem(c, 50, 59.5, 5.5, P(p, "g", hx("ff4a7a")))
    for (x, y) in ((38, 40), (56, 30), (62, 48)):
        sparkle(c, x, y, 3.2, hx("ffe8a0"), 0.9)


def belt(c, p):
    m, a = P(p, "m", hx("8a5a3a")), P(p, "a", GOLD)
    c.save()
    c.translate(50, 54)
    c.scale(1, 0.55)
    c.new_sub_path()
    c.arc(0, 0, 38, 0, 2 * math.pi)
    c.new_sub_path()
    c.arc_negative(0, 0, 28, 2 * math.pi, 0)
    c.restore()
    fill_stroke(c, lin(c, 0, 30, 0, 76, [(0, lt(m, 0.3)), (1, dk(m, 0.5))]), 1.7)
    metal_rect(c, 36, 58, 28, 22, a, r=4)
    rrect(c, 42, 63, 16, 12, 2)
    c.set_source_rgb(*dk(m, 0.6))
    c.fill()
    gem(c, 50, 69, 5, P(p, "g", hx("ff4a5a")))


# ------------------------------------------------------------ defense ---


def shield(c, p):
    m, a = P(p, "m", hx("3a6ac0")), P(p, "a", GOLD)
    v = P(p, "v", "kite")
    if v == "round":
        c.new_sub_path()
        c.arc(50, 50, 36, 0, 2 * math.pi)
        fill_stroke(c, rad(c, 50, 50, 30, 37, [(0, dk(a, 0.3)), (0.5, lt(a, 0.4)), (1, dk(a, 0.5))]), 1.8)
        c.new_sub_path()
        c.arc(50, 50, 30, 0, 2 * math.pi)
        fill_stroke(c, rad(c, 42, 40, 0, 34, [(0, lt(m, 0.35)), (0.6, m), (1, dk(m, 0.55))]), 1.3)
        for i in range(8):
            ang = i * math.pi / 4
            ball(c, 50 + 33 * math.cos(ang), 50 + 33 * math.sin(ang), 1.8, lt(a, 0.3), 0.6)
        ball(c, 50, 50, 10, a)
    else:
        if v == "tower":
            pts = [(22, 14), (78, 14), (78, 62), (50, 90), (22, 62)]
        else:
            pts = None
        if pts:
            poly(c, pts)
        else:
            c.move_to(50, 12)
            c.curve_to(62, 18, 74, 18, 82, 16)
            c.curve_to(84, 52, 72, 76, 50, 92)
            c.curve_to(28, 76, 16, 52, 18, 16)
            c.curve_to(26, 18, 38, 18, 50, 12)
            c.close_path()
        fill_stroke(c, lin(c, 16, 0, 84, 0, metal_stops(a)), 2)
        c.save()
        c.translate(50, 50)
        c.scale(0.82, 0.82)
        c.translate(-50, -50)
        if pts:
            poly(c, pts)
        else:
            c.move_to(50, 12)
            c.curve_to(62, 18, 74, 18, 82, 16)
            c.curve_to(84, 52, 72, 76, 50, 92)
            c.curve_to(28, 76, 16, 52, 18, 16)
            c.curve_to(26, 18, 38, 18, 50, 12)
            c.close_path()
        c.restore()
        fill_stroke(c, lin(c, 20, 14, 80, 88, [(0, lt(m, 0.35)), (0.5, m), (1, dk(m, 0.55))]), 1.2)
    emb = P(p, "emb", None)
    if emb == "sun":
        for i in range(12):
            ang = i * math.pi / 6
            poly(c, [(50 + 8 * math.cos(ang - 0.15), 48 + 8 * math.sin(ang - 0.15)),
                     (50 + 18 * math.cos(ang), 48 + 18 * math.sin(ang)),
                     (50 + 8 * math.cos(ang + 0.15), 48 + 8 * math.sin(ang + 0.15))])
            fill_stroke(c, lt(a, 0.25), 0.7)
        ball(c, 50, 48, 9, P(p, "g", hx("ffb43a")), glow=True)
    elif emb == "cross":
        metal_rect(c, 46, 24, 8, 50, a, r=1.5, horizontal=True)
        metal_rect(c, 32, 38, 36, 8, a, r=1.5)
        gem(c, 50, 42, 5, P(p, "g", hx("ff4a5a")))
    elif emb == "spikes":
        for (x, y) in ((36, 34), (64, 34), (50, 56), (36, 60), (64, 60)):
            poly(c, [(x - 4, y + 3), (x, y - 7), (x + 4, y + 3)])
            fill_stroke(c, lin(c, x - 4, 0, x + 4, 0, metal_stops(STEEL)), 1)
    elif emb == "leaf":
        c.move_to(50, 26)
        c.curve_to(68, 38, 64, 62, 50, 72)
        c.curve_to(36, 62, 32, 38, 50, 26)
        c.close_path()
        fill_stroke(c, lin(c, 32, 0, 68, 0, [(0, hx("9aff6a")), (1, hx("2a8a3a"))]), 1.2)
        c.move_to(50, 30)
        c.line_to(50, 70)
        c.set_line_width(1)
        c.set_source_rgb(*hx("1a5a2a"))
        c.stroke()
    elif emb == "face":
        ellipse(c, 50, 48, 12, 15)
        fill_stroke(c, lin(c, 38, 0, 62, 0, metal_stops(a)), 1.2)
        for s in (-1, 1):
            ellipse(c, 50 + s * 5, 45, 2.4, 1.6)
            c.set_source_rgb(*P(p, "e", hx("ffe27a")))
            c.fill()
    elif emb == "gem":
        gem(c, 50, 48, 9, P(p, "g", hx("ff4a5a")), shape="hex")
    elif emb == "skull":
        ball(c, 50, 46, 10, hx("e8e2d0"))
        for s in (-1, 1):
            ellipse(c, 50 + s * 4, 46, 2.6, 3)
            c.set_source_rgb(*P(p, "e", hx("201828")))
            c.fill()


def armor(c, p):
    m, a = P(p, "m", STEEL), P(p, "a", GOLD)
    v = P(p, "v", "plate")
    if v == "cloth":
        c.move_to(30, 16)
        c.curve_to(40, 22, 60, 22, 70, 16)
        c.line_to(86, 30)
        c.line_to(76, 42)
        c.line_to(72, 38)
        c.line_to(72, 86)
        c.line_to(28, 86)
        c.line_to(28, 38)
        c.line_to(24, 42)
        c.line_to(14, 30)
        c.close_path()
        fill_stroke(c, lin(c, 14, 0, 86, 0, [(0, dk(m, 0.45)), (0.4, lt(m, 0.2)), (1, dk(m, 0.55))]), 1.8)
        for y in (46, 58, 70):
            c.move_to(30, y)
            c.line_to(70, y)
        c.set_line_width(0.8)
        c.set_source_rgba(*dk(m, 0.5), 0.8)
        c.stroke()
        c.move_to(38, 20)
        c.curve_to(44, 30, 56, 30, 62, 20)
        c.set_line_width(2)
        c.set_source_rgb(*a)
        c.stroke()
        return
    # plate chest
    c.move_to(30, 18)
    c.curve_to(40, 24, 60, 24, 70, 18)
    c.curve_to(76, 30, 78, 40, 76, 52)
    c.curve_to(74, 68, 64, 82, 50, 88)
    c.curve_to(36, 82, 26, 68, 24, 52)
    c.curve_to(22, 40, 24, 30, 30, 18)
    c.close_path()
    fill_stroke(c, lin(c, 22, 0, 78, 0, metal_stops(m)), 1.9)
    for s in (-1, 1):
        c.save()
        if s < 0:
            c.translate(100, 0)
            c.scale(-1, 1)
        c.move_to(68, 18)
        c.curve_to(80, 14, 90, 22, 90, 36)
        c.curve_to(84, 34, 78, 36, 76, 42)
        c.curve_to(76, 32, 72, 24, 68, 18)
        c.close_path()
        fill_stroke(c, lin(c, 68, 14, 90, 42, metal_stops(a)), 1.5)
        c.restore()
    c.move_to(50, 26)
    c.line_to(50, 84)
    c.set_line_width(1.2)
    c.set_source_rgba(*dk(m, 0.5), 0.9)
    c.stroke()
    if v == "chain":
        c.save()
        c.move_to(30, 18)
        c.curve_to(40, 24, 60, 24, 70, 18)
        c.curve_to(76, 30, 78, 40, 76, 52)
        c.curve_to(74, 68, 64, 82, 50, 88)
        c.curve_to(36, 82, 26, 68, 24, 52)
        c.curve_to(22, 40, 24, 30, 30, 18)
        c.clip()
        c.set_line_width(0.7)
        c.set_source_rgba(*dk(m, 0.55), 0.85)
        for yy in range(20, 90, 4):
            for xx in range(20, 82, 4):
                c.new_sub_path()
                c.arc(xx + (2 if (yy // 4) % 2 else 0), yy, 1.6, 0, 2 * math.pi)
        c.stroke()
        c.restore()
    if v in ("thorns", "bramble"):
        for (x, y) in ((34, 34), (66, 34), (30, 56), (70, 56), (42, 72), (58, 72), (50, 44)):
            poly(c, [(x - 3, y + 3), (x + (2 if x > 50 else -2), y - 8), (x + 3, y + 3)])
            fill_stroke(c, lin(c, x - 3, 0, x + 3, 0, [(0, lt(P(p, "e", STEEL), 0.4)), (1, dk(P(p, "e", STEEL), 0.4))]), 0.9)
    if v == "dead":
        for y in (40, 56, 70):
            c.move_to(30, y)
            c.curve_to(40, y + 4, 60, y + 4, 70, y)
            c.set_line_width(1.4)
            c.set_source_rgba(*dk(m, 0.6), 1)
            c.stroke()
    g = P(p, "g", None)
    if g is not None:
        gem(c, 50, 44, 7.5, g, shape=P(p, "gshape", "hex"))


def cloak(c, p):
    m, a = P(p, "m", hx("8a2a3a")), P(p, "a", GOLD)
    v = P(p, "v", "")
    c.move_to(50, 12)
    c.curve_to(64, 12, 70, 22, 70, 30)
    c.curve_to(80, 50, 86, 72, 82, 90)
    c.curve_to(72, 84, 62, 92, 50, 86)
    c.curve_to(38, 92, 28, 84, 18, 90)
    c.curve_to(14, 72, 20, 50, 30, 30)
    c.curve_to(30, 22, 36, 12, 50, 12)
    c.close_path()
    fill_stroke(c, lin(c, 14, 0, 86, 0, [(0, dk(m, 0.55)), (0.3, lt(m, 0.15)), (0.5, dk(m, 0.2)), (0.7, lt(m, 0.25)), (1, dk(m, 0.6))]), 1.8)
    # hood opening
    c.move_to(50, 20)
    c.curve_to(60, 20, 62, 30, 60, 38)
    c.curve_to(56, 44, 44, 44, 40, 38)
    c.curve_to(38, 30, 40, 20, 50, 20)
    c.close_path()
    c.set_source(rad(c, 50, 34, 0, 14, [(0, dk(m, 0.95)), (1, dk(m, 0.75))]))
    c.fill()
    e = P(p, "e", None)
    if e is not None:
        for s in (-1, 1):
            ellipse(c, 50 + s * 4, 32, 1.6, 1.1)
            c.set_source_rgb(*lt(e, 0.4))
            c.fill()
            glow(c, 50 + s * 4, 32, 4, e, 0.8)
    # folds
    for x0, x1 in ((40, 34), (60, 66), (50, 50)):
        c.move_to(x0, 48)
        c.curve_to(x0, 64, x1, 72, x1, 86)
        c.set_line_width(1.1)
        c.set_source_rgba(*dk(m, 0.55), 0.9)
        c.stroke()
    metal_rect(c, 41, 44, 18, 5, a, r=2)
    gem(c, 50, 46.5, 4.6, P(p, "g", lt(a, 0.1)))
    if "veil" in v:
        c.move_to(22, 18)
        c.curve_to(40, 30, 60, 30, 78, 18)
        c.curve_to(84, 50, 74, 70, 70, 86)
        c.line_to(30, 86)
        c.curve_to(26, 70, 16, 50, 22, 18)
        c.close_path()
        c.set_source_rgba(*lt(P(p, "e", hx("c8a0ff")), 0.4), 0.28)
        c.fill()
    if "sash" in v:
        c.move_to(30, 52)
        c.curve_to(44, 58, 58, 58, 72, 50)
        c.line_to(72, 58)
        c.curve_to(58, 66, 44, 66, 30, 60)
        c.close_path()
        fill_stroke(c, lin(c, 0, 50, 0, 66, metal_stops(P(p, "t", hx("d8e0ff")))), 1.1)


def boots(c, p):
    m, a = P(p, "m", hx("7a4a2a")), P(p, "a", GOLD)
    v = P(p, "v", "")
    c.move_to(34, 14)
    c.line_to(62, 14)
    c.curve_to(62, 34, 60, 46, 62, 56)
    c.curve_to(74, 60, 86, 66, 88, 76)
    c.curve_to(88, 84, 84, 86, 78, 86)
    c.line_to(30, 86)
    c.curve_to(28, 70, 32, 40, 34, 14)
    c.close_path()
    fill_stroke(c, lin(c, 28, 0, 88, 0, [(0, dk(m, 0.5)), (0.35, lt(m, 0.25)), (0.6, m), (1, dk(m, 0.55))]), 1.9)
    # sole
    rrect(c, 28, 82, 62, 7, 3)
    fill_stroke(c, dk(m, 0.65), 1.4)
    # cuff
    metal_rect(c, 31, 12, 34, 8, P(p, "t", a), r=2)
    if "plated" in v:
        for y in (28, 42):
            metal_rect(c, 32, y, 30, 9, STEEL, r=2)
        metal_poly(c, [(60, 58), (80, 64), (86, 76), (64, 76)], STEEL)
    if "wings" in v:
        for i in range(3):
            c.move_to(34, 30 + i * 7)
            c.curve_to(26, 26 + i * 6, 16, 22 + i * 7, 8, 24 + i * 9)
            c.curve_to(18, 32 + i * 7, 26, 34 + i * 7, 34, 36 + i * 7)
            c.close_path()
            fill_stroke(c, lin(c, 8, 0, 34, 0, [(0, (1, 1, 1)), (1, hx("c8d8e8"))]), 1)
    if "fur" in v:
        for i in range(7):
            x = 31 + i * 5
            c.move_to(x, 22)
            c.curve_to(x - 2, 26, x + 2, 28, x, 30)
            c.set_line_width(1.6)
            c.set_source_rgb(*hx("e8dcc8"))
            c.stroke()
    if "laces" in v:
        for y in range(24, 54, 6):
            c.move_to(50, y)
            c.line_to(60, y + 3)
        c.set_line_width(1.2)
        c.set_source_rgb(*hx("e8dcc8"))
        c.stroke()
    if "spikes" in v:
        for x in (34, 46, 58, 70, 80):
            poly(c, [(x - 2, 89), (x, 94), (x + 2, 89)])
            fill_stroke(c, STEEL, 0.6)
    if "swirl" in v:
        c.new_sub_path()
        c.arc(46, 52, 8, 0.5, 5.5)
        c.set_line_width(2)
        c.set_source_rgb(*P(p, "e", hx("8ad8ff")))
        c.stroke()
    g = P(p, "g", None)
    if g is not None:
        gem(c, 48, 16, 4.5, g)


def potion(c, p):
    g, a = P(p, "g", hx("ff3a4a")), P(p, "a", hx("c8d8e8"))
    v = P(p, "v", "")
    if "elixir" in v:
        c.move_to(44, 26)
        c.line_to(44, 40)
        c.line_to(30, 82)
        c.curve_to(30, 88, 70, 88, 70, 82)
        c.line_to(56, 40)
        c.line_to(56, 26)
        c.close_path()
        fill_stroke(c, (0.85, 0.95, 1.0), 1.8)
        c.save()
        c.move_to(44, 26)
        c.line_to(44, 40)
        c.line_to(30, 82)
        c.curve_to(30, 88, 70, 88, 70, 82)
        c.line_to(56, 40)
        c.line_to(56, 26)
        c.close_path()
        c.clip()
        rrect(c, 20, 52, 60, 40, 0)
        c.set_source(lin(c, 30, 0, 70, 0, [(0, dk(g, 0.4)), (0.4, lt(g, 0.3)), (1, dk(g, 0.5))]))
        c.fill()
        for (x, y, r) in ((42, 66, 2.2), (54, 74, 1.6), (48, 58, 1.2)):
            c.new_sub_path()
            c.arc(x, y, r, 0, 2 * math.pi)
            c.set_source_rgba(1, 1, 1, 0.6)
            c.fill()
        c.restore()
        c.move_to(40, 50)
        c.line_to(34, 76)
        c.set_line_width(1.6)
        c.set_source_rgba(1, 1, 1, 0.75)
        c.stroke()
        metal_rect(c, 40, 16, 20, 10, P(p, "cork", WOOD), r=2)
        return
    # round flask
    c.new_sub_path()
    c.arc(50, 60, 26, -1.25, math.pi + 1.25)
    c.line_to(44, 26)
    c.line_to(56, 26)
    c.close_path()
    fill_stroke(c, (0.85, 0.95, 1.0), 1.8)
    c.save()
    c.new_sub_path()
    c.arc(50, 60, 25, 0, 2 * math.pi)
    c.clip()
    c.move_to(20, 54)
    c.curve_to(36, 50, 64, 58, 80, 52)
    c.line_to(80, 90)
    c.line_to(20, 90)
    c.close_path()
    c.set_source(rad(c, 50, 68, 0, 30, [(0, lt(g, 0.4)), (0.6, g), (1, dk(g, 0.5))]))
    c.fill()
    for (x, y, r) in ((42, 70, 2.6), (56, 64, 1.8), (50, 78, 1.4)):
        c.new_sub_path()
        c.arc(x, y, r, 0, 2 * math.pi)
        c.set_source_rgba(1, 1, 1, 0.55)
        c.fill()
    c.restore()
    c.new_sub_path()
    c.arc(50, 60, 26, -1.25, math.pi + 1.25)
    c.set_line_width(1.8)
    c.set_source_rgb(*OUTLINE)
    c.stroke()
    c.new_sub_path()
    c.arc(50, 60, 19, math.pi * 1.05, math.pi * 1.4)
    c.set_line_width(2.6)
    c.set_source_rgba(1, 1, 1, 0.7)
    c.stroke()
    metal_rect(c, 41, 14, 18, 13, P(p, "cork", WOOD), r=2)
    metal_rect(c, 39, 24, 22, 4, a, r=1.5)
    if "skull" in v:
        ball(c, 50, 64, 7, hx("e8e2d0"), 1)
        for s in (-1, 1):
            ellipse(c, 50 + s * 2.6, 64, 1.6, 1.8)
            c.set_source_rgb(*OUTLINE)
            c.fill()
    if "refill" in v:
        metal_rect(c, 22, 54, 56, 5, a, r=2)


def egg(c, p):
    m, e = P(p, "m", hx("6ad8a0")), P(p, "e", hx("ffffff"))
    v = P(p, "v", "")
    # nest
    ellipse(c, 50, 80, 30, 8)
    fill_stroke(c, lin(c, 0, 72, 0, 88, [(0, hx("9a7a4a")), (1, hx("4a3a22"))]), 1.4)
    c.move_to(50, 14)
    c.curve_to(70, 14, 78, 50, 76, 64)
    c.curve_to(74, 80, 62, 86, 50, 86)
    c.curve_to(38, 86, 26, 80, 24, 64)
    c.curve_to(22, 50, 30, 14, 50, 14)
    c.close_path()
    fill_stroke(c, rad(c, 44, 40, 0, 44, [(0, lt(m, 0.55)), (0.5, m), (1, dk(m, 0.5))], fx=40, fy=34), 1.8)
    if "leaf" in v:
        for (x, y, r) in ((40, 50, 0.6), (60, 62, -0.5), (52, 34, 0.2)):
            c.save()
            c.translate(x, y)
            c.rotate(r)
            c.move_to(0, -7)
            c.curve_to(6, -3, 6, 3, 0, 7)
            c.curve_to(-6, 3, -6, -3, 0, -7)
            c.restore()
            fill_stroke(c, hx("3a9a3a"), 0.8)
    elif "flame" in v:
        for (x, y) in ((40, 56), (60, 50), (50, 70)):
            c.move_to(x, y + 6)
            c.curve_to(x - 6, y + 2, x - 2, y - 6, x, y - 8)
            c.curve_to(x + 2, y - 4, x + 6, y + 2, x, y + 6)
            fill_stroke(c, hx("ff7a2a"), 0.8)
    else:
        for (x, y) in ((40, 50), (60, 60), (52, 34), (46, 72)):
            c.move_to(x - 6, y)
            c.curve_to(x - 2, y - 4, x + 2, y + 4, x + 6, y)
            c.set_line_width(1.8)
            c.set_source_rgb(*lt(e, 0.2))
            c.stroke()
    # crack
    c.move_to(36, 30)
    c.line_to(42, 36)
    c.line_to(40, 42)
    c.line_to(46, 46)
    c.set_line_width(1.3)
    c.set_source_rgb(*OUTLINE)
    c.stroke()
    ellipse(c, 40, 30, 5, 3)
    c.set_source_rgba(1, 1, 1, 0.55)
    c.fill()


def seal(c, p):
    """Dark Seal / Mejai's: a wax-sealed medallion."""
    m, g = P(p, "m", hx("3a2a4a")), P(p, "g", hx("b04aff"))
    pts = []
    for i in range(16):
        ang = i * math.pi / 8
        rr = 34 if i % 2 == 0 else 30
        pts.append((50 + rr * math.cos(ang), 50 + rr * math.sin(ang)))
    poly(c, pts)
    fill_stroke(c, rad(c, 44, 42, 0, 36, [(0, lt(m, 0.4)), (0.6, m), (1, dk(m, 0.5))]), 1.8)
    c.new_sub_path()
    c.arc(50, 50, 22, 0, 2 * math.pi)
    c.set_line_width(2.4)
    c.set_source_rgb(*P(p, "a", GOLD))
    c.stroke()
    if P(p, "v", "") == "soul":
        for i in range(6):
            ang = i * math.pi / 3
            ball(c, 50 + 26 * math.cos(ang), 50 + 26 * math.sin(ang), 3, lt(g, 0.3), 0.8, glow=True)
    gem(c, 50, 50, 13, g, shape="diamond")


def jaw(c, p):
    """Fangs / tooth: Nashor's Tooth, Serpent's Fang."""
    m, e = P(p, "m", hx("f0e8d0")), P(p, "e", hx("c04aff"))
    c.save()
    rotate_about(c, 0.3)
    c.move_to(40, 14)
    c.curve_to(64, 14, 70, 40, 62, 62)
    c.curve_to(58, 74, 50, 84, 44, 90)
    c.curve_to(44, 76, 40, 60, 34, 46)
    c.curve_to(28, 32, 28, 14, 40, 14)
    c.close_path()
    fill_stroke(c, lin(c, 28, 0, 70, 0, [(0, dk(m, 0.3)), (0.4, lt(m, 0.4)), (1, dk(m, 0.55))]), 1.8)
    c.move_to(50, 20)
    c.curve_to(58, 36, 56, 56, 46, 80)
    c.set_line_width(1.6)
    c.set_source_rgba(*lt(e, 0.3), 0.95)
    c.stroke()
    metal_rect(c, 30, 12, 34, 7, P(p, "a", GOLD), r=2)
    gem(c, 47, 15.5, 4, P(p, "g", e))
    c.restore()


def scales(c, p):
    """Plated/scaly carapace (Gargoyle, Jak'Sho): a ring of plates around a core."""
    m, e = P(p, "m", hx("6a7a8a")), P(p, "e", hx("ffb43a"))
    for i in range(8):
        ang = i * math.pi / 4 + math.pi / 8
        c.save()
        c.translate(50 + 22 * math.cos(ang), 50 + 22 * math.sin(ang))
        c.rotate(ang + math.pi / 2)
        poly(c, [(-10, -6), (10, -6), (7, 12), (0, 16), (-7, 12)])
        c.restore()
        fill_stroke(c, lin(c, 20, 20, 80, 80, metal_stops(m)), 1.4)
    ball(c, 50, 50, 15, e, 1.6, glow=True)


def lantern(c, p):
    """Mikael's Blessing / Redemption style: a holy lantern."""
    a, e = P(p, "a", GOLD), P(p, "e", hx("ffe9a0"))
    c.new_sub_path()
    c.arc(50, 16, 6, math.pi, 0)
    c.set_line_width(2)
    c.set_source_rgb(*dk(a, 0.2))
    c.stroke()
    metal_poly(c, [(34, 22), (66, 22), (60, 30), (40, 30)], a)
    poly(c, [(38, 30), (62, 30), (64, 72), (36, 72)])
    c.set_source(rad(c, 50, 50, 0, 22, [(0, (1, 1, 1)), (0.4, e), (1, dk(e, 0.3))]))
    c.fill_preserve()
    c.set_line_width(1.5)
    c.set_source_rgb(*OUTLINE)
    c.stroke()
    for x in (38, 50, 62):
        metal_rect(c, x - 1.5, 30, 3, 42, a, r=1, horizontal=True)
    metal_poly(c, [(32, 72), (68, 72), (62, 82), (38, 82)], a)


def plate_star(c, p):
    """Generic emblem tile: a radiant sigil, used for support items."""
    a, g = P(p, "a", GOLD), P(p, "g", hx("7affd8"))
    sym = P(p, "sym", "star")
    for i in range(8):
        ang = i * math.pi / 4
        poly(c, [(50 + 12 * math.cos(ang - 0.25), 50 + 12 * math.sin(ang - 0.25)),
                 (50 + 38 * math.cos(ang), 50 + 38 * math.sin(ang)),
                 (50 + 12 * math.cos(ang + 0.25), 50 + 12 * math.sin(ang + 0.25))])
        fill_stroke(c, lin(c, 12, 12, 88, 88, metal_stops(a)), 1.2)
    c.new_sub_path()
    c.arc(50, 50, 18, 0, 2 * math.pi)
    fill_stroke(c, rad(c, 50, 50, 10, 19, [(0, dk(a, 0.3)), (0.6, lt(a, 0.3)), (1, dk(a, 0.5))]), 1.6)
    if sym == "moon":
        c.new_sub_path()
        c.arc(50, 50, 12, 0, 2 * math.pi)
        c.new_sub_path()
        c.arc_negative(55, 46, 10, 2 * math.pi, 0)
        fill_stroke(c, lin(c, 38, 38, 62, 62, [(0, lt(g, 0.6)), (1, g)]), 1.1)
    else:
        gem(c, 50, 50, 12, g, shape="hex")


SHAPES = {k: v for k, v in globals().items() if callable(v) and not k.startswith("_") and k not in (
    "hx", "mix", "lt", "dk", "lin", "rad", "metal_stops", "fill_stroke", "poly", "bbox_pts", "metal_poly", "rrect",
    "metal_rect", "ellipse", "ball", "gem", "glow", "sparkle", "stripes", "rotate_about", "P")}
