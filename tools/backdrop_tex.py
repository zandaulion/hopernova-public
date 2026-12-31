"""Turn a generated space painting into a tiling backdrop for Hopernova.

usage: python3 backdrop_tex.py <raw.png> <out.jpg> [saturation]

- makes it 2:1 (1536x768); the game repeats it every 490 x 245 world units,
  which divides the 980 x 980 universe exactly, so wrapping round it never shows a jump
- blends the opposite edges in both directions so the repeat has no seam
- lifts the saturation a little (default 1.25): the generator tends toward grey
"""
import sys
from PIL import Image, ImageChops, ImageEnhance

src, out = sys.argv[1], sys.argv[2]
sat = float(sys.argv[3]) if len(sys.argv) > 3 else 1.25
W, H = 1536, 768
im = Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS)


def edge_mask(w, h, band_frac, horizontal):
    m = Image.new("L", (w, h), 0)
    px = m.load()
    n = w if horizontal else h
    band = int(n * band_frac)
    for i in range(n):
        d = min(i, n - 1 - i)
        v = 0 if d >= band else int(255 * (1 - d / band) ** 1.5)
        if v == 0:
            continue
        if horizontal:
            for y in range(h):
                px[i, y] = v
        else:
            for x in range(w):
                px[x, i] = v
    return m


# A copy shifted by half the size has its seams in the middle and clean edges; crossfade
# the original into it near each pair of edges.
im = Image.composite(ImageChops.offset(im, W // 2, 0), im, edge_mask(W, H, 0.3, True))
im = Image.composite(ImageChops.offset(im, 0, H // 2), im, edge_mask(W, H, 0.3, False))
im = ImageEnhance.Color(im).enhance(sat)
im.save(out, quality=90)
print("wrote", out)
