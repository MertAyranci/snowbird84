"""Background layers. Each repeats sideways. Lit windows are a separate layer that fades in at night."""
import math, os, random
from PIL import Image, ImageDraw, ImageFilter
W, H = 2048, 640

def save(im, d, n): im.save(os.path.join(d, n + '.png'))
def wrap(f, x, w): f(x); (f(x - W) if x + w > W else None)

def skyline(d, name, seed, base, body, edge, lo, hi, wmin, wmax, deco):
    random.seed(seed); im = Image.new('RGBA', (W, H)); li = Image.new('RGBA', (W, H)); a, b = ImageDraw.Draw(im), ImageDraw.Draw(li); x = 0
    while x < W - 20:
        w = min(random.randint(wmin, wmax), W - x); h = random.randint(lo, hi); top = base - h; kind = random.randint(0, 3)
        col = tuple(min(255, v + random.randint(-10, 10)) for v in body) + (255,)
        a.rectangle([x, top, x + w, H], fill=col); a.rectangle([x, top, x + 5, H], fill=edge + (255,))
        if kind == 0: [a.rectangle([x + k * 9, top - 10 * k, x + w - k * 9, top - 10 * (k - 1)], fill=col) for k in range(1, 4)]; a.rectangle([x + w // 2 - 2, top - 80, x + w // 2 + 2, top - 28], fill=col); b.ellipse([x + w // 2 - 4, top - 86, x + w // 2 + 4, top - 78], fill=(255, 80, 90, 255))
        if kind == 1: a.pieslice([x, top - w // 2, x + w, top + w // 2], 180, 360, fill=col)
        if kind == 2 and deco:
            c = random.choice([(255, 63, 164), (46, 230, 255), (255, 158, 63)]); [b.rectangle([x + 4, top + 8 + k * 9, x + w - 4, top + 11 + k * 9], fill=c + (255,)) for k in range(2)]; a.rectangle([x + w // 2 - 6, top - 46, x + w // 2 + 6, top], fill=col); b.rectangle([x + w // 2 - 2, top - 42, x + w // 2 + 2, top - 2], fill=c + (255,))
        for wy in range(top + 30, base + 60, 16):
            for wx in range(x + 11, x + w - 12, 14):
                a.rectangle([wx, wy, wx + 7, wy + 8], fill=tuple(min(255, v + 16) for v in col[:3]) + (255,))
                if random.random() < .42: b.rectangle([wx, wy, wx + 7, wy + 8], fill=random.choice([(255, 217, 138), (255, 190, 110), (170, 235, 255), (255, 170, 210)]) + (235,))
        x += w + random.choice([0, 0, 6, 18])
    save(im, d, name); g = li.filter(ImageFilter.GaussianBlur(7)); g.alpha_composite(li); save(g, d, name + '_lit')

def palm(dr, x, y, h, r, col, lean):
    tx, ty = x + lean, y - h; dr.line([(x, y), (x + lean * .4, y - h * .5), (tx, ty)], fill=col, width=max(3, r // 10))
    for k in range(9):
        t = math.pi * (1.14 - 1.28 * k / 8); p = [(tx + math.cos(t) * r * q / 7 * 1.1, ty - math.sin(t) * r * q / 7 + .8 * r * (q / 7) ** 2) for q in range(8)]
        for q in range(1, 8): (x0, y0), (x1, y1) = p[q - 1], p[q]; L = r * .3 * (1 - (q / 8) ** 2) + 1; dr.polygon([(x0, y0), (x1, y1), (x1, y1 + L), (x0, y0 + L)], fill=col)

def build(d):
    os.makedirs(d, exist_ok=True)
    skyline(d, 'city_far', 1, 520, (128, 106, 170), (150, 126, 190), 90, 330, 60, 130, False)
    skyline(d, 'city_near', 2, 560, (82, 62, 128), (104, 80, 152), 60, 200, 90, 190, True)
    for name, seed, col, n in (('palms', 4, (58, 38, 92, 255), 13), ('palms_front', 9, (40, 26, 68, 255), 7)):
        random.seed(seed); im = Image.new('RGBA', (W, H)); dr = ImageDraw.Draw(im)
        for k in range(n): h = random.randint(170, 330); r = random.randint(70, 105); lean = random.randint(-40, 40); wrap(lambda x: palm(dr, x, H, h, r, col, lean), 130 + k * (W - 260) // n + random.randint(-40, 40), 0)
        x = 0
        while x < W: r = random.randint(24, 54); [dr.ellipse([q - r, H - r * .8, q + r, H + r], fill=col) for q in (x, x - W, x + W)]; x += int(r * 1.1)
        save(im, d, name)
    random.seed(12); im = Image.new('RGBA', (W, H)); dr = ImageDraw.Draw(im)  # swamp
    for col, n, lo, hi in (((104, 128, 142, 255), 34, 260, 420), ((62, 92, 104, 255), 22, 200, 380)):
        for k in range(n):
            x = k * W // n + random.randint(-20, 20); h = random.randint(lo, hi); w = random.randint(7, 15); y = H - h
            for q in (x, x - W, x + W):
                dr.polygon([(q - w * 1.9, H), (q - w * .5, y), (q + w * .5, y), (q + w * 1.9, H)], fill=col)
                rs = random.Random(k); [dr.ellipse([q + a - s, y + b - s * .55, q + a + s, y + b + s * .55], fill=col) for a, b, s in [(rs.randint(-60, 60), rs.randint(-46, 44), rs.randint(24, 54)) for _ in range(9)]]; [dr.line([(q + a, y + 10), (q + a + 2, y + 10 + L)], fill=col, width=3) for a, L in [(rs.randint(-60, 60), rs.randint(40, 100)) for _ in range(8)]]
    save(im, d, 'swamp')
    random.seed(7); im = Image.new('RGBA', (W, 420)); dr = ImageDraw.Draw(im)  # clouds
    for k in range(11):
        cx = 90 + k * 176; cy = random.randint(60, 330); s = random.uniform(.6, 1.3)
        for _ in range(9): r = random.uniform(16, 40) * s; ox = random.uniform(-80, 80) * s; [dr.ellipse([q + ox - r * 1.5, cy - r * .7, q + ox + r * 1.5, cy + r * .5], fill=(255, 255, 255, 255)) for q in (cx, cx - W, cx + W)]
        [dr.rectangle([q - 130 * s, cy + 13 * s, q + 130 * s, cy + 60 * s], fill=(0, 0, 0, 0)) for q in (cx, cx - W, cx + W)]
    save(im.filter(ImageFilter.GaussianBlur(1.4)), d, 'clouds')
    im = Image.new('RGBA', (W, H)); dr = ImageDraw.Draw(im); random.seed(21)  # keys: islands and sails
    for x, w in ((120, 380), (760, 300), (1330, 460)): dr.ellipse([x, 560, x + w, 700], fill=(92, 128, 150, 255)); [palm(dr, x + w * q, 580, random.randint(60, 120), 38, (72, 104, 132, 255), 12) for q in (.25, .5, .72)]
    for x in (600, 1180, 1900): dr.polygon([(x, 590), (x, 500), (x + 46, 588)], fill=(255, 246, 234, 255)); dr.polygon([(x - 5, 590), (x - 5, 516), (x - 34, 588)], fill=(255, 190, 200, 255)); dr.polygon([(x - 40, 594), (x + 52, 594), (x + 38, 610), (x - 28, 610)], fill=(90, 60, 110, 255))
    save(im, d, 'keys')
    im = Image.new('RGBA', (512, 512), (27, 14, 52, 255)); dr = ImageDraw.Draw(im)  # club wall
    for k in range(0, 512, 64): dr.line([(k, 0), (k, 511)], fill=(60, 30, 104, 255), width=2); dr.line([(0, k), (511, k)], fill=(60, 30, 104, 255), width=2)
    save(im, d, 'club')
