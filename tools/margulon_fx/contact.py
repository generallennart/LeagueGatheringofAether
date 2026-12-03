import sys, os
from PIL import Image
d = sys.argv[1]; out = sys.argv[2]
names = sys.argv[3:]
ims = [Image.open(os.path.join(d, n)).convert("RGBA") for n in names]
W = max(i.width for i in ims); H = sum(i.height + 8 for i in ims)
bg = Image.new("RGBA", (W, H), (52, 84, 50, 255))
y = 0
for i in ims:
    bg.alpha_composite(i, (0, y)); y += i.height + 8
bg.convert("RGB").save(out)
