#!/usr/bin/env python3
"""Q geometry check sheet: crops the qg shot's frames at steps 0, 4, 8 (log lines "[sgeo] <step> <frame>") around
the zone and stacks them. In each panel the thin white line is the exact League outline computed by the harness
(independent of SionFx); the crimson area under it is the in-game telegraph.
  geo_sheet.py <capture_out_dir>   -> <dir>/qg_geometry.png"""
import re, sys
from PIL import Image, ImageDraw
out = sys.argv[1]
steps = [tuple(map(int, m.groups())) for m in re.finditer(r"^\[sgeo\] (\d+) (\d+)$", open(out + "/log.txt").read(), re.M)]
panels = []
for st, fr in steps:
    im = Image.open("%s/frames/f%08d.png" % (out, fr)).convert("RGB").crop((360, 230, 1240, 670))
    panels.append(im.resize((im.width * 3 // 2, im.height * 3 // 2), Image.LANCZOS))
W = Image.new("RGB", (panels[0].width, sum(p.height for p in panels) + 40 + 6 * len(panels)), (16, 16, 16))
d = ImageDraw.Draw(W)
d.text((10, 12), "Sion Q geometry check: steps 0 / 4 / 8 (0 s / 1 s / 2 s). White = exact outline (apex 800 behind centre, "
       "+-8 deg, r 720 .. 800+reach); crimson = in-game telegraph", fill=(255, 255, 255))
y = 40
for p in panels:
    W.paste(p, (0, y))
    y += p.height + 6
W.save(out + "/qg_geometry.png")
print("geometry sheet:", out + "/qg_geometry.png")
