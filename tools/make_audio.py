#!/usr/bin/env python3
"""Synthesises all music and sound effects. Run: python3 tools/make_audio.py  (needs numpy and ffmpeg)"""
import os, subprocess, wave
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../client/assets/audio'); SR = 32000; rng = np.random.default_rng(1984)
f = lambda m: 440 * 2 ** ((m - 69) / 12)
def env(n, a, d): t = np.arange(n) / SR; return np.minimum(1, t / max(a, 1e-4)) * np.exp(-t / d)
def lp(x, c):  # soft low-pass in the frequency domain
    X = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(X / (1 + (q / c) ** 4), len(x))
def hp(x, c): return x - lp(x, c)
def saw(fr, n, det=0): t = np.arange(n) / SR; return sum(2 * ((t * fr * (1 + d)) % 1) - 1 for d in (-det, 0, det)) / 3
def sq(fr, n, w=.5): return np.where((np.arange(n) / SR * fr) % 1 < w, 1., -1.)
def add(b, x, at, g=1., wrap=True):
    i = int(at * SR); j = np.arange(i, i + len(x)); b[j % len(b) if wrap else j[j < len(b)]] += (x if wrap else x[:np.sum(j < len(b))]) * g
def kick(): n = int(.32 * SR); t = np.arange(n) / SR; return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 28)))) * env(n, .001, .1)
def snare(gate=.2): n = int(gate * SR); t = np.arange(n) / SR; return (hp(rng.normal(0, .5, n), 900) * np.where(t < gate * .82, .8, 0) * np.exp(-t * 4) + np.sin(2 * np.pi * 185 * t) * np.exp(-t * 26) * .7)
def hat(d=.03): n = int(.09 * SR); return hp(rng.normal(0, .5, n), 7000) * env(n, .001, d)
def reverb(b, s=1.6, m=.25): n = int(s * SR); ir = rng.normal(0, 1, n) * np.exp(-np.arange(n) / SR * 4 / s); ir /= np.sqrt(np.sum(ir ** 2)); L = len(b); w = np.fft.irfft(np.fft.rfft(b) * np.fft.rfft(np.pad(ir, (0, max(0, L - n)))[:L]), L); return b * (1 - m) + w * m
def write(name, l, r=None, q=3, peak=.8):
    r = l if r is None else r; k = peak / max(np.max(np.abs(l)), np.max(np.abs(r)), 1e-9); d = (np.stack([l, r], 1) * k * 32767).astype('<i2'); p = f'/tmp/{name}.wav'
    with wave.open(p, 'wb') as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', p, '-c:a', 'libvorbis', '-q:a', str(q), f'{OUT}/{name}.ogg'], check=True); os.remove(p)
def song(name, bpm, chords, bars, lead, drums, arp, bass_oct=0, warm=1800):
    s = 60 / bpm / 4; L = int(bars * 16 * s * SR); dr = np.zeros(L); ba = np.zeros(L); pa = np.zeros(L); ar = np.zeros(L); le = np.zeros(L)
    K, S, H = kick(), snare(), hat(); O = hat(.12)
    for b in range(bars):
        ch = chords[b % len(chords)]; at = b * 16 * s; full = b >= bars // 4 or drums == 2
        for k in range(16):
            t = at + k * s
            if drums and k % 4 == 0 and (drums == 2 or k in (0, 8)): add(dr, K, t, 1.)
            if drums and k in (4, 12) and full: add(dr, S, t, .6)
            if drums and k % 2 == 0: add(dr, O if k % 4 == 2 and drums == 2 else H, t, .3 if k % 4 else .2)
            n = int(s * 1.7 * SR)
            if k % 2 == 0 or drums == 2: add(ba, lp(saw(f(ch[0] - 24 + bass_oct * 12 + (12 if k % 4 == 2 else 0)), n, .003), 620) * env(n, .003, .16), t, .9)
            if arp: n = int(s * 3 * SR); add(ar, lp(sq(f(ch[(k * arp) % len(ch)] + 12 * (1 + (k // 4) % 2)), n, .3), 3200) * env(n, .003, .12), t, .22 if full else .13)
        n = int(16 * s * SR * 1.05)
        for m in ch: x = lp(saw(f(m), n, .006), warm); add(pa, x * np.minimum(1, np.arange(n) / SR / .35) * np.minimum(1, (n - np.arange(n)) / SR / .3), at, .24)
    for (st, m, d) in lead: n = int(d * s * SR * 1.25); t = np.arange(n) / SR; v = f(m) * (1 + .004 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t * 3)); ph = np.cumsum(v) / SR; add(le, lp(2 * (ph % 1) - 1 + .5 * np.sign(np.sin(2 * np.pi * ph)), 2600) * np.minimum(1, t / .02) * np.minimum(1, (n - np.arange(n)) / SR / .1), st * s, .3)
    dry = dr * .95 + ba * .75; w = reverb(pa * .9 + ar * .9 + le, 2.2, .35); dl = np.roll(le + ar * .8, int(3 * s * SR)) * .3; dr2 = np.roll(le + ar * .8, int(5 * s * SR)) * .3
    write(name, np.tanh((dry + w + dl) * .8), np.tanh((dry + w + dr2) * .8), 3, .72)

os.makedirs(OUT, exist_ok=True)
Am, F, C, G, Em, Dm = [57, 60, 64, 69], [53, 57, 60, 65], [55, 60, 64, 67], [55, 59, 62, 67], [52, 55, 59, 64], [50, 53, 57, 62]
mel = [(64, 76, 6), (70, 74, 2), (72, 72, 8), (80, 69, 6), (86, 72, 2), (88, 74, 8), (96, 76, 4), (100, 79, 4), (104, 76, 8), (112, 74, 12), (128, 76, 6), (134, 79, 2), (136, 81, 8), (144, 79, 6), (150, 76, 2), (152, 72, 8), (160, 74, 4), (164, 76, 4), (168, 72, 8), (176, 71, 14)]
song('music_drive', 104, [Am, F, C, G], 16, mel, 1, 3)
song('music_night', 118, [Dm, F, Am, G], 16, [(k + 128, m, d) for k, m, d in ((0, 74, 3), (3, 77, 3), (6, 81, 6), (16, 77, 3), (19, 76, 3), (22, 72, 6), (32, 76, 3), (35, 72, 3), (38, 69, 10), (52, 71, 4), (56, 74, 8))], 2, 1, 0, 1500)
song('music_wild', 76, [Em, C, G, Dm], 8, [(16, 71, 8), (28, 74, 4), (48, 67, 12), (80, 76, 8), (92, 72, 4), (112, 69, 14)], 0, 1, 0, 900)
T = lambda d: np.arange(int(d * SR)) / SR
def sfx(n, x, p=.7): write(n, x, None, 2, p)
def tone(ms, d=.09, w=.5, g=.07): b = np.zeros(int((len(ms) * g + d * 5) * SR)); [add(b, sq(f(m), int(d * 5 * SR), w) * env(int(d * 5 * SR), .002, d), k * g, .5, False) for k, m in enumerate(ms)]; return lp(b, 5200)
sfx('hit', lp(rng.normal(0, 1, int(.12 * SR)), 1500) * env(int(.12 * SR), .001, .025) + np.sin(2 * np.pi * 150 * T(.12)) * env(int(.12 * SR), .001, .03) * .8, .5)
sfx('break', lp(rng.normal(0, 1, int(.3 * SR)), 2600) * env(int(.3 * SR), .001, .06) + np.sin(2 * np.pi * (190 * T(.3) - 180 * T(.3) ** 2)) * env(int(.3 * SR), .001, .08))
sfx('place', np.sin(2 * np.pi * 320 * T(.1)) * env(int(.1 * SR), .001, .022) + lp(rng.normal(0, .5, int(.1 * SR)), 2200) * env(int(.1 * SR), .001, .015), .5)
sfx('pick', tone([76, 83], .05, .5, .05), .4); sfx('cash', tone([83, 88, 95, 100], .09, .25, .055), .5); sfx('ui', tone([79], .025), .3); sfx('done', tone([72, 76, 79, 84], .14, .4, .09), .5); sfx('bad', tone([55, 50], .1, .5, .1), .4)
sfx('jump', np.sin(2 * np.pi * (260 * T(.16) + 900 * T(.16) ** 2)) * env(int(.16 * SR), .004, .06), .3)
sfx('hurt', np.sin(2 * np.pi * (300 * T(.22) - 500 * T(.22) ** 2)) * env(int(.22 * SR), .001, .07) + lp(rng.normal(0, .6, int(.22 * SR)), 1800) * env(int(.22 * SR), .001, .04), .6)
sfx('shot', lp(rng.normal(0, 1, int(.4 * SR)), 3800) * env(int(.4 * SR), .0005, .06) + np.sin(2 * np.pi * 70 * T(.4)) * env(int(.4 * SR), .001, .07), .8)
s = T(1.4); sfx('siren', np.sign(np.sin(2 * np.pi * np.cumsum(620 + 260 * np.sin(2 * np.pi * 2.1 * s)) / SR)) * np.minimum(1, (1.4 - s) * 4) * .4, .35)
sfx('dice', sum(np.roll(lp(rng.normal(0, 1, int(.5 * SR)), 5200) * env(int(.5 * SR), .001, .012), int(d * SR)) for d in (0, .07, .13, .24, .31)), .6)
sfx('eat', sum(np.roll(lp(rng.normal(0, 1, int(.5 * SR)), 1700) * env(int(.5 * SR), .004, .03), int(d * SR)) for d in (0, .14, .28)), .5)
def amb(name, x): n = int(1 * SR); w = np.linspace(0, 1, n); y = x[n:].copy(); y[-n:] = y[-n:] * (1 - w) + x[:n] * w; write(name, y, None, 1, .4)
n = int(9 * SR); t = np.arange(n) / SR; amb('amb_beach', lp(rng.normal(0, 1, n), 900) * (.35 + .65 * np.sin(np.pi * t / 4) ** 2)); amb('amb_rain', hp(lp(rng.normal(0, 1, n), 5200), 500)); amb('amb_swamp', np.sin(2 * np.pi * 4300 * t) * (np.sin(2 * np.pi * 21 * t) > 0) * (.5 + .5 * np.sin(2 * np.pi * .5 * t)) * .25 + lp(rng.normal(0, .5, n), 500) * .5)
# --- the cocaine war: harder songs and weapon sounds ---
hitmel = [(k + b * 64, m, d) for b in (1, 2, 3) for k, m, d in ((0, 64, 3), (3, 64, 1), (6, 67, 2), (8, 71, 4), (14, 70, 2), (16, 64, 3), (22, 62, 2), (24, 59, 6), (32, 64, 3), (35, 64, 1), (38, 67, 2), (40, 74, 4), (46, 71, 2), (48, 72, 6), (56, 70, 6))]
song('music_hit', 128, [Em, Em, [48, 52, 55, 60], [47, 51, 54, 59]], 16, hitmel, 2, 5, 0, 1200)
runmel = [(64, 74, 6), (72, 77, 6), (80, 81, 12), (96, 79, 6), (104, 76, 6), (112, 72, 14), (128, 74, 4), (132, 77, 4), (136, 81, 8), (144, 84, 10), (156, 81, 4), (160, 79, 8), (168, 76, 8), (176, 77, 14)]
song('music_run', 110, [Dm, [46, 50, 53, 58], F, C], 16, runmel, 2, 3, 0, 2100)
N = lambda d: rng.normal(0, 1, int(d * SR)); E2 = lambda d, a, k: env(int(d * SR), a, k)
sfx('shotgun', lp(N(.6), 2600) * E2(.6, .0005, .11) * 1.3 + np.sin(2 * np.pi * 52 * T(.6)) * E2(.6, .001, .12) + np.roll(hp(N(.6), 3000) * E2(.6, .001, .012), int(.3 * SR)) * .3, .9)
sfx('smg', lp(N(.16), 4600) * E2(.16, .0005, .028) + np.sin(2 * np.pi * 95 * T(.16)) * E2(.16, .001, .03), .65)
sfx('silenced', hp(lp(N(.16), 3000), 500) * E2(.16, .001, .024) + np.sin(2 * np.pi * 210 * T(.16)) * E2(.16, .001, .014) * .5, .4)
sfx('whoosh', lp(hp(N(.18), 500), 2400) * np.sin(np.pi * T(.18) / .18) ** 2, .35)
sfx('slash', hp(N(.22), 3800) * E2(.22, .002, .03) + lp(N(.22), 900) * E2(.22, .004, .05) * .9, .6)
sfx('splat', lp(N(.35), 700) * E2(.35, .002, .06) + sum(np.roll(lp(N(.35), 1800) * E2(.35, .001, .01), int(d * SR)) for d in (.05, .09, .15, .2)) * .5, .75)
sfx('kick', np.sin(2 * np.pi * (120 * T(.35) - 130 * T(.35) ** 2)) * E2(.35, .001, .07) + lp(N(.35), 2200) * E2(.35, .0005, .05), .85)
sfx('dead', lp(saw(55, int(1.2 * SR), .02) + saw(58, int(1.2 * SR), .02), 700) * E2(1.2, .002, .35), .7)
sfx('rank', reverb(np.concatenate([tone([64, 71, 76, 83, 88], .22, .3, .11), np.zeros(SR // 2)]), 1.4, .35), .6)
sfx('crash', lp(N(.7), 3200) * E2(.7, .0005, .13) + hp(N(.7), 4200) * E2(.7, .02, .15) * .5 + np.sin(2 * np.pi * 45 * T(.7)) * E2(.7, .001, .1), .85)
t2 = T(3.0); sfx('plane', lp(np.sign(np.sin(2 * np.pi * np.cumsum(82 - 14 * t2 / 3) / SR)) + N(3.0) * .3, 420) * np.sin(np.pi * t2 / 3.0) ** 2, .45)
print('audio done')
