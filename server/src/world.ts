import { E, item, noise } from './content';
import { TILE } from './protocol';

export interface Meta { t?: string; pub?: boolean; names?: string[]; items?: Stack[]; c?: number; s?: number; at?: number; by?: string; amt?: number; }
export interface Stack { i: number; n: number; x?: number; }
export interface Drop { id: number; i: number; n: number; x: number; y: number; at: number; }
export interface Deal { id: number; worker: string; name: string; share: number; until: number; }
export interface World {
  name: string; title: string; w: number; h: number; fg: number[]; bg: number[]; meta: { [i: string]: Meta };
  zone: boolean; indoor?: boolean; spawn: [number, number]; owner?: string; ownerName?: string; access: string[]; deals: Deal[]; vault: Stack[];
  regrow: number[][]; drops: Drop[]; seq: number;
}
export const at = (w: World, x: number, y: number) => (x < 0 || x >= w.w || y >= w.h) ? 1 : y < 0 ? 0 : w.fg[y * w.w + x];
export const solid = (id: number) => { const k = item(id); return !!k && k.kind === 'block'; };

function blank(name: string, title: string, w: number, h: number, zone: boolean): World {
  return { name, title, w, h, fg: new Array(w * h).fill(0), bg: new Array(w * h).fill(0), meta: {}, zone, spawn: [5, 5], access: [], deals: [], vault: [], regrow: [], drops: [], seq: 1 };
}
class Pen {
  constructor(public w: World, public g: number) {}
  f(x: number, y: number, id: number) { if (x >= 0 && y >= 0 && x < this.w.w && y < this.w.h) this.w.fg[y * this.w.w + x] = id; }
  b(x: number, y: number, id: number) { if (x >= 0 && y >= 0 && x < this.w.w && y < this.w.h) this.w.bg[y * this.w.w + x] = id; }
  rect(x: number, y: number, w: number, h: number, id: number) { for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) this.f(i, j, id); }
  brect(x: number, y: number, w: number, h: number, id: number) { for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) this.b(i, j, id); }
  put(x: number, id: number, up = 1) { this.f(x, this.g - up, id); }
  sign(x: number, text: string, up = 1) { this.put(x, 103, up); this.w.meta[(this.g - up) * this.w.w + x] = { t: text }; }
  gate(x: number) { this.put(x, 100); this.f(x, this.g, 1); this.w.spawn = [x, this.g - 1]; }
  ground(top: number, under: number, wall: number) {
    const { w } = this;
    for (let x = 0; x < w.w; x++) { this.f(x, this.g, top); for (let y = this.g + 1; y < w.h; y++) { this.f(x, y, under); this.b(x, y, wall); } this.f(x, w.h - 1, 1); this.f(x, w.h - 2, 1); }
  }
  palm(x: number, tall: number) { for (let k = 1; k <= tall; k++) this.put(x, 130, k); this.put(x, 132, tall + 1); }
  cypress(x: number, tall: number) { for (let k = 1; k <= tall; k++) this.put(x, 131, k); this.put(x, 133, tall + 1); this.put(x - 1, 133, tall); this.put(x + 1, 133, tall); }
  // A deco building in cross-section: open doorways, windows, one platform stair per floor.
  building(x: number, w: number, floors: number, o: { block: number; wall: number; trim?: number; floor?: number; window?: number }) {
    const fh = 6, top = this.g - floors * fh;
    this.brect(x, top, w, floors * fh, o.wall);
    this.rect(x, this.g, w, 1, o.floor || 26);
    for (let f = 0; f < floors; f++) {
      const base = this.g - f * fh;
      for (let y = base - fh + 1; y < base - (f === 0 ? 3 : 0); y++) { this.f(x, y, o.block); this.f(x + w - 1, y, o.block); }
      this.rect(x, base - fh, w, 1, o.block);
      const s = f % 2 ? x + 2 : x + w - 5;
      this.rect(s, base - fh, 3, 1, 40); this.f(s + 1, base - 2, 40); this.f(s + 1, base - 4, 40);
      for (let i = x + 3; i < x + w - 3; i += 4) { this.b(i, base - 4, o.window || 53); this.b(i, base - 3, o.window || 53); }
    }
    if (o.trim) for (let i = x; i < x + w; i++) this.f(i, top, i % 2 ? o.trim : o.block);
    this.f(x + (w - 5), top, 40); this.f(x + (w - 4), top, 40); this.f(x + (w - 3), top, 40);
  }
}
function ores(p: Pen, name: string, y0: number, rate: number, bales: boolean) {
  const { w } = p;
  for (let y = y0; y < w.h - 2; y++) for (let x = 0; x < w.w; x++) {
    if (w.fg[y * w.w + x] !== 5) continue;
    const n = noise(name + x + ',' + y), deep = (y - y0) / (w.h - y0);
    if (n < 0.030 * rate) p.f(x, y, 9);
    else if (n < (0.030 + 0.014 * deep) * rate) p.f(x, y, 10);
    else if (n < (0.034 + 0.020 * deep * deep) * rate) p.f(x, y, 11);
    else if (bales && n < 0.056 * rate) p.f(x, y, 12);
    else if (n < 0.17) p.f(x, y, 6);
  }
}

export function generate(name: string): World {
  const z = E.zones[name];
  if (!z) return lot(name);
  const make: { [k: string]: () => World } = {
    OCEANDRIVE() {
      const w = blank(name, z.name, 150, 44, true), p = new Pen(w, 32);
      p.ground(37, 2, 64);
      p.rect(118, 32, 32, 3, 3); p.rect(134, 32, 16, 1, 13); p.rect(138, 33, 12, 1, 13); p.rect(108, 32, 10, 1, 36);
      p.building(8, 18, 3, { block: 20, wall: 50, trim: 31 });
      p.put(11, 72); p.put(13, 82); p.put(15, 83); p.put(17, 70); p.put(22, 86); p.put(12, 84, 7); p.put(15, 82, 7); p.put(14, 80, 13);
      p.building(30, 16, 2, { block: 21, wall: 51, trim: 32 }); p.put(34, 114); p.put(38, 90, 3); p.put(41, 70); p.put(37, 77, 7); p.put(39, 77, 7); p.put(35, 88, 7);
      p.gate(52); p.sign(54, 'OCEAN DRIVE. Boutique and hotels west, beach east. Press N at any time for the map.'); p.put(50, 87); p.put(57, 87);
      p.building(62, 18, 2, { block: 22, wall: 52, trim: 31 }); p.put(66, 125); p.put(70, 81); p.put(74, 86); p.put(71, 120); p.put(68, 82, 7); p.put(66, 75, 7);
      p.building(84, 18, 3, { block: 23, wall: 56, trim: 32 }); p.put(88, 116); p.put(92, 73); p.put(95, 82); p.put(97, 70); p.put(90, 82, 7); p.put(92, 84, 7);
      for (const x of [5, 28, 48, 59, 82, 105, 112, 121, 129]) p.palm(x, 4 + (x % 3));
      p.rect(108, 32, 6, 1, 79); p.put(107, 76); p.put(114, 91); p.sign(106, 'Dance until your cool comes back.');
      for (const x of [119, 123, 126, 131]) { p.put(x, 80); p.put(x + 1, 89); }
      p.put(116, 71); p.put(117, 71);
      return w;
    },
    DOWNTOWN() {
      const w = blank(name, z.name, 130, 48, true), p = new Pen(w, 36);
      p.ground(37, 27, 60);
      p.building(6, 22, 4, { block: 24, wall: 60, trim: 28, window: 54 }); p.put(12, 112); p.sign(9, 'DADE COUNTY COURTHOUSE: bounties, handshake deals and petitions.'); p.put(18, 70); p.put(22, 82); p.put(12, 83, 7);
      p.building(33, 18, 5, { block: 28, wall: 63, trim: 32, floor: 35 }); p.put(39, 111); p.put(36, 70); p.put(45, 70); p.put(42, 82, 7); p.put(43, 85, 13);
      p.gate(58); p.sign(60, 'DOWNTOWN MIAMI. Courthouse and bank west, hardware and motors east.'); p.put(55, 87); p.put(62, 87); p.put(64, 120);
      p.building(68, 18, 3, { block: 29, wall: 59, trim: 28 }); p.put(73, 115); p.put(77, 74); p.put(80, 86); p.put(74, 104, 7);
      p.building(91, 22, 2, { block: 25, wall: 57, trim: 31, floor: 33 }); p.put(97, 122); p.put(102, 72); p.put(106, 77); p.put(108, 77);
      p.building(117, 10, 2, { block: 21, wall: 51, trim: 32 }); p.put(121, 126); p.put(123, 74);
      for (const x of [3, 31, 53, 66, 88, 115]) p.palm(x, 5);
      return w;
    },
    LITTLEHAVANA() {
      const w = blank(name, z.name, 140, 44, true), p = new Pen(w, 30);
      p.ground(37, 2, 64);
      p.gate(56); p.sign(58, 'LITTLE HAVANA. Cafe and market here, community farm on both ends.'); p.put(53, 87); p.put(66, 87);
      p.building(36, 14, 2, { block: 22, wall: 52, trim: 42 }); p.put(40, 125); p.put(43, 104); p.put(46, 81); p.put(39, 81, 7); p.put(42, 81, 7);
      p.building(70, 16, 2, { block: 20, wall: 55, trim: 42 }); p.put(74, 110); p.put(78, 104); p.put(82, 86); p.put(75, 121, 7); p.put(78, 88, 7);
      for (const x of [51, 61, 63, 88]) p.put(x, 81);
      p.rect(0, 30, 33, 1, 4); p.rect(92, 30, 48, 1, 4); p.rect(4, 30, 27, 1, 2); p.rect(96, 30, 40, 1, 2);
      p.sign(3, 'COMMUNITY FARM: till with a hoe, plant, harvest. Your crops are yours for ten minutes once ripe.'); p.sign(94, 'COMMUNITY FARM: till with a hoe, plant, harvest.');
      for (const x of [34, 52, 68, 90, 138]) p.palm(x, 4);
      p.put(64, 90, 3);
      return w;
    },
    PORT() {
      const w = blank(name, z.name, 140, 46, true), p = new Pen(w, 32);
      p.ground(27, 27, 60);
      p.rect(96, 32, 44, 4, 13); p.rect(96, 30, 30, 1, 36); for (let x = 98; x < 126; x += 6) p.rect(x, 31, 1, 5, 30);
      p.gate(50); p.sign(52, 'PORT OF MIAMI. Boatyard west, docks east. Mind your own business.'); p.put(47, 87); p.put(56, 87);
      p.building(8, 20, 2, { block: 29, wall: 60, trim: 28 }); p.put(14, 113); p.put(19, 85, 7); p.put(23, 86);
      p.building(62, 18, 2, { block: 27, wall: 59, trim: 28, window: 61 }); p.put(68, 119); p.put(74, 121); p.put(68, 82, 7); p.put(70, 92, 7);
      for (const [x, h] of [[32, 2], [36, 1], [39, 2], [84, 2], [88, 1]]) { p.rect(x, 32 - h, 3, h, [29, 21, 22][x % 3]); }
      p.f(116, 29, 118); p.f(110, 29, 87); p.f(122, 29, 87); p.f(104, 29, 103); w.meta[29 * w.w + 104] = { t: 'Private dock. No cameras.' };
      return w;
    },
    CLUB() {
      const w = blank(name, z.name, 80, 40, true), p = new Pen(w, 30); w.indoor = true;
      p.ground(34, 27, 60); p.brect(0, 0, 80, 30, 57); p.rect(0, 0, 80, 3, 27); p.rect(0, 0, 2, 30, 27); p.rect(78, 0, 2, 30, 27);
      p.gate(8); p.sign(10, 'CLUB BABYLON. No sneakers. No questions.');
      p.rect(26, 30, 28, 1, 79); for (const x of [30, 36, 40, 44, 50]) p.f(x, 14, 78);
      p.put(24, 76); p.put(55, 76); p.rect(14, 24, 10, 1, 41); p.rect(56, 24, 18, 1, 41); p.rect(24, 27, 2, 1, 41); p.rect(54, 27, 2, 1, 41);
      for (const x of [15, 18, 21]) p.f(x, 23, 82); for (const x of [58, 62, 66]) p.f(x, 23, 82); p.f(60, 23, 83); p.f(64, 23, 93); p.f(70, 23, 92);
      p.put(62, 125); p.put(66, 75); p.put(70, 121); p.put(74, 121); p.put(16, 77); p.put(18, 77); p.put(20, 88); p.put(58, 72); p.put(12, 73); p.put(76, 86);
      p.brect(26, 17, 28, 4, 63); p.brect(34, 18, 12, 2, 58);
      return w;
    },
    EVERGLADES() {
      const w = blank(name, z.name, 180, 46, true), p = new Pen(w, 30);
      p.ground(4, 7, 64);
      p.gate(20); p.sign(22, 'THE EVERGLADES. Timber, gators and wild boar. Outfitters west. Bounties are paid at the courthouse.');
      p.building(4, 13, 1, { block: 30, wall: 55 }); p.put(8, 123); p.put(12, 91); p.put(25, 91);
      for (const [x, l] of [[48, 9], [84, 12], [122, 8], [150, 14]]) { p.rect(x, 30, l, 2, 13); p.rect(x - 1, 30, 1, 1, 7); }
      let x = 30;
      while (x < 176) { const l = 5 + Math.floor(noise('t' + x) * 4); if (at(w, x, 30) === 4 && at(w, x - 1, 30) !== 13 && at(w, x + 1, 30) !== 13) p.cypress(x, l); x += 4 + Math.floor(noise('g' + x) * 4); }
      p.rect(168, 30, 10, 1, 2); p.sign(166, 'Abandoned airstrip.');
      return w;
    },
    KEYS() {
      const w = blank(name, z.name, 150, 78, true), p = new Pen(w, 26);
      p.ground(3, 5, 62);
      p.rect(0, 27, 150, 2, 3); p.rect(0, 26, 10, 2, 13); p.rect(128, 26, 22, 3, 13); p.rect(120, 24, 20, 1, 36); for (let x = 122; x < 140; x += 6) p.rect(x, 25, 1, 4, 30);
      p.gate(40); p.sign(42, 'FLORIDA KEYS. Shafts lead down to old Spanish silver. Bring a pickaxe.');
      p.building(50, 14, 1, { block: 30, wall: 55 }); p.put(54, 119); p.put(58, 125); p.put(61, 91);
      for (const x of [14, 20, 27, 34, 47, 67, 74, 90, 98, 112, 118]) p.palm(x, 4 + (x % 3));
      for (const x of [17, 23, 30]) { p.put(x, 80); p.put(x + 1, 89); }
      ores(p, name, 30, 1, true);
      for (const x of [80, 104]) { for (let y = 26; y < 72; y++) { p.f(x, y, 0); p.f(x + 1, y, 0); if (y % 3 === 0) p.f(x + (y % 2), y, 40); } p.put(x - 1, 91); }
      for (const y of [38, 50, 62]) p.rect(70, y, 46, 3, 0);
      for (const y of [41, 53, 65]) for (let x = 70; x < 116; x++) if (at(w, x, y) === 0) p.f(x, y, 40);
      p.f(136, 23, 117); p.f(130, 23, 87);
      return w;
    },
  };
  return make[name]();
}
function lot(name: string): World {
  const w = blank(name, name, 100, 54, false), p = new Pen(w, 26);
  p.ground(4, 2, 64);
  for (let y = 34; y < 52; y++) for (let x = 0; x < 100; x++) { p.f(x, y, 5); p.b(x, y, 62); }
  ores(p, name, 36, 0.5, false);
  const g = 20 + Math.floor(noise(name) * 60); p.gate(g);
  for (const x of [6, 14, 88, 95]) if (Math.abs(x - g) > 3) p.palm(x, 5);
  return w;
}
export function rle(a: number[]): string {
  const out: string[] = []; let i = 0;
  while (i < a.length) { let j = i; while (j < a.length && a[j] === a[i]) j++; out.push(j - i > 1 ? a[i] + '*' + (j - i) : '' + a[i]); i = j; }
  return out.join(',');
}
export function unrle(s: string): number[] {
  const out: number[] = [];
  for (const t of s.split(',')) { const [v, n] = t.split('*'); const c = n ? +n : 1; for (let k = 0; k < c; k++) out.push(+v); }
  return out;
}
// Moves a box with tile collision. Returns true when standing on something.
export function step(w: World, b: { x: number; y: number; vx: number; vy: number }, bw: number, bh: number, dt: number): boolean {
  b.vy = Math.min(b.vy + 1100 * dt, 500);
  let nx = b.x + b.vx * dt;
  if (hits(w, nx, b.y, bw, bh)) { nx = b.x; b.vx = 0; }
  b.x = nx;
  let ny = b.y + b.vy * dt, ground = false;
  if (hits(w, b.x, ny, bw, bh)) { if (b.vy > 0) { ground = true; ny = Math.floor((ny + bh / 2) / TILE) * TILE - bh / 2 - 0.01; if (hits(w, b.x, ny, bw, bh)) ny = b.y; } else ny = b.y; b.vy = 0; }
  else if (b.vy > 0) { const f0 = Math.floor((b.y + bh / 2) / TILE), f1 = Math.floor((ny + bh / 2) / TILE); if (f1 > f0) { const k = item(at(w, Math.floor(b.x / TILE), f1)); if (k && k.kind === 'platform') { ny = f1 * TILE - bh / 2 - 0.01; b.vy = 0; ground = true; } } }
  b.y = ny; return ground;
}
export function hits(w: World, x: number, y: number, bw: number, bh: number): boolean {
  const x0 = Math.floor((x - bw / 2) / TILE), x1 = Math.floor((x + bw / 2) / TILE), y0 = Math.floor((y - bh / 2) / TILE), y1 = Math.floor((y + bh / 2) / TILE);
  for (let j = y0; j <= y1; j++) for (let i = x0; i <= x1; i++) if (solid(at(w, i, j))) return true;
  return false;
}
