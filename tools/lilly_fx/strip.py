# strip.py <frames_dir> <out.png> <x> <y> <w> <h> <scale> f1 f2 ...   (crops of full-res movie frames side by side, nearest scaling)
import sys
from PIL import Image, ImageDraw
d, out, x, y, w, h, sc = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:7]), float(sys.argv[7])
fs = [int(a) for a in sys.argv[8:]]
tiles = []
for f in fs:
    im = Image.open(f"{d}/f{f:08d}.png").convert("RGB").crop((x, y, x + w, y + h))
    im = im.resize((int(w * sc), int(h * sc)), Image.NEAREST)
    ImageDraw.Draw(im).text((4, 2), str(f), fill=(255, 255, 0))
    tiles.append(im)
cols = min(len(tiles), int(sys.argv[-1]) if False else 4)
cols = min(len(tiles), 3 if w * sc > 500 else 4)
rows = (len(tiles) + cols - 1) // cols
W, H = tiles[0].size
sheet = Image.new("RGB", (cols * W + (cols - 1) * 4, rows * H + (rows - 1) * 4))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % cols) * (W + 4), (i // cols) * (H + 4)))
sheet.save(out)
