"""Contact sheet of captured frames: sheet.py <frames_dir> <out.png> <first> <last> <count> [cx cy w h]"""
import sys
from PIL import Image
d, out, f0, f1, n = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
box = tuple(int(v) for v in sys.argv[6:10]) if len(sys.argv) >= 10 else None
fs = [f0 + round(i * (f1 - f0) / max(n - 1, 1)) for i in range(n)]
ims = []
for f in fs:
    im = Image.open("%s/f%08d.png" % (d, f)).convert("RGB")
    if box:
        cx, cy, w, h = box
        im = im.crop((cx - w // 2, cy - h // 2, cx + w // 2, cy + h // 2))
    ims.append((f, im))
W, H = ims[0][1].size
cols = 3 if n > 4 else 2
rows = (n + cols - 1) // cols
sheet = Image.new("RGB", (W * cols, H * rows))
from PIL import ImageDraw
for i, (f, im) in enumerate(ims):
    ImageDraw.Draw(im).text((6, 4), "f%d" % f, fill=(255, 255, 0))
    sheet.paste(im, ((i % cols) * W, (i // cols) * H))
sheet.save(out)
