"""Packs the model thread's helicopter renders into the two textures the VFX use.
  python3 pack_heli.py <model/heli dir> <characters/margulon/fx dir>
heli_dirs.webp: 4x4 atlas of heli_d00..15 (row 0 = nose screen-right, then clockwise), cells CELL px, origin = cell centre
               (the rotor axis). heli_rotor.webp: 6x1 strip of the pre-squashed rotor disc frames."""
import sys
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
CELL = 320
atlas = Image.new("RGBA", (CELL * 4, CELL * 4), (0, 0, 0, 0))
for i in range(16):
    im = Image.open("%s/heli_d%02d.png" % (src, i)).convert("RGBA").resize((CELL, CELL), Image.LANCZOS)
    atlas.paste(im, ((i % 4) * CELL, (i // 4) * CELL))
atlas.save(dst + "/heli_dirs.webp", quality=92, method=6)
r0 = Image.open(src + "/heli_rotor_disc_f00.png")
rw, rh = CELL, round(CELL * r0.height / r0.width)
strip = Image.new("RGBA", (rw * 6, rh), (0, 0, 0, 0))
for i in range(6):
    im = Image.open("%s/heli_rotor_disc_f%02d.png" % (src, i)).convert("RGBA").resize((rw, rh), Image.LANCZOS)
    strip.paste(im, (i * rw, 0))
strip.save(dst + "/heli_rotor.webp", quality=92, method=6)
print("ok", atlas.size, strip.size)
