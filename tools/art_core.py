"""Drawing helpers, tiles and furniture. Run tools/make_art.py to build everything.

One tile is 32 units, drawn at 8x and reduced to 64 px. Items use their id as the atlas cell (16 per row).
Things larger than one tile go to objects.png with their rectangles in objects.json.
"""
import json, math, os, random, sys
from PIL import Image, ImageDraw, ImageFilter
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
OUT = os.path.join(ROOT, 'client/assets/sprites'); K = 8; PX = 2
ITEMS = {i['id']: i for i in json.load(open(os.path.join(ROOT, 'shared/content/items.json')))}

def rgb(c, a=255):
    if isinstance(c, tuple): return c if len(c) == 4 else c + (a,)
    c = c.lstrip('#'); return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), int(c[6:8], 16) if len(c) > 6 else a)
def mix(a, b, t): a, b = rgb(a), rgb(b); return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))
def dk(c, t=.35): return mix(c, '#1c1030', t)[:3] + (rgb(c)[3],)
def lt(c, t=.35): return mix(c, '#fffbe8', t)[:3] + (rgb(c)[3],)

class Cv:
    def __init__(s, w=32, h=32): s.w, s.h = w, h; s.im = Image.new('RGBA', (int(w * K), int(h * K))); s.d = ImageDraw.Draw(s.im)
    def _blend(s, f, c):
        c = rgb(c)
        if c[3] == 255: f(s.d, c); return
        o = Image.new('RGBA', s.im.size); f(ImageDraw.Draw(o), c); s.im.alpha_composite(o)
    def r(s, x, y, w, h, c, rad=0, ol=None, ow=1.2):
        if ol: s.r(x, y, w, h, ol, rad); x += ow; y += ow; w -= 2 * ow; h -= 2 * ow; rad = max(0, rad - ow)
        if w <= 0 or h <= 0: return
        b = [x * K, y * K, (x + w) * K - 1, (y + h) * K - 1]; s._blend(lambda d, q: d.rounded_rectangle(b, rad * K, fill=q) if rad else d.rectangle(b, fill=q), c)
    def e(s, x, y, rx, ry, c, ol=None, ow=1.2):
        if ol: s.e(x, y, rx, ry, ol); rx -= ow; ry -= ow
        s._blend(lambda d, q: d.ellipse([(x - rx) * K, (y - ry) * K, (x + rx) * K, (y + ry) * K], fill=q), c)
    def p(s, pts, c, ol=None, ow=1.2):
        q = [(a * K, b * K) for a, b in pts]; s._blend(lambda d, z: d.polygon(q, fill=z), c)
        if ol: s.l(pts + [pts[0], pts[1]], ol, ow)
    def l(s, pts, c, w=1): q = [(a * K, b * K) for a, b in pts]; s._blend(lambda d, z: d.line(q, fill=z, width=max(1, int(w * K)), joint='curve'), c); [s.e(a, b, w / 2, w / 2, c) for a, b in (pts[0], pts[-1]) if rgb(c)[3] == 255]
    def arc(s, x, y, rx, ry, a0, a1, c, w=1): s._blend(lambda d, z: d.arc([(x - rx) * K, (y - ry) * K, (x + rx) * K, (y + ry) * K], a0, a1, fill=z, width=int(w * K)), c)
    def glow(s, c, rad=1.6, k=1.0):
        a = s.im.getchannel('A').filter(ImageFilter.GaussianBlur(rad * K)).point(lambda v: min(255, int(v * k))); g = Image.new('RGBA', s.im.size, rgb(c)[:3] + (0,)); g.putalpha(a); g.alpha_composite(s.im); s.im = g; s.d = ImageDraw.Draw(g)
    def out(s): return s.im.resize((int(s.w * PX), int(s.h * PX)), Image.LANCZOS)
    def paste(s, o, x=0, y=0): s.im.alpha_composite(o.im, (int(x * K), int(y * K)))

T = {}   # one-tile drawings
OB = {}  # larger objects: id -> (canvas, tiles wide, tiles high)
def tile(*ids):
    def g(f):
        for i in ids: random.seed(i); c = Cv(); f(c, i); T[i] = c
        return f
    return g
def obj(i, w, h):
    def g(f): random.seed(i); c = Cv(w * 32, h * 32); f(c); OB[i] = c; return f
    return g
def speck(c, col, n, r=(.5, 1.3), y0=0):
    for _ in range(n): c.e(random.uniform(1, 31), random.uniform(y0 + 1, 31), random.uniform(*r), random.uniform(*r), col)
def bevel(c, base, a=.3): c.r(0, 0, 32, 32, base); c.r(0, 0, 32, 2, lt(base, a)); c.r(0, 0, 2, 32, lt(base, a * .6)); c.r(0, 29.5, 32, 2.5, dk(base, a)); c.r(30, 0, 2, 32, dk(base, a * .6))

# --- ground ---------------------------------------------------------------------------------
def soilbase(c, b): c.r(0, 0, 32, 32, b); speck(c, dk(b, .18), 9, (1, 2.4)); speck(c, lt(b, .16), 7, (.7, 1.7))
@tile(1)
def _(c, i): soilbase(c, '#3a3350'); [c.l([(random.uniform(0, 32), random.uniform(0, 32)), (random.uniform(0, 32), random.uniform(0, 32))], '#2a2440', 1) for _ in range(4)]
@tile(2)
def _(c, i): soilbase(c, '#a8683f')
@tile(3)
def _(c, i): soilbase(c, '#f4dba4'); c.arc(12, 20, 7, 3, 180, 340, '#e3c488', .8); c.arc(24, 10, 6, 2.5, 180, 340, '#e3c488', .8)
@tile(4)
def _(c, i):
    soilbase(c, '#a8683f'); c.r(0, 0, 32, 9, '#4fb35a'); [c.p([(x, 8), (x + 5, 8), (x + 2.5, 13 + (x * 7 % 4))], '#4fb35a') for x in range(0, 32, 4)]
    c.r(0, 0, 32, 3, '#8ade72'); [c.l([(x, 4), (x + 1, 7)], '#6cc963', .8) for x in range(3, 32, 6)]
@tile(5)
def _(c, i): soilbase(c, '#cfc4b0'); c.l([(4, 9), (12, 7), (17, 11)], '#b3a690', .9); c.l([(18, 24), (25, 21), (29, 24)], '#b3a690', .9); c.arc(10, 22, 3, 3, 20, 300, '#b3a690', .8)
@tile(6)
def _(c, i):
    soilbase(c, '#e08a82'); [c.e(x, y, 2.6, 2.6, '#c96d6d') or c.e(x, y, 1.2, 1.2, '#f5b3a4') for x, y in ((7, 8), (20, 6), (26, 17), (12, 20), (5, 27), (21, 27))]
@tile(7)
def _(c, i): soilbase(c, '#54432f'); c.l([(3, 12), (11, 15), (16, 12)], '#3e3122', 1); c.l([(18, 25), (27, 22)], '#6e7a3a', 1)
def ore(c, cols): T_base(c); [c.p([(x, y - 3), (x + 3, y - .5), (x + 1.6, y + 3), (x - 2, y + 2.6), (x - 3, y - .6)], cols[k % len(cols)], dk(cols[0], .5), .8) or c.e(x - .6, y - 1, .8, .6, '#ffffff') for k, (x, y) in enumerate(((9, 9), (22, 7), (16, 18), (7, 25), (25, 24)))]
def T_base(c): soilbase(c, '#bdb19c')
@tile(9)
def _(c, i): ore(c, ['#dfe6ee', '#b9c4d2'])
@tile(10)
def _(c, i): ore(c, ['#ffd23f', '#ffb020'])
@tile(11)
def _(c, i): ore(c, ['#2fe39a', '#18b878'])
@tile(12)
def _(c, i): T_base(c); c.r(5, 8, 22, 17, '#b88a4c', 2, '#5c3d1e'); c.l([(16, 9), (16, 24)], '#f3e6c4', 2); c.l([(6, 16.5), (26, 16.5)], '#f3e6c4', 2)
@tile(13)
def _(c, i): c.r(0, 0, 32, 32, (30, 190, 214, 165)); c.arc(8, 10, 7, 3, 180, 340, (190, 250, 255, 150), 1.2); c.arc(23, 22, 7, 3, 180, 340, (190, 250, 255, 120), 1.2)
# --- buildable blocks -----------------------------------------------------------------------
STUCCO = {20: '#ff9fb8', 21: '#6fd8cf', 22: '#ffe07a', 23: '#c3a4f0', 24: '#fdf4ea'}
@tile(*STUCCO)
def _(c, i): b = STUCCO[i]; bevel(c, b); speck(c, dk(b, .1), 10, (.4, .9)); speck(c, lt(b, .5), 8, (.4, .8)); c.r(0, 13, 32, 1.4, dk(b, .16)); c.r(0, 16, 32, 1.4, dk(b, .16))
@tile(25)
def _(c, i): c.r(0, 0, 32, 32, '#d9f6f7'); [c.r(x, y, 14, 14, '#a4e3e8', 2) or c.r(x + 2, y + 2, 10, 10, '#c9f3f4', 2) or c.l([(x + 3.5, y + 8), (x + 8, y + 3.5)], '#ffffff', 1.6) for x in (1, 17) for y in (1, 17)]
@tile(26)
def _(c, i): bevel(c, '#f2e2d6'); [c.p([(x, y), (x + 2.4, y + .8), (x + 1.4, y + 2.6)], random.choice(['#ff8fab', '#5fc9c0', '#e8b04a', '#8f7fb8'])) for x, y in [(random.uniform(2, 28), random.uniform(3, 27)) for _ in range(20)]]
@tile(27)
def _(c, i): bevel(c, '#a9adb8', .22); speck(c, '#989ca8', 9); c.e(4.5, 5, 1, 1, '#7d818f'); c.e(27.5, 5, 1, 1, '#7d818f'); c.e(4.5, 27, 1, 1, '#7d818f'); c.e(27.5, 27, 1, 1, '#7d818f')
@tile(28)
def _(c, i): [c.r(0, y, 32, 1.1, mix('#5b6b86', '#f6fbff', abs(math.sin(y / 32 * math.pi * 1.5 + .4)))) for y in range(32)]; c.r(0, 0, 32, 1.2, '#ffffff'); c.r(0, 30.6, 32, 1.4, '#47536b'); c.e(4, 5, 1.2, 1.2, '#47536b'); c.e(28, 5, 1.2, 1.2, '#47536b')
def bricks(c, b, m):
    c.r(0, 0, 32, 32, m)
    for r in range(4):
        for k in range(-1, 3): x = k * 16 + (r % 2) * 8; q = mix(b, dk(b), random.random() * .3); c.r(x + .7, r * 8 + .7, 14.6, 6.6, q, .8); c.r(x + .7, r * 8 + .7, 14.6, 1.3, lt(q, .25), .6)
@tile(29)
def _(c, i): bricks(c, '#c8553d', '#7d3527')
def planks(c, b):
    c.r(0, 0, 32, 32, dk(b, .5))
    for r in range(4): q = mix(b, dk(b), (r * 37 % 5) / 14); c.r(0, r * 8 + .5, 32, 7, q); c.r(0, r * 8 + .5, 32, 1.2, lt(q, .28)); c.l([(3 + r * 5, r * 8 + 4.5), (14 + r * 4, r * 8 + 4)], dk(q, .22), .7); c.e(2, r * 8 + 4, .7, .7, dk(q, .5)); c.e(30, r * 8 + 4, .7, .7, dk(q, .5))
@tile(30)
def _(c, i): planks(c, '#d9a562')
@tile(31, 32)
def _(c, i): b = '#ff3fa4' if i == 31 else '#2ee6ff'; c.r(0, 0, 32, 32, '#231542'); c.r(2, 2, 28, 28, dk(b, .55), 4); c.r(4, 4, 24, 24, b, 5); c.r(6.5, 6.5, 19, 19, '#231542', 3.5); c.r(5, 5, 22, 1.8, '#ffffff', 1); c.r(12, 12, 8, 8, b, 2); c.r(14, 14, 4, 4, '#ffffff', 1)
@tile(33)
def _(c, i): [c.r(x, y, 16, 16, '#fbf3ea' if (x + y) % 32 == 0 else '#2a2140') for x in (0, 16) for y in (0, 16)]; c.r(0, 0, 32, 1.4, '#ffffff'); c.r(0, 30.6, 32, 1.4, '#1a132c')
@tile(34)
def _(c, i): bevel(c, '#7a2e2a'); c.r(4, 4, 24, 24, '#5e2020', 1); c.r(6, 6, 20, 20, '#8f3b32', 1); [c.arc(16, 30, 14 - k * 3, 20 - k * 4, 200, 340, '#742a26', .7) for k in range(3)]
@tile(35)
def _(c, i): bevel(c, '#f4eff2', .2); [c.l([(x, 0), (x + 7, 12), (x + 4, 20), (x + 12, 32)], q, w) for x, q, w in ((2, '#d6c8d4', 1.2), (15, '#e3a9b8', .7), (22, '#cdbfd0', .9))]; c.r(0, 0, 32, 1.6, '#e8c25a'); c.r(0, 30.4, 32, 1.6, '#c99a34')
@tile(36)
def _(c, i): planks(c, '#b98d68'); c.r(0, 0, 32, 2, '#dcb48d')
@tile(37)
def _(c, i): c.r(0, 0, 32, 32, '#4a4860'); speck(c, '#5c5a74', 14, (.4, 1)); speck(c, '#3b3950', 12, (.4, 1)); c.r(0, 0, 32, 2.4, '#6b6984'); c.r(8, 5, 16, 2, '#ffd96b')
@tile(38)
def _(c, i): bevel(c, '#ffc93c', .5); c.r(5, 5, 22, 22, '#ffdb6e', 2, '#c98a16', 1); c.p([(8, 24), (20, 6), (24, 6), (12, 24)], '#fff1b8')
@tile(140)
def _(c, i): soilbase(c, '#7d4a2c'); [c.r(x, 0, 5, 5, '#925a37', 2) or c.r(x + 5, 1, 3, 5, '#5f3620', 1) for x in range(0, 32, 8)]
@tile(79)
def _(c, i): cols = ['#ff3fa4', '#2ee6ff', '#ffe14a', '#8a5cff']; c.r(0, 0, 32, 32, '#1d1438'); [c.r(x + 1, y + 1, 14, 14, cols[(k * 3 + n) % 4], 2) or c.r(x + 3, y + 3, 10, 5, lt(cols[(k * 3 + n) % 4], .55), 2) for k, x in enumerate((0, 16)) for n, y in enumerate((0, 16))]
# --- platforms ------------------------------------------------------------------------------
@tile(40)
def _(c, i): c.r(0, 0, 32, 8, '#6b4426'); c.r(0, .8, 32, 5.4, '#c98f55'); c.r(0, .8, 32, 1.6, '#e8b77d'); [c.r(x, 1, .9, 5.4, '#8e5d33') for x in (10, 21)]; c.r(3, 8, 3, 5, '#8e5d33'); c.r(26, 8, 3, 5, '#8e5d33')
@tile(41)
def _(c, i): c.r(0, 0, 32, 5, '#5b6b86', 1); c.r(0, .6, 32, 2, '#f1f8ff'); c.r(0, 2.8, 32, 1.4, '#a9b9cf'); [c.r(x, 5, 1.4, 8, '#8fa0b8') for x in (3, 11, 19, 27)]; c.r(0, 12, 32, 1.6, '#c8d6e6')
@tile(42)
def _(c, i): [c.r(x, 0, 8, 12, q) or c.e(x + 4, 12, 4, 3.4, q) for x, q in ((0, '#ff7f8f'), (8, '#fff6ea'), (16, '#ff7f8f'), (24, '#fff6ea'))]; c.r(0, 0, 32, 2, '#d85a70')
# --- walls ----------------------------------------------------------------------------------
WALL = {50: '#e58aa5', 51: '#58b9b4', 52: '#e8c566', 60: '#7f8394', 64: '#7a4b32', 62: '#8c8272'}
@tile(*WALL)
def _(c, i):
    b = WALL[i]; c.r(0, 0, 32, 32, b)
    if i in (64, 62): speck(c, dk(b, .2), 9, (1, 2.6)); speck(c, lt(b, .1), 5)
    elif i == 60: c.r(0, 0, 32, 1, dk(b, .2)); c.r(0, 0, 1, 32, dk(b, .2)); speck(c, dk(b, .1), 6)
    else: c.r(0, 0, 32, 32, lt(b, .08)); [c.r(x, 0, 2, 32, b) for x in (0, 8, 16, 24)]; c.r(0, 27, 32, 1.2, dk(b, .15))
@tile(53)
def _(c, i): c.r(0, 0, 32, 32, '#d98aa0'); c.r(3, 2, 26, 28, '#fff6ea', 2, '#8a5670'); c.r(6, 5, 20, 22, '#8fe0ec', 1); c.p([(6, 27), (6, 17), (18, 5), (26, 5)], '#bdf1f5'); c.r(15.2, 5, 1.8, 22, '#fff6ea'); c.r(6, 15, 20, 1.6, '#fff6ea')
@tile(54)
def _(c, i): c.r(0, 0, 32, 32, '#d9e3ea'); c.r(0, 0, 32, 1, '#b9c6d1'); c.e(16, 16, 12.5, 12.5, '#e8b84a', '#6e5222'); c.e(16, 16, 9, 9, '#45a9c9', '#6e5222', .8); c.arc(16, 16, 6.5, 6.5, 190, 260, '#dffaff', 1.6); [c.e(16 + 10.8 * math.cos(a), 16 + 10.8 * math.sin(a), .8, .8, '#7d5e24') for a in (0, 1.57, 3.14, 4.71)]
@tile(55)
def _(c, i): c.r(0, 0, 32, 32, '#9c6239'); [c.r(x, 0, 1, 32, '#74452a') or c.r(x + 1, 0, 1, 32, '#b87a4c') for x in (0, 8, 16, 24)]; c.r(0, 14, 32, 1, '#835030')
@tile(56)
def _(c, i):
    c.r(0, 0, 32, 32, '#f7efd9')
    for x, y, a in ((8, 10, .6), (24, 8, 2.4), (15, 24, 1.2), (30, 26, 2.2), (0, 28, .4)):
        q = random.choice(['#2f9e6e', '#3fb87c']); dx, dy = math.cos(a) * 9, math.sin(a) * 9; nx, ny = -dy * .42, dx * .42; c.p([(x - dx, y - dy), (x + nx, y + ny), (x + dx, y + dy), (x - nx, y - ny)], q); c.l([(x - dx, y - dy), (x + dx, y + dy)], '#c9efb4', .8)
@tile(57)
def _(c, i): c.r(0, 0, 32, 32, '#1b1140'); [c.r(0, y, 32, 1, '#a63fd8') or c.r(y, 0, 1, 32, '#5b3fd8') for y in (0, 16)]; c.r(0, 0, 32, .5, '#ff8af0')
@tile(58)
def _(c, i): [c.r(0, y, 32, 1.1, mix('#ff6f91', '#ffd36e', y / 32)) for y in range(32)]; c.e(16, 19, 9, 9, '#fff0a8'); [c.r(6, y, 20, 1, '#ff9f7a') for y in (18, 21, 24)]; c.r(0, 26, 32, 6, '#2b7f9e'); c.r(9, 27.5, 14, 1, '#ffd36e'); c.l([(26, 32), (25, 14)], '#3a1c4a', 1.4); [c.arc(25 + s * 4, 16, 5, 4, 180, 360, '#3a1c4a', 1.6) for s in (-1, 1)]
@tile(59)
def _(c, i): bricks(c, '#8f4236', '#5d2a26')
@tile(61)
def _(c, i): [c.l([(x, 0), (x + 32, 32)], '#aeb9c9', .9) or c.l([(x + 32, 0), (x, 32)], '#8d99ab', .9) for x in range(-32, 33, 8)]; c.r(0, 0, 32, 1.6, '#c8d2de')
@tile(63)
def _(c, i): [c.r(x + .4, y + .4, 7.2, 7.2, mix('#8fa4d8', '#f6f2ff', random.random())) for x in range(0, 32, 8) for y in range(0, 32, 8)]
# --- one-tile furniture ---------------------------------------------------------------------
@tile(71)
def _(c, i): c.l([(15, 31), (15, 20)], '#7d5a4a', 1); c.l([(18, 31), (18, 20)], '#7d5a4a', 1); c.e(16.5, 17, 8, 5, '#ff7fae', '#a83266'); c.l([(10, 15), (7, 9), (10, 5)], '#a83266', 4); c.l([(10, 15), (7, 9), (10, 5)], '#ff7fae', 2.2); c.e(11, 5, 2.6, 2.4, '#ff7fae', '#a83266', .8); c.p([(5, 5), (9, 4), (9, 7)], '#2a1838'); c.e(19, 16.5, 4, 2.4, '#ff5a97')
def neon(c, col, f): f(c, col, 2.4); c.glow(col, 1.8, .9); f(c, '#fff4fb', .9)
def tube(pts): return lambda c, q, w: [c.l(p, q, w) for p in pts]
@tile(72)
def _(c, i): neon(c, '#ff3fa4', tube([[(20, 30), (20, 21)], [(16, 30), (17, 21)], [(10, 14), (13, 20), (21, 21), (27, 16), (20, 13), (14, 15), (9, 10), (10, 4), (15, 4), (14, 8)]]))
@tile(73)
def _(c, i): neon(c, '#ff9e3f', tube([[(16, 30), (15, 20), (17, 11)]])); neon(c, '#3fff9e', tube([[(17, 11), (10, 5), (4, 9)], [(17, 11), (11, 11), (7, 17)], [(17, 11), (22, 4), (28, 8)], [(17, 11), (23, 11), (27, 17)]]))
@tile(74)
def _(c, i): c.r(1, 8, 30, 16, '#231542', 3); neon(c, '#ff5a3f', tube([[(6, 12), (4, 14), (4, 18), (6, 20), (8, 18), (8, 14), (6, 12)], [(11, 20), (11, 12), (14, 13), (14, 15), (11, 16)], [(20, 12), (17, 12), (17, 20), (20, 20)], [(17, 16), (19, 16)], [(23, 20), (23, 12), (27, 20), (27, 12)]]))
@tile(75)
def _(c, i): neon(c, '#2ee6ff', tube([[(6, 6), (26, 6), (16, 18), (6, 6)], [(16, 18), (16, 28)], [(10, 28), (22, 28)]])); neon(c, '#3fff6e', tube([[(18, 11), (24, 2)]]))
@tile(76)
def _(c, i): c.arc(16, 12, 9, 6, 180, 360, '#6b7890', 2); c.r(1, 11, 30, 18, '#c3ccd9', 2.5, '#2a2440'); [c.e(x, 21, 5.6, 5.6, '#39324f', '#2a2440') or c.e(x, 21, 2.4, 2.4, '#8d99ab') for x in (8, 24)]; c.r(13, 14, 6, 5, '#ff5a97', 1, '#2a2440', .7); [c.r(12.5 + k * 2, 25 - h, 1.3, h, q) for k, (h, q) in enumerate(((3, '#3fff9e'), (4.4, '#ffe14a'), (2.4, '#ff5a3f'), (3.6, '#2ee6ff')))]
@tile(83)
def _(c, i): c.r(2, 16, 28, 3.4, '#bff2f4', 1.4, '#4a8f9e', .8); c.r(6, 19, 2.6, 12, '#e8c25a'); c.r(23.4, 19, 2.6, 12, '#e8c25a'); c.r(7, 25, 18, 1.6, '#e8c25a'); c.r(12, 12.5, 7, 3.5, '#ff7fae', .6); c.r(13, 11, 6, 1.8, '#3fb8b0', .5)
@tile(84)
def _(c, i): c.r(1, 5, 30, 23, '#6e4a34', 2.5, '#2e1c18'); c.r(4, 8, 19, 16, '#1c2a4a', 3); [c.r(5, 9 + k * 2, 17, 2, q) for k, q in enumerate(('#ff5a97', '#ff8f6b', '#ffc65a', '#7fe3d8', '#4fb0e8', '#6f6fe0', '#4a3fa8'))]; c.e(27, 11, 1.8, 1.8, '#e8c25a'); c.e(27, 17, 1.8, 1.8, '#e8c25a'); c.l([(16, 5), (10, 0)], '#8d99ab', .8); c.l([(16, 5), (22, 0)], '#8d99ab', .8); c.r(5, 28, 3, 4, '#2e1c18'); c.r(24, 28, 3, 4, '#2e1c18')
@tile(85)
def _(c, i): [c.r(3, y, 26, 8, '#3a3a4c', 1, '#191926') or c.r(6, y + 2, 13, 3, '#1c1c28', .5) or c.r(21, y + 2.4, 5, 2.4, '#2ee6a0', .4) for y in (23, 15)]; [c.r(6 + k * 3.4, 6, 3, 9, q, .4, '#191926', .5) for k, q in enumerate(('#ff5a97', '#ffe14a', '#2ee6ff', '#ff8f3f', '#8a5cff', '#f4f0ff'))]
@tile(90)
def _(c, i): c.r(5, 2, 22, 28, '#fff6ea', .6, '#7d5a4a'); c.r(7, 4, 18, 18, '#ffb35a'); c.e(16, 14, 5, 5, '#ff5a7a'); c.r(7, 16, 18, 6, '#2b9eb3'); c.p([(12, 19), (12, 7), (20, 19)], '#ffffff'); c.p([(11, 19), (11, 9), (8, 19)], '#ffe8d0'); c.r(9, 24, 14, 1.6, '#2a1838'); c.r(11, 27, 10, 1, '#ff5a7a')
@tile(92)
def _(c, i): c.p([(3, 31), (6, 26), (26, 26), (30, 31)], '#f09a3e', '#5c2f14'); [c.l([(x, 26.6), (x - 1, 30.4)], '#2e1c18', 1.2) for x in (10, 14, 18, 22)]; c.e(27, 26, 4, 3.6, '#f09a3e', '#5c2f14'); c.e(28, 25.5, .7, .7, '#2e1c18')
@tile(93)
def _(c, i): [c.r(x, y, 11, 5, '#8fd694', .6, '#2f6b45', .7) or c.r(x + 4, y + .7, 3, 3.6, '#f4efd0') for x, y in ((1, 26), (11, 26), (21, 26), (5, 21), (15.6, 21), (10, 16))]
@tile(102)
def _(c, i): c.r(2, 3, 28, 28, '#6f7f95', 2.4, '#2a3448'); c.r(5.4, 6.4, 21, 21, '#8fa1b8', 1.6, '#47536b', 1); c.e(16, 17, 6, 6, '#dfe8f2', '#2a3448'); [c.l([(16, 17), (16 + 5 * math.cos(a), 17 + 5 * math.sin(a))], '#47536b', 1.3) for a in (.5, 2.6, 4.7)]; c.r(24.6, 10, 2.4, 5, '#e8c25a', .6)
@tile(103)
def _(c, i): c.r(14, 18, 4, 14, '#8e5d33'); c.r(2, 5, 28, 16, '#fff2d6', 2, '#8e5d33'); [c.r(6, y, w, 1.6, '#c9849a', .6) for y, w in ((9, 20), (12.4, 15), (15.8, 18))]
@tile(105)
def _(c, i): c.r(14, 20, 4, 12, '#8e5d33'); c.r(4, 3, 24, 19, '#fff6dc', 1, '#a87a34'); c.r(7, 6, 18, 1.6, '#5c3d1e'); [c.r(8, y, 16, 1, '#c9b48a') for y in (10, 12.4, 14.8)]; c.e(22, 18, 3.4, 3.4, '#e23f5c', '#8a1c34', .8); c.p([(20, 20.6), (19, 25), (22, 23), (25, 25), (24, 20.6)], '#e23f5c')
@tile(107)
def _(c, i): c.r(2, 14, 28, 17, '#4a5570', 2, '#1e2436'); c.r(6, 18, 11, 5, '#14301f', .6); c.r(7.4, 19.4, 7, 2, '#4dff9a'); [c.e(21 + k % 2 * 4, 19 + k // 2 * 4, 1.3, 1.3, '#ff5a7a' if k == 3 else '#dfe8f2') for k in range(4)]; c.p([(7, 14), (9, 4), (25, 4), (23, 14)], '#8fd694', '#2f6b45'); c.r(13, 6, 6, 5, '#f4efd0')
@tile(91)
def _(c, i): c.r(14.6, 12, 3, 20, '#a87a44'); c.r(12, 9, 8, 6, '#6b4426', 1); c.p([(11, 10), (16, -1), (21, 10)], '#ff8f2e'); c.p([(13, 10), (16, 3), (19, 10)], '#ffe16b')
def fronds(c, x, y, r, a, b, n=9, droop=1.0):
    for layer, col in ((1.0, b), (.86, a)):
        for k in range(n):
            t = math.pi * (1.12 - 1.24 * k / (n - 1)); pts = []
            for j in range(9): q = j / 8; pts.append((x + math.cos(t) * r * layer * q * 1.15, y - math.sin(t) * r * layer * q * .95 + droop * r * .75 * q * q))
            for j in range(1, 9):
                (x0, y0), (x1, y1) = pts[j - 1], pts[j]; L = r * .3 * (1 - (j / 9) ** 2) + .6; c.p([(x0, y0), (x1, y1), (x1 - (x1 - x0) * .4 + .6, y1 + L), (x0 + .2, y0 + L * .8)], col)
            c.l(pts, lt(col, .28) if col == a else col, max(.7, r * .035))
# --- larger objects -------------------------------------------------------------------------
@obj(70, 1, 2)
def _(c): fronds(c, 16, 34, 13, '#3fae6b', '#1f6b46', 7); c.l([(16, 48), (16, 34)], '#8e5d33', 2.4); c.p([(8, 48), (24, 48), (21.6, 64), (10.4, 64)], '#ff9f7a', '#a84a3a'); c.r(7, 46, 18, 4, '#ffc2a0', 1, '#a84a3a')
@obj(132, 5, 4)
def _(c): fronds(c, 80, 48, 62, '#46b96f', '#1f7a55', 11); [c.e(80 + d, 52, 4.4, 4.4, '#a8683f', '#5c3420') for d in (-6, 3, 9)]; c.r(76.5, 54, 7, 74, '#b98a5e')
@obj(133, 5, 4)
def _(c):
    for x, y, r in ((80, 40, 38), (46, 62, 30), (114, 60, 32), (62, 78, 28), (100, 84, 30), (80, 66, 34)): c.e(x, y, r, r * .72, '#2f7a4c', '#1c4f38', 2)
    random.seed(5); [c.e(random.uniform(30, 128), random.uniform(20, 92), 6, 4, random.choice(['#3f9a5c', '#4db56a'])) for _ in range(34)]; [c.l([(x, y), (x + 1, y + 18 + x % 9)], '#a9b98a', 1.4) for x, y in ((40, 78), (56, 96), (74, 100), (96, 104), (118, 84), (128, 72))]; c.r(74, 90, 12, 38, '#7b6a5a')
@tile(130)
def _(c, i): c.r(11.5, 0, 9, 32, '#7d5638'); c.r(12.6, 0, 6.6, 32, '#b98a5e'); [c.arc(16, y, 5, 3, 0, 180, '#7d5638', 1.2) for y in (4, 12, 20, 28)]; c.r(13, 0, 1.6, 32, '#d6a97a')
@tile(131)
def _(c, i): c.r(9, 0, 14, 32, '#4f4238'); c.r(10.2, 0, 11.6, 32, '#7b6a5a'); [c.l([(x, 0), (x + 1, 16), (x - .5, 32)], '#5e5045', 1.1) for x in (13, 17, 20)]; c.r(11, 0, 1.6, 32, '#98866f')
def shade(c, x, w, y, col): [c.p([(x + k * w / 6, y), (x + (k + 1) * w / 6, y), (x + (k + 1) * w / 6, y + 9), (x + k * w / 6, y + 9)], col if k % 2 == 0 else '#fff6ea') or c.e(x + (k + .5) * w / 6, y + 9, w / 12, 3, col if k % 2 == 0 else '#fff6ea') for k in range(6)]; c.r(x, y - 2, w, 3.4, dk(col, .25), 1)
def person(c, x, y, top, hair, skin='#e8b088', hat=None):
    c.r(x - 7, y + 9, 14, 16, top, 4, dk(top, .6)); c.e(x, y, 8.6, 8.4, skin, dk(skin, .6)); c.p([(x - 8.6, y - 1), (x - 7, y - 8), (x, y - 10), (x + 7, y - 8), (x + 8.6, y - 1), (x + 5, y - 4), (x - 5, y - 4)], hair); c.e(x - 3, y + 1, 1.2, 1.7, '#2a1838'); c.e(x + 3, y + 1, 1.2, 1.7, '#2a1838')
    if hat: c.r(x - 11, y - 6, 22, 3, hat, 1.4, dk(hat, .5), .8); c.r(x - 6.4, y - 13, 12.8, 8, hat, 2.4, dk(hat, .5), .8)
def stall(i, col, top, hair, front, skin='#e8b088', hat=None, w=3):
    @obj(i, w, 2.75)
    def _(c):
        W = w * 32; H = 88; c.r(4, 18, 3.4, H - 18, '#8e5d33'); c.r(W - 7.4, 18, 3.4, H - 18, '#8e5d33'); c.r(6, 26, W - 12, 40, mix(dk(col, .55), '#241a3a', .3)); person(c, W / 2, 42, top, hair, skin, hat); shade(c, 1, W - 2, 12, col); c.r(3, 62, W - 6, 26, lt(col, .55), 1.5, dk(col, .55)); c.r(1, 59, W - 2, 5.4, '#fff6ea', 1.5, dk(col, .55), 1); front(c, W)
G = {}
def icon_on(c, i, x, y, s=.7):
    if i in T: im = T[i].im.resize((int(32 * K * s), int(32 * K * s)), Image.LANCZOS); c.im.alpha_composite(im, (int(x * K), int(y * K)))
