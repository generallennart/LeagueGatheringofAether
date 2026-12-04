"""Renders Margulon's VFX props with Blender (bpy 5.x, Cycles CPU) into characters/margulon/fx/.

    python props_blender.py <out_dir>        (with the `bpy` module, e.g. a venv with `pip install bpy`)

  heli.png       attack helicopter seen from straight above, nose to the right (no main rotor: the game draws a
                 motion-blurred rotor disc over it), 320 px wide
  grenade.png    8 frames (64 px) of the frag grenade tumbling, seen from the game camera (50 deg)
  rocket.png     the launcher rocket, side view from the game camera, nose to the right (128x48)
  casing.png     4 frames (24 px) of a spent brass casing tumbling

Palette from PLAN.md: olive #4D5531, gunmetal #3A3D42, brass #D9A441/#8C5E1C/#F3D27A, arcane violet #9B5CFF.
"""
import math
import os
import sys

if "--outline" in sys.argv:   # post pass only, no Blender needed
    bpy = None
else:
    import bpy
    from mathutils import Vector

OUT = os.path.abspath(sys.argv[-1] if len(sys.argv) > 1 else ".")
os.makedirs(OUT, exist_ok=True)


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.55, 0.62, 0.75, 1)
    bg.inputs[1].default_value = 0.55
    return sc


def mat(name, col, rough=0.5, metal=0.0, emit=None, emit_str=0.0, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = srgb(col)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = spec
    if emit:
        b.inputs["Emission Color"].default_value = srgb(emit)
        b.inputs["Emission Strength"].default_value = emit_str
    return m


def obj_mat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)
    return o


def smooth(o, bevel=0.0, sub=0):
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.shade_smooth()
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 2
    if sub:
        md = o.modifiers.new("s", "SUBSURF")
        md.levels = sub
        md.render_levels = sub
    o.select_set(False)
    return o


def cube(loc, scale, m, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return smooth(obj_mat(o, m), bevel)


def cyl(loc, r, depth, m, rot=(0, 0, 0), verts=24, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(location=loc, radius=r, depth=depth, rotation=rot, vertices=verts)
    return smooth(obj_mat(bpy.context.object, m), bevel)


def sphere(loc, scale, m, rot=(0, 0, 0), seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, segments=seg, ring_count=seg // 2, rotation=rot)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return smooth(obj_mat(o, m))


def cone(loc, r1, r2, depth, m, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cone_add(location=loc, radius1=r1, radius2=r2, depth=depth, rotation=rot, vertices=verts)
    return smooth(obj_mat(bpy.context.object, m))


def torus(loc, R, r, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(location=loc, major_radius=R, minor_radius=r, rotation=rot)
    return smooth(obj_mat(bpy.context.object, m))


def sun(rot=(math.radians(40), math.radians(-30), math.radians(-35)), energy=4.0):
    bpy.ops.object.light_add(type="SUN", rotation=rot)
    l = bpy.context.object
    l.data.energy = energy
    l.data.angle = math.radians(8)
    return l


def ortho_cam(size, elev_deg, loc_target=(0, 0, 0), res=(256, 256), dist=20):
    sc = bpy.context.scene
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = size
    e = math.radians(elev_deg)
    t = Vector(loc_target)
    # camera looks toward +y (screen up = far), from -y and above
    cam.location = t + Vector((0, -math.cos(e) * dist, math.sin(e) * dist))
    d = t - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    return cam


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    return o


# ------------------------------------------------------------- helicopter ---

def heli():
    reset()
    olive = mat("olive", "#55603a", 0.55)
    olive_d = mat("olive_d", "#3a4228", 0.6)
    metal = mat("metal", "#3A3D42", 0.35, 0.8)
    glass = mat("glass", "#1b2633", 0.08, 0.0, spec=1.0)
    rune = mat("rune", "#9B5CFF", 0.4, 0.0, "#9B5CFF", 1.6)
    gold = mat("gold", "#D9A441", 0.3, 1.0)
    warn = mat("warn", "#c9b23a", 0.5)
    parts = []
    # fuselage: X is nose direction
    parts.append(sphere((0.2, 0, 0), (2.2, 1.0, 0.85), olive))
    parts.append(sphere((1.6, 0, -0.08), (1.0, 0.7, 0.6), olive))
    # tandem canopy
    parts.append(sphere((1.3, 0, 0.45), (1.0, 0.5, 0.45), glass))
    parts.append(cube((1.25, 0, 0.75), (0.75, 0.02, 0.06), metal))
    # engine humps
    for y in (-0.42, 0.42):
        parts.append(sphere((-0.35, y, 0.55), (0.95, 0.3, 0.3), olive_d))
        parts.append(cyl((-1.25, y, 0.55), 0.18, 0.2, metal, rot=(0, math.pi / 2, 0)))
    # tail boom
    parts.append(cone((-2.9, 0, 0.12), 0.55, 0.22, 2.8, olive, rot=(0, -math.pi / 2, 0)))
    parts.append(cube((-4.25, 0, 0.55), (0.35, 0.05, 0.6), olive_d, bevel=0.03))
    parts.append(cube((-3.95, 0, 0.15), (0.12, 0.8, 0.04), olive_d, bevel=0.02))  # stabiliser
    # tail rotor (static, blurred in game by being thin)
    parts.append(cyl((-4.3, 0.12, 0.7), 0.5, 0.03, metal, rot=(math.pi / 2, 0, 0), verts=32))
    # stub wings with rocket pods and a hellfire rail
    for s in (-1, 1):
        parts.append(cube((0.1, s * 1.35, 0.0), (0.55, 0.85, 0.07), olive_d, bevel=0.04))
        parts.append(cyl((0.25, s * 1.85, -0.18), 0.3, 1.3, olive_d, rot=(0, math.pi / 2, 0), verts=20))
        parts.append(cyl((0.92, s * 1.85, -0.18), 0.3, 0.06, metal, rot=(0, math.pi / 2, 0), verts=20))
        parts.append(cyl((0.1, s * 0.95, -0.22), 0.08, 1.0, metal, rot=(0, math.pi / 2, 0), verts=12))
        # violet rune star on each wing (the familiar is enchanted)
        parts.append(cyl((0.05, s * 1.3, 0.08), 0.3, 0.02, rune, verts=5))
    # chin minigun
    parts.append(sphere((2.25, 0, -0.45), (0.25, 0.25, 0.22), metal))
    parts.append(cyl((2.75, 0, -0.5), 0.07, 0.9, metal, rot=(0, math.pi / 2, 0), verts=12))
    # rotor mast + hub (blades are drawn in game)
    parts.append(cyl((0.05, 0, 0.95), 0.14, 0.4, metal))
    parts.append(cyl((0.05, 0, 1.18), 0.32, 0.1, gold))
    # skids
    for s in (-1, 1):
        parts.append(cyl((0.2, s * 0.75, -0.95), 0.05, 2.6, metal, rot=(0, math.pi / 2, 0), verts=10))
    # nose sensor turret and panel seams
    parts.append(sphere((2.45, 0, 0.05), (0.32, 0.3, 0.3), metal))
    seam = mat("seam", "#2b301f", 0.7)
    for x in (-0.75, 0.55):
        bpy.ops.mesh.primitive_torus_add(location=(x, 0, 0), major_radius=0.86 if x > 0 else 0.92, minor_radius=0.018,
                                         rotation=(0, math.pi / 2, 0))
        t = bpy.context.object
        t.scale = (1.0, 1.12, 0.95)
        parts.append(smooth(obj_mat(t, seam)))
    # a little flag on the tail fin (stars and stripes, the redneck tell)
    red = mat("red", "#B8202E", 0.5)
    white = mat("white", "#EDE8DC", 0.5)
    blue = mat("blue", "#1B2A5C", 0.5)
    for k in range(4):
        parts.append(cube((-4.25 + 0.0, 0.0, 1.0 - k * 0.12), (0.3, 0.06, 0.03), red if k % 2 == 0 else white))
    parts.append(cube((-4.42, 0.0, 0.94), (0.13, 0.065, 0.1), blue))
    # yellow warning band on the tail
    parts.append(cyl((-1.9, 0, 0.17), 0.36, 0.12, warn, rot=(0, math.pi / 2, 0)))
    sun((math.radians(30), math.radians(-25), math.radians(-40)), 4.5)
    bpy.ops.object.light_add(type="AREA", location=(0, 0, 8))
    bpy.context.object.data.energy = 150
    bpy.context.object.data.size = 10
    ortho_cam(9.6, 90, (-0.55, 0, 0), (320, 320))
    render(os.path.join(OUT, "heli.png"))


# ----------------------------------------------------------------- grenade ---

def grenade():
    reset()
    olive = mat("olive", "#5a6640", 0.5)
    metal = mat("metal", "#8a8d92", 0.3, 1.0)
    brass = mat("brass", "#D9A441", 0.3, 1.0)
    rune = mat("rune", "#9B5CFF", 0.4, 0.0, "#9B5CFF", 1.4)
    parts = []
    body = sphere((0, 0, 0), (0.55, 0.55, 0.7), olive, seg=40)
    # frag grooves: a few dark rings
    groove = mat("groove", "#2c331f", 0.7)
    for z in (-0.35, -0.12, 0.12, 0.35):
        rr = 0.55 * math.sqrt(max(0.0, 1 - (z / 0.7) ** 2)) + 0.005
        parts.append(torus((0, 0, z), rr, 0.025, groove))
    for k in range(6):
        bpy.ops.mesh.primitive_torus_add(location=(0, 0, 0), major_radius=0.62, minor_radius=0.022,
                                         rotation=(math.pi / 2, 0, k * math.pi / 6))
        t = bpy.context.object
        t.scale = (0.9, 0.9, 1.0)
        obj_mat(t, groove)
        parts.append(smooth(t))
    parts.append(cyl((0, 0, 0.72), 0.17, 0.2, metal))
    parts.append(cube((0.1, 0.12, 0.6), (0.06, 0.08, 0.28), metal, rot=(0, math.radians(-25), 0)))   # spoon
    parts.append(torus((0.0, -0.25, 0.8), 0.16, 0.025, brass, rot=(math.pi / 2, 0, 0)))              # pin ring
    parts.append(cyl((0, 0, 0.0), 0.12, 0.04, rune, rot=(math.pi / 2, 0, 0), verts=5))
    g = join([body] + parts, "grenade")
    sun()
    ortho_cam(2.1, 50, (0, 0, 0), (64, 64))
    frames = 8
    for f in range(frames):
        g.rotation_euler = (f / frames * math.tau, math.radians(20), f / frames * math.pi * 0.5)
        render(os.path.join(OUT, "_gren_%d.png" % f))
    _strip("_gren_%d.png", frames, "grenade.png")


def rocket():
    reset()
    olive = mat("olive", "#5c6a3c", 0.5)
    dark = mat("dark", "#2f3238", 0.35, 0.7)
    warn = mat("warn", "#d6b13a", 0.45)
    rune = mat("rune", "#9B5CFF", 0.4, 0.0, "#9B5CFF", 1.8)
    parts = []
    parts.append(cyl((0, 0, 0), 0.22, 2.0, olive, rot=(0, math.pi / 2, 0), verts=32))
    parts.append(cone((1.35, 0, 0), 0.22, 0.02, 0.7, dark, rot=(0, math.pi / 2, 0), verts=32))
    parts.append(cyl((0.75, 0, 0), 0.225, 0.12, warn, rot=(0, math.pi / 2, 0), verts=32))
    parts.append(cyl((0.35, 0, 0), 0.228, 0.06, rune, rot=(0, math.pi / 2, 0), verts=32))
    parts.append(cyl((-1.05, 0, 0), 0.16, 0.2, dark, rot=(0, math.pi / 2, 0), verts=24))
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        parts.append(cube((-0.8, math.cos(a) * 0.32, math.sin(a) * 0.32), (0.28, 0.02, 0.14), dark,
                          rot=(a, 0, 0)))
    r = join(parts, "rocket")
    sun()
    ortho_cam(3.1, 50, (0.1, 0, 0), (128, 48))
    bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
    render(os.path.join(OUT, "rocket.png"))


def casing():
    reset()
    brass = mat("brass", "#E0AC48", 0.22, 1.0)
    rim = mat("rim", "#9a6a22", 0.3, 1.0)
    parts = [cyl((0, 0, 0), 0.12, 0.6, brass, verts=24), cyl((0, 0, -0.3), 0.135, 0.06, rim, verts=24)]
    c = join(parts, "casing")
    sun()
    ortho_cam(0.9, 50, (0, 0, 0), (24, 24))
    for f in range(4):
        c.rotation_euler = (math.radians(70), 0, f / 4 * math.pi)
        render(os.path.join(OUT, "_case_%d.png" % f))
    _strip("_case_%d.png", 4, "casing.png")


def _strip(pattern, n, out):
    imgs = [bpy.data.images.load(os.path.join(OUT, pattern % i)) for i in range(n)]
    w, h = imgs[0].size
    big = bpy.data.images.new("strip", w * n, h, alpha=True)
    import array
    px = array.array("f", [0.0]) * (w * n * h * 4)
    for i, im in enumerate(imgs):
        src = im.pixels[:]
        for y in range(h):
            row = src[y * w * 4:(y + 1) * w * 4]
            start = (y * w * n + i * w) * 4
            px[start:start + w * 4] = array.array("f", row)
    big.pixels = px
    big.filepath_raw = os.path.join(OUT, out)
    big.file_format = "PNG"
    big.save()
    for i in range(n):
        os.remove(os.path.join(OUT, pattern % i))


def outline_pass(path, px=2, col=(26, 22, 14)):
    """Adds a thin dark outline around a rendered prop (League-style edge so it reads on grass)."""
    import numpy as np
    from PIL import Image, ImageFilter
    im = Image.open(path).convert("RGBA")
    a = im.split()[3]
    grown = a.filter(ImageFilter.MaxFilter(px * 2 + 1)).filter(ImageFilter.GaussianBlur(0.6))
    base = Image.new("RGBA", im.size, col + (0,))
    base.putalpha(grown.point(lambda v: int(v * 0.85)))
    base.alpha_composite(im)
    base.save(path)


if __name__ == "__main__" and "--outline" in sys.argv:
    for f in ("heli.png", "grenade.png", "rocket.png"):
        outline_pass(os.path.join(OUT, f), 2 if f == "heli.png" else 1)
elif __name__ == "__main__":
    which = os.environ.get("ONLY", "heli,grenade,rocket,casing").split(",")
    if "heli" in which:
        heli()
    if "grenade" in which:
        grenade()
    if "rocket" in which:
        rocket()
    if "casing" in which:
        casing()

    # outlines (needs Pillow; skipped if this Python has none, run `python3 props_blender.py --outline <dir>` then)
    try:
        for f in ("heli.png", "grenade.png", "rocket.png"):
            outline_pass(os.path.join(OUT, f), 2 if f == "heli.png" else 1)
    except ImportError:
        print("Pillow missing: run the outline pass separately")
