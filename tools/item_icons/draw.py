"""Painted-look vector primitives for item icons (pycairo).

Everything is drawn in a 100x100 unit space on a large canvas and downsampled later,
so outlines stay crisp at shop size. Colors are (r, g, b) floats 0..1.
"""
import math
import cairo


def hx(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def lt(c, t):
    return mix(c, (1, 1, 1), t)


def dk(c, t):
    return mix(c, (0, 0, 0), t)


OUTLINE = (0.05, 0.04, 0.06)

# ------------------------------------------------------------------ fills ---


def lin(c, x0, y0, x1, y1, stops):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    for t, col, *a in stops:
        g.add_color_stop_rgba(t, *col, a[0] if a else 1.0)
    return g


def rad(c, cx, cy, r0, r1, stops, fx=None, fy=None):
    g = cairo.RadialGradient(fx if fx is not None else cx, fy if fy is not None else cy, r0, cx, cy, r1)
    for t, col, *a in stops:
        g.add_color_stop_rgba(t, *col, a[0] if a else 1.0)
    return g


def metal_stops(base, shine=0.75):
    """Polished metal across a surface: dark rim, bright band, mid, glint, dark rim."""
    return [
        (0.0, dk(base, 0.55)),
        (0.22, lt(base, shine * 0.55)),
        (0.42, base),
        (0.58, dk(base, 0.2)),
        (0.74, lt(base, shine)),
        (1.0, dk(base, 0.6)),
    ]


def fill_stroke(c, src, width=1.4, outline=OUTLINE, preserve=False):
    c.set_source(src) if isinstance(src, cairo.Pattern) else c.set_source_rgb(*src)
    c.fill_preserve()
    c.set_source_rgba(*outline, 1.0)
    c.set_line_width(width)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    if preserve:
        c.stroke_preserve()
    else:
        c.stroke()


def poly(c, pts, close=True):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    if close:
        c.close_path()


def bbox_pts(pts):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def metal_poly(c, pts, base, horizontal=True, width=1.4, shine=0.75):
    x0, y0, x1, y1 = bbox_pts(pts)
    poly(c, pts)
    g = lin(c, x0, y0, x1, y0, metal_stops(base, shine)) if horizontal else lin(c, x0, y0, x0, y1, metal_stops(base, shine))
    fill_stroke(c, g, width)


def rrect(c, x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
    c.close_path()


def metal_rect(c, x, y, w, h, base, r=1.5, horizontal=False, width=1.3):
    rrect(c, x, y, w, h, r)
    g = lin(c, x, y, x + w, y, metal_stops(base)) if horizontal else lin(c, x, y, x, y + h, metal_stops(base))
    fill_stroke(c, g, width)


def ellipse(c, cx, cy, rx, ry):
    c.save()
    c.translate(cx, cy)
    c.scale(rx, ry)
    c.new_sub_path()
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.restore()


def ball(c, cx, cy, r, col, width=1.3, glow=False):
    """A shaded sphere / round gem."""
    c.new_sub_path()
    c.arc(cx, cy, r, 0, 2 * math.pi)
    g = rad(c, cx, cy, 0, r, [(0, lt(col, 0.7)), (0.35, lt(col, 0.15)), (0.8, col), (1, dk(col, 0.55))],
            fx=cx - r * 0.35, fy=cy - r * 0.4)
    fill_stroke(c, g, width)
    # specular
    c.new_sub_path()
    ellipse(c, cx - r * 0.33, cy - r * 0.38, r * 0.28, r * 0.18)
    c.set_source_rgba(1, 1, 1, 0.85)
    c.fill()
    if glow:
        c.new_sub_path()
        c.arc(cx + r * 0.3, cy + r * 0.35, r * 0.25, 0, 2 * math.pi)
        c.set_source_rgba(*lt(col, 0.5), 0.5)
        c.fill()


def gem(c, cx, cy, r, col, width=1.2, shape="diamond", rot=0.0):
    """A faceted cut gem: outer outline, crown table, facet lines and a glint."""
    c.save()
    c.translate(cx, cy)
    c.rotate(rot)
    if shape == "diamond":
        pts = [(0, -r), (r * 0.78, 0), (0, r), (-r * 0.78, 0)]
    elif shape == "hex":
        pts = [(r * math.cos(a), r * math.sin(a)) for a in [math.pi / 6 + i * math.pi / 3 for i in range(6)]]
    elif shape == "oval":
        pts = [(r * 0.75 * math.cos(a), r * math.sin(a)) for a in [i * math.pi / 5 for i in range(10)]]
    else:  # tear
        pts = [(0, -r), (r * 0.6, -r * 0.1), (r * 0.65, r * 0.4), (0, r), (-r * 0.65, r * 0.4), (-r * 0.6, -r * 0.1)]
    poly(c, pts)
    g = lin(c, -r, -r, r, r, [(0, lt(col, 0.65)), (0.45, col), (1, dk(col, 0.6))])
    fill_stroke(c, g, width)
    # facets
    c.set_line_width(width * 0.45)
    c.set_source_rgba(*lt(col, 0.8), 0.7)
    for p in pts:
        c.move_to(0, 0)
        c.line_to(*p)
    c.stroke()
    # table
    t = [(p[0] * 0.42, p[1] * 0.42 - r * 0.05) for p in pts]
    poly(c, t)
    c.set_source_rgba(*lt(col, 0.45), 0.9)
    c.fill()
    # glint
    c.move_to(-r * 0.35, -r * 0.45)
    c.line_to(-r * 0.12, -r * 0.62)
    c.set_line_width(width * 0.9)
    c.set_source_rgba(1, 1, 1, 0.95)
    c.stroke()
    c.restore()


def glow(c, cx, cy, r, col, a=0.8):
    c.new_sub_path()
    c.arc(cx, cy, r, 0, 2 * math.pi)
    c.set_source(rad(c, cx, cy, 0, r, [(0, lt(col, 0.5), a), (0.35, col, a * 0.55), (1, col, 0.0)]))
    c.fill()


def sparkle(c, x, y, s, col=(1, 1, 1), a=1.0):
    c.save()
    c.translate(x, y)
    glow(c, 0, 0, s * 1.3, col, a * 0.6)
    pts = []
    for i in range(8):
        ang = i * math.pi / 4 - math.pi / 2
        rr = s if i % 2 == 0 else s * 0.18
        if i % 4 == 2:
            rr = s * 0.6
        pts.append((rr * math.cos(ang), rr * math.sin(ang)))
    poly(c, pts)
    c.set_source_rgba(*lt(col, 0.6), a)
    c.fill()
    c.restore()


def stripes(c, x0, y0, x1, y1, n, col, a=0.5, w=0.8):
    """Diagonal wrap lines (leather grip) inside the current clip."""
    c.set_line_width(w)
    c.set_source_rgba(*col, a)
    h = y1 - y0
    for i in range(n + 2):
        y = y0 + h * i / n
        c.move_to(x0, y)
        c.line_to(x1, y - h / n * 0.7)
    c.stroke()


def rotate_about(c, ang, cx=50, cy=50):
    c.translate(cx, cy)
    c.rotate(ang)
    c.translate(-cx, -cy)
