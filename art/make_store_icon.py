# Usage: python3 art/make_store_icon.py <out_dir>
# Connect IQ Store icons: the tilted pizza slice with a little clock badge on a warm
# background (the store asks for 500x500 sRGB, no black or transparent background, ~10 px
# padding), plus the optional 128x128 on-device store icon.
import math, os, sys
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = sys.argv[1] if len(sys.argv) > 1 else '.'
BG = (255, 236, 214)
OUTLINE = (60, 30, 10)
S = 4  # supersampling
N = 500 * S

slice_ = Image.open(f'{ROOT}/art/pizza_orig.png').convert('RGBA')
slice_ = slice_.rotate(25, expand=True, resample=Image.BICUBIC)
slice_ = slice_.crop(slice_.getbbox())

# Dark outline around the slice.
pad = 14 * S // 2
src = Image.new('RGBA', (slice_.width + 4 * pad, slice_.height + 4 * pad), (0, 0, 0, 0))
src.paste(slice_, (2 * pad, 2 * pad))
a = src.split()[3].point(lambda v: 255 if v > 40 else 0).filter(ImageFilter.MaxFilter(15))
ol = Image.new('RGBA', src.size, OUTLINE + (0,))
ol.putalpha(a)
ol.alpha_composite(src)
rgb = ImageEnhance.Color(ol.convert('RGB')).enhance(1.2)
ol = Image.merge('RGBA', (*rgb.split(), ol.split()[3]))

icon = Image.new('RGBA', (N, N), BG + (255,))
box = int(N * 0.80)
s = box / max(ol.width, ol.height)
ol = ol.resize((round(ol.width * s), round(ol.height * s)), Image.LANCZOS)
icon.alpha_composite(ol, ((N - ol.width) // 2 - int(N * 0.03), (N - ol.height) // 2 + int(N * 0.05)))

# Clock badge at the top right, showing 10:08.
d = ImageDraw.Draw(icon)
cx, cy, r = int(N * 0.76), int(N * 0.24), int(N * 0.19)
d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=OUTLINE)
ri = r - 7 * S
d.ellipse((cx - ri, cy - ri, cx + ri, cy + ri), fill=(255, 255, 255))
for k in range(12):
    t = math.radians(k * 30)
    r0, r1 = ri * (0.78 if k % 3 else 0.68), ri * 0.92
    d.line((cx + r0 * math.sin(t), cy - r0 * math.cos(t), cx + r1 * math.sin(t), cy - r1 * math.cos(t)),
           fill=OUTLINE, width=3 * S if k % 3 else 5 * S)
for ang, length, width, col in [(-56, 0.50, 9 * S, OUTLINE), (48, 0.74, 6 * S, (200, 60, 30))]:
    t = math.radians(ang)
    d.line((cx, cy, cx + ri * length * math.sin(t), cy - ri * length * math.cos(t)), fill=col, width=width)
d.ellipse((cx - 8 * S, cy - 8 * S, cx + 8 * S, cy + 8 * S), fill=OUTLINE)

icon = icon.convert('RGB')
icon.resize((500, 500), Image.LANCZOS).save(f'{out}/store-icon-500.png', optimize=True)
icon.resize((128, 128), Image.LANCZOS).save(f'{out}/store-icon-128.png', optimize=True)
print('store-icon-500.png, store-icon-128.png')
