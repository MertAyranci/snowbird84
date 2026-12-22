#!/usr/bin/env python3
"""Builds all sprites and backgrounds from code. Run: python3 tools/make_art.py  (needs Pillow)"""
from art_core import *
from art_items import PARTS, crop, sapling
import art_bg

def sheet(rows, width):
    """Packs canvases left to right; returns the image and each rectangle in pixels."""
    x = y = h = 0; put = []
    for name, im in rows:
        if x + im.width > width: x = 0; y += h + 2; h = 0
        put.append((name, im, x, y)); x += im.width + 2; h = max(h, im.height)
    out = Image.new('RGBA', (width, y + h)); rect = {}
    for name, im, a, b in put: out.paste(im, (a, b)); rect[str(name)] = [a, b, im.width, im.height]
    return out, rect

os.makedirs(OUT, exist_ok=True)
for i, c in OB.items():  # inventory icons for larger things
    s = min(1, 30 / c.w, 30 / c.h); im = c.im.resize((int(c.im.width * s), int(c.im.height * s)), Image.LANCZOS); t = Cv(); t.im.alpha_composite(im, ((t.im.width - im.width) // 2, t.im.height - im.height)); T[i] = t
missing = [i for i in ITEMS if i not in T and i not in (141, 142)]
if missing: sys.exit('no drawing for items %s' % missing)
S = 64; atlas = Image.new('RGBA', (16 * S, 19 * S))
for i, c in T.items(): atlas.paste(c.out(), (i % 16 * S, i // 16 * S))
atlas.save(OUT + '/items.png')
im, r1 = sheet([(i, c.out()) for i, c in OB.items()], 1024); im.save(OUT + '/objects.png')
im, r2 = sheet([(n, c.out()) for n, c in PARTS.items()], 1024); im.save(OUT + '/parts.png')
json.dump({'objects': r1, 'parts': r2}, open(OUT + '/rects.json', 'w'))
im = Image.new('RGBA', (4 * S, 6 * S))
for k in range(5):  # one row per plant, saplings in row 4
    for st in range(4): im.paste(crop(k, st).out(), (st * S, (5 if k == 4 else k) * S))
for k in range(4):
    im.paste(sapling(k).out(), (k * S, 4 * S))
im.save(OUT + '/crops.png')
edge = Image.new('RGBA', (16 * S, S)); d = ImageDraw.Draw(edge); ink = (38, 22, 56, 150)
for m in range(16):  # bit 1 up, 2 right, 4 down, 8 left: draw a line where the neighbour is open
    x = m * S
    if m & 1: d.rectangle([x, 0, x + 63, 2], fill=ink)
    if m & 2: d.rectangle([x + 61, 0, x + 63, 63], fill=ink)
    if m & 4: d.rectangle([x, 61, x + 63, 63], fill=ink)
    if m & 8: d.rectangle([x, 0, x + 2, 63], fill=ink)
edge.save(OUT + '/edges.png')
cr = Image.new('RGBA', (4 * S, S)); d = ImageDraw.Draw(cr); random.seed(3)
for k in range(4):
    for _ in range(3 + k * 3):
        x, y = random.uniform(20, 44), random.uniform(20, 44); a = random.uniform(0, 6.28); pts = [(k * S + x, y)]
        for _ in range(3): x += math.cos(a) * 9; y += math.sin(a) * 9; a += random.uniform(-.7, .7); pts.append((k * S + min(62, max(1, x)), min(62, max(1, y))))
        d.line(pts, fill=(30, 16, 44, 190), width=3)
cr.save(OUT + '/cracks.png')
g = Image.new('L', (128, 128)); px = g.load()
for a in range(128):
    for b in range(128): q = max(0, 1 - math.hypot(a - 63.5, b - 63.5) / 63.5); px[a, b] = int(255 * q * q)
w = Image.new('RGBA', (128, 128), (255, 255, 255, 0)); w.putalpha(g); w.save(OUT + '/glow.png')
art_bg.build(os.path.join(ROOT, 'client/assets/bg'))
print('art done:', len(T), 'tiles,', len(OB), 'objects,', len(PARTS), 'parts')
