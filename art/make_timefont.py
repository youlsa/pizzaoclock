# Usage: python3 art/make_timefont.py
# The big time, about 15% taller than the largest system number font that fits (1.0.2), on
# every watch. Reads art/time_measure.txt: per device, the height in pixels of the digits that
# 1.0.2 drew (measured in the simulator), and whether it has scalable system fonts.
#   - watches with scalable fonts get the same typeface as their own number fonts, scaled:
#     resources-time/v-<face>-<size>/strings/time.xml holds the face and size;
#   - the others get a bitmap font with only 0-9 and ':', from Roboto Condensed Bold
#     (art/fonts, SIL Open Font License): resources-time/b-<height>[m]/fonts, 'm' = 1-bit.
# Writes art/time_fonts.json (device -> folder, kind); art/make_icons.py adds the folder to
# each device's resourcePath and picks the (:vecfont) or (:bmfont) code.
import json, os, re, shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEVICES = os.path.expanduser('~/.Garmin/ConnectIQ/Devices')
SDK_FONTS = os.path.expanduser('~/.Garmin/ConnectIQ/Fonts')   # only to measure system faces
GROW = 1.15
CHARS = '0123456789:'
OUT = f'{ROOT}/resources-time'

def device_fonts(d):
    s = json.load(open(f'{DEVICES}/{d}/simulator.json'))
    return [f for f in s['fonts'] if f['fontSet'] == 'ww'][0]['fonts']

def face_for(d):
    """The scalable system face that matches the device's own number fonts, or None."""
    fonts = device_fonts(d)
    ttf = {f['filename'].lower(): f['name'] for f in fonts if f.get('type') == 'system_ttf'}
    if not ttf:
        return None, None
    native = [f['filename'] for f in fonts if f['name'] == 'numberThaiHot'][0].lower()
    for key, prefs in (('roboto', ['RobotoRegular', 'RobotoCondensedBold']),
                       ('yantramanav', ['YantramanavRegular', 'RobotoCondensedBold']),
                       ('semibold', ['BionicSemiBold', 'BionicSemibold', 'BionicBold']),
                       ('medium', ['BionicMedium', 'BionicBold'])):
        if key in native:
            break
    else:
        prefs = ['BionicBold', 'BionicSemiBold', 'BionicMedium', 'RobotoCondensedBold']
    names = {v: k for k, v in ttf.items()}
    for p in prefs:
        if p in names:
            return p, names[p]
    return None, None

def ttf_path(filename):
    for f in os.listdir(SDK_FONTS):
        if f.lower() == filename + '.ttf':
            return f'{SDK_FONTS}/{f}'
    raise SystemExit(f'no ttf for {filename}')

def digit_ratio(path, bold=False, line=False):
    """Digit height / font size, and width of '20:48' / font size. With line, the size is the
    line height (ascent + descent), as Graphics.getVectorFont takes it, not the em."""
    f = ImageFont.truetype(path, 1000)
    if bold:
        f.set_variation_by_axes([700])
    b = f.getbbox('0123456789')
    size = sum(f.getmetrics()) if line else 1000.0
    return (b[3] - b[1]) / size, f.getlength('20:48') / size

RC = f'{ROOT}/art/fonts/RobotoCondensed-wght.ttf'

def bitmap_font(height, mono, folder):
    """A BMFont with CHARS whose digits are 'height' px tall, white on transparent."""
    r, _ = digit_ratio(RC, True)
    size = height / r
    f = ImageFont.truetype(RC, round(size))
    f.set_variation_by_axes([700])
    top = f.getbbox('0123456789')[1]
    bot = f.getbbox('0123456789')[3]
    pad = max(1, height // 20)
    lh = bot - top + 2 * pad
    glyphs = []
    for c in CHARS:
        l, t, rr, b = f.getbbox(c)
        w = rr - l
        im = Image.new('L', (w + 2, lh), 0)
        d = ImageDraw.Draw(im)
        if mono:
            d.fontmode = '1'
        d.text((1 - l, pad - top), c, font=f, fill=255)
        glyphs.append((c, im, l - 1, round(f.getlength(c))))
    W = sum(g[1].width + 1 for g in glyphs)
    sheet = Image.new('RGBA', (W, lh), (255, 255, 255, 0))
    x = 0
    lines = []
    for c, im, xo, adv in glyphs:
        a = im if not mono else im.point(lambda v: 255 if v >= 128 else 0)
        sheet.paste(Image.new('RGBA', im.size, (255, 255, 255, 255)), (x, 0), a)
        lines.append(f'char id={ord(c)} x={x} y=0 width={im.width} height={lh} '
                     f'xoffset={xo} yoffset=0 xadvance={adv} page=0 chnl=15')
        x += im.width + 1
    os.makedirs(f'{folder}/fonts', exist_ok=True)
    sheet.save(f'{folder}/fonts/time.png', optimize=True)
    with open(f'{folder}/fonts/time.fnt', 'w') as o:
        o.write(f'info face="Roboto Condensed Bold" size={round(size)} bold=1 italic=0 charset="" '
                f'unicode=1 stretchH=100 smooth={0 if mono else 1} aa=1 padding=0,0,0,0 spacing=1,1\n'
                f'common lineHeight={lh} base={lh - pad} scaleW={W} scaleH={lh} pages=1 packed=0\n'
                f'page id=0 file="time.png"\nchars count={len(CHARS)}\n' + '\n'.join(lines) + '\n')
    with open(f'{folder}/fonts/fonts.xml', 'w') as o:
        o.write('<!-- Big time digits, made by art/make_timefont.py (Roboto Condensed Bold, OFL) -->\n'
                f'<fonts>\n    <font id="Time" filename="time.fnt" antialias="{"false" if mono else "true"}" />\n</fonts>\n')

def vector_strings(face, size, folder):
    os.makedirs(f'{folder}/strings', exist_ok=True)
    with open(f'{folder}/strings/time.xml', 'w') as o:
        o.write('<!-- Scalable system font for the big time, made by art/make_timefont.py -->\n'
                f'<strings>\n    <string id="TimeFace">{face}</string>\n'
                f'    <string id="TimeSize">{size}</string>\n</strings>\n')

meas = {}
for line in open(f'{ROOT}/art/time_measure.txt'):
    p = line.split()
    if p and not p[0].startswith('#'):
        meas[p[0]] = dict(w=int(p[1]), h=int(p[2]), sub=p[3] == '1', digit=float(p[4]))

if os.path.isdir(OUT):
    shutil.rmtree(OUT)
table = {}
rc_r, rc_w = digit_ratio(RC, True)
for d, m in sorted(meas.items()):
    mono = json.load(open(f'{DEVICES}/{d}/compiler.json')).get('bitsPerPixel') == 1
    target = m['digit'] * GROW
    maxw = m['w'] * (0.90 if m['sub'] else 0.74)
    face, fname = face_for(d)
    if face:
        r, wr = digit_ratio(ttf_path(fname), line=True)
        size = min(target / r, maxw / wr)
        key = f'v-{face}-{round(size)}'
        if not os.path.isdir(f'{OUT}/{key}'):
            vector_strings(face, round(size), f'{OUT}/{key}')
        table[d] = {'folder': f'resources-time/{key}', 'kind': 'vecfont'}
    else:
        height = round(min(target, maxw / rc_w * rc_r))
        key = f'b-{height}' + ('m' if mono else '')
        if not os.path.isdir(f'{OUT}/{key}'):
            bitmap_font(height, mono, f'{OUT}/{key}')
        table[d] = {'folder': f'resources-time/{key}', 'kind': 'bmfont'}
json.dump(table, open(f'{ROOT}/art/time_fonts.json', 'w'), indent=1, sort_keys=True)
print(f'{len(table)} devices, {len(set(t["folder"] for t in table.values()))} folders')
