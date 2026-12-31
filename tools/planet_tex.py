"""Turn a generated planet-surface image into a sphere texture for Hopernova.

usage: python3 planet_tex.py <raw.png> <out-base>   (writes <out-base>.jpg and <out-base>_glow.jpg)

- resizes to 1024x512 (2:1, the equirectangular shape a SphereMesh's UVs expect)
- blends the left and right edges so the wrap has no seam
- softens the top and bottom rows toward the image's average colour, which hides the
  pinching at the poles
- writes a glow map: only the brightest, most saturated pixels (cracks, lava, veins)
"""
import sys
from PIL import Image, ImageChops, ImageFilter, ImageStat

src, out = sys.argv[1], sys.argv[2]
W, H = 1024, 512
im = Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS)

# Seam: the image shifted by half its width has its seam in the middle and clean edges.
# Crossfade the original into the shifted copy near the edges only.
shifted = ImageChops.offset(im, W // 2, 0)
band = int(W * 0.18)
mask = Image.new("L", (W, H), 0)
px = mask.load()
for x in range(W):
    d = min(x, W - 1 - x)
    v = 0 if d >= band else int(255 * (1 - d / band) ** 1.5)
    for y in range(H):
        px[x, y] = v
im = Image.composite(shifted, im, mask)

# Poles: fade toward the average colour over the top and bottom 12%.
avg = tuple(int(c) for c in ImageStat.Stat(im).mean)
flat = Image.new("RGB", (W, H), avg)
pm = Image.new("L", (W, H), 0)
pp = pm.load()
edge = int(H * 0.12)
for y in range(H):
    d = min(y, H - 1 - y)
    v = 0 if d >= edge else int(220 * (1 - d / edge) ** 2)
    for x in range(W):
        pp[x, y] = v
im = Image.composite(flat, im, pm)
im.save(out + ".jpg", quality=88)

# Glow: value x saturation, keep only the top end.
hsv = im.convert("HSV")
_, s, v = hsv.split()
sv = ImageChops.multiply(s, v)
glow_mask = sv.point(lambda p: 0 if p < 120 else min(255, (p - 120) * 3))
glow_mask = glow_mask.filter(ImageFilter.GaussianBlur(1.2))
glow = Image.composite(im, Image.new("RGB", (W, H), 0), glow_mask)
glow.save(out + "_glow.jpg", quality=88)
print("wrote", out + ".jpg", out + "_glow.jpg")
