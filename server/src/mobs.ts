// Everyone the server controls: guards, gunmen, police, hired muscle and animals.
import { E, item } from './content';
import { World, at, step, solid } from './world';
import { Player, countIn, mask } from './player';
import { PH, PW, TILE } from './protocol';
import { hurt, killMob } from './combat';
import type { Game } from './match';

export interface Mob {
  id: number; t: string; x: number; y: number; vx: number; vy: number; f: number; hp: number; max: number; ground: boolean; turn: number;
  alert: number; seen: boolean; lx: number; next: number; wind: number; aim: number; stun: number; down: number; // times in ms
  tgt?: string; owner?: string; siege?: string; home?: boolean; hitBy?: string;
}
interface Kind { hp: number; speed: number; dmg: number; w: number; h: number; see: number; range?: number; rate: number; wind: number; pellets?: number; human?: boolean; pay?: number; }
export const KIND: { [t: string]: Kind } = {
  gator: { hp: 70, speed: 75, dmg: 20, w: 44, h: 20, see: 170, rate: 900, wind: 0 }, boar: { hp: 34, speed: 100, dmg: 10, w: 32, h: 24, see: 110, rate: 900, wind: 0 },
  dog: { hp: 16, speed: 205, dmg: 16, w: 30, h: 20, see: 300, rate: 700, wind: 0, pay: 10 },
  thug: { hp: 34, speed: 125, dmg: 24, w: 20, h: 40, see: 250, rate: 650, wind: 240, human: true, pay: 20 },
  gunman: { hp: 34, speed: 90, dmg: 24, w: 20, h: 40, see: 360, range: 330, rate: 1000, wind: 420, human: true, pay: 35 },
  heavy: { hp: 130, speed: 72, dmg: 14, pellets: 4, w: 20, h: 40, see: 300, range: 190, rate: 1300, wind: 520, human: true, pay: 80 },
  boss: { hp: 480, speed: 112, dmg: 20, w: 20, h: 40, see: 460, range: 420, rate: 420, wind: 260, human: true, pay: 600 },
  cop: { hp: 90, speed: 128, dmg: 0, w: 20, h: 40, see: 900, rate: 900, wind: 0, human: true, pay: 0 },
  vice: { hp: 70, speed: 105, dmg: 20, w: 20, h: 40, see: 600, range: 340, rate: 900, wind: 420, human: true, pay: 0 },
  muscle: { hp: 170, speed: 165, dmg: 24, w: 20, h: 40, see: 330, range: 320, rate: 620, wind: 120, human: true },
};
const QUOTA: { [z: string]: [string, number, number, number][] } = { // type, how many, from tile, to tile
  EVERGLADES: [['gator', 6, 30, 175], ['boar', 4, 30, 175], ['gunman', 2, 150, 176]], PORT: [['gunman', 1, 84, 92], ['thug', 2, 30, 45]], KEYS: [['gator', 2, 66, 118], ['gunman', 2, 98, 116]], LITTLEHAVANA: [['thug', 4, 97, 136]],
};
export const POLICED = ['OCEANDRIVE', 'DOWNTOWN', 'LITTLEHAVANA', 'PORT', 'KEYS'];
export const DROPS = [186, 184, 183, 164, 182]; // contraband, cheapest first
export const contraband = (p: Player) => { let n = 0; for (const s of p.inv) if (item(s.i)!.kind === 'contraband') n += s.n; return n; };

export function spawn(g: Game, t: string, x: number, y?: number, o: Partial<Mob> = {}): Mob | undefined {
  const w = g.w, k = KIND[t]; x = Math.max(2, Math.min(w.w - 3, x)); if (y === undefined) y = w.spawn[1] - 3; // piers sit a little above the street
  let n = 0; while (n < 6 && solid(at(w, x, y))) { y--; n++; } while (n < 14 && !solid(at(w, x, y + 1))) { if (at(w, x, y + 1) === 13) return; y++; n++; } if (n >= 14) return;
  const m: Mob = Object.assign({ id: w.seq++, t, x: x * TILE + 16, y: (y + 1) * TILE - k.h / 2 - 0.1, vx: 0, vy: 0, f: Math.random() < 0.5 ? 1 : -1, hp: k.hp, max: k.hp, ground: true, turn: 0, alert: 0, seen: false, lx: x * TILE, next: 0, wind: 0, aim: 0, stun: 0, down: 0 }, o);
  g.mobs.push(m); return m;
}
// Walls and closed doors block sight. Checked every half tile.
export function sees(w: World, x0: number, y0: number, x1: number, y1: number): boolean {
  const d = Math.hypot(x1 - x0, y1 - y0), n = Math.ceil(d / 16); for (let k = 1; k < n; k++) if (solid(at(w, Math.floor((x0 + (x1 - x0) * k / n) / TILE), Math.floor((y0 + (y1 - y0) * k / n) / TILE)))) return false;
  return true;
}
export function noise(g: Game, x: number, y: number, r: number, now: number) { for (const m of g.mobs) if (!m.owner && KIND[m.t].human && Math.abs(m.x - x) < r && Math.abs(m.y - y) < 120) { m.alert = now + 6000; m.lx = x; } }
const hostile = (m: Mob) => !m.owner && m.t !== 'cop';

interface Target { x: number; y: number; p?: Player; m?: Mob; }
function pick(g: Game, m: Mob, k: Kind, ps: Player[], now: number): Target | undefined {
  let best = k.see, out: Target | undefined;
  if (m.owner) { for (const q of g.mobs) if (hostile(q) && q.hp > 0) { const d = Math.abs(q.x - m.x); if (d < best && Math.abs(q.y - m.y) < 70 && (q.alert > now || !KIND[q.t].human || q.siege) && sees(g.w, m.x, m.y - 10, q.x, q.y - 6)) { best = d; out = { x: q.x, y: q.y, m: q }; } } return out; }
  for (const p of ps) {
    if (p.safe > now || p.run || (m.tgt && m.tgt !== p.id)) continue; const d = Math.abs(p.x - m.x), dy = Math.abs(p.y - m.y); if (dy > 110) continue;
    const lim = (mask(p, 292) ? 0.5 : 1) * k.see * (m.siege || m.tgt ? 4 : 1); if (d > lim || (out && d >= best)) continue;
    if (k.human && m.alert < now && !m.siege && !m.tgt && (p.x - m.x) * m.f < 0 && d > 80) continue; // looking the other way
    if (!m.siege && !m.tgt && !sees(g.w, m.x, m.y - 12, p.x, p.y - 10)) continue; best = d; out = { x: p.x, y: p.y, p };
  }
  for (const q of g.mobs) if (q.owner && m.alert > now) { const d = Math.abs(q.x - m.x); if (d < best && Math.abs(q.y - m.y) < 80 && sees(g.w, m.x, m.y - 12, q.x, q.y - 10)) { best = d; out = { x: q.x, y: q.y, m: q }; } }
  return out;
}
function fire(g: Game, m: Mob, k: Kind, now: number) {
  const rays: number[][] = []; for (let n = 0; n < (k.pellets || 1); n++) {
    const a = m.aim + (Math.random() - 0.5) * (k.pellets ? 0.3 : 0.07), r = g.ray(m.x, m.y - 6, a, k.range! * 1.25, m.owner ? { mobs: q => hostile(q) } : { players: p => p.safe < now && !p.run && (!m.tgt || p.id === m.tgt), mobs: q => !!q.owner });
    rays.push([Math.round(a * 1000) / 1000, Math.round(r.d)]);
    if (r.p) hurt(g, r.p, k.dmg, m.x); else if (r.m) { if (m.owner) { const o = g.players[m.owner]; r.m.hp -= k.dmg; r.m.alert = now + 6000; g.fx({ k: 'dmg', x: r.m.x, y: r.m.y - 16, n: k.dmg }); if (r.m.hp <= 0) killMob(g, o, r.m, 'muscle', now); } else hurtMuscle(g, r.m, k.dmg); }
  }
  g.fx({ k: 'shot', m: m.id, x: Math.round(m.x), y: Math.round(m.y - 6), r: rays, w: k.pellets ? 212 : 205 });
}
function hurtMuscle(g: Game, m: Mob, n: number) {
  m.hp -= n; g.fx({ k: 'dmg', x: m.x, y: m.y - 16, n }); if (m.hp > 0) return;
  g.mobs.splice(g.mobs.indexOf(m), 1); g.fx({ k: 'kill', m: m.id, x: Math.round(m.x), y: Math.round(m.y), f: m.f, how: 'gun' });
  const o = g.players[m.owner!]; if (o) { o.guards = Math.max(0, o.guards - 1); o.dirtySelf = true; g.toast(o, 'You lost a bodyguard.', true); }
}
export function mobTick(g: Game, now: number) {
  const w = g.w, ps = g.list(), dt = 0.1;
  if (g.tick % 40 === 0 && ps.length) {
    for (const [t, n, a, b] of QUOTA[w.name] || []) if (g.mobs.filter(m => m.t === t && !m.siege).length < n) { const x = a + Math.floor(Math.random() * (b - a)); if (!ps.some(p => Math.abs(p.x - x * TILE) < 380)) spawn(g, t, x); }
    if (POLICED.indexOf(w.name) >= 0) for (const p of ps) {
      if (p.run) continue; const h = p.heat, t = h >= 60 ? 'vice' : 'cop', want = h >= 85 ? 3 : h >= 60 ? 2 : h >= 25 ? 1 : 0;
      if (g.mobs.filter(m => m.tgt === p.id).length < want) spawn(g, t, Math.floor(p.x / TILE) + (Math.random() < 0.5 ? -14 : 14), undefined, { tgt: p.id, alert: now + 1e9 });
    }
  }
  for (const m of g.mobs.slice()) {
    if (m.hp <= 0) continue; const k = KIND[m.t], gone = () => { const i = g.mobs.indexOf(m); if (i >= 0) g.mobs.splice(i, 1); }; let own: Player | undefined;
    if (m.tgt) { const p = g.players[m.tgt]; if (!p || p.heat < 15) { gone(); continue; } }
    if (m.owner) { own = g.players[m.owner]; if (!own) { gone(); continue; } }
    if (!own && !m.tgt && !m.siege && m.alert < now && m.stun < now && m.ground && !ps.some(p => Math.abs(p.x - m.x) < 640 && Math.abs(p.y - m.y) < 260)) continue; // nobody close enough to matter: sleep
    for (const p of ps) if (p.ride && Math.abs(p.x - p.px) > 17 && !m.owner && Math.abs(p.x - m.x) < 44 && Math.abs(p.y - m.y) < 34 && now > m.stun) { m.hitBy = p.id; g.hitMob(g, p, m, 60, 'car', now); break; }
    if (m.hp <= 0) continue;
    const out = now < m.stun || now < m.down; let tgt: Target | undefined;
    if (!out) {
      if ((g.tick + m.id) % 2 === 0 || m.seen) { tgt = pick(g, m, k, ps, now); if (tgt) { if (!m.seen && m.alert < now && k.human && !m.owner) m.next = Math.max(m.next, now + 180); m.alert = now + 5000; m.lx = tgt.x; } m.seen = !!tgt; }
      const dx = tgt ? tgt.x - m.x : 0, near = tgt && Math.abs(dx) < (k.w + PW) / 2 + 12 && Math.abs(tgt.y - m.y) < (k.h + PH) / 2 + 4;
      if (m.wind) { m.vx = 0; if (now >= m.wind) { m.wind = 0; m.next = now + k.rate; if (k.range) fire(g, m, k, now); else if (near && tgt!.p) hurt(g, tgt!.p, k.dmg, m.x); else if (near && tgt!.m) hurtMuscle(g, tgt!.m, k.dmg); } }
      else if (tgt) {
        m.f = dx > 0 ? 1 : -1; const clear = k.range && Math.abs(dx) < k.range && sees(w, m.x, m.y - 6, tgt.x, tgt.y - 4);
        if (clear && now >= m.next) { m.wind = now + k.wind; m.aim = Math.atan2(tgt.y - 4 - (m.y - 6), dx); m.vx = 0; }
        else if (near && !k.range && now >= m.next) { if (m.t === 'cop') { if (tgt.p) g.bust(tgt.p); gone(); continue; } if (k.wind) m.wind = now + k.wind; else { m.next = now + k.rate; if (tgt.p) hurt(g, tgt.p, k.dmg, m.x); } g.fx({ k: 'mswing', m: m.id }); }
        else m.vx = (k.range && clear && Math.abs(dx) < k.range * 0.7) || Math.abs(dx) < 12 ? 0 : m.f * k.speed;
      } else if (own) { const dx2 = own.x - m.f * 0 - m.x; if (Math.abs(dx2) > 520 || Math.abs(own.y - m.y) > 170) { m.x = own.x; m.y = own.y; } else { m.vx = Math.abs(dx2) > 56 + (m.id % 3) * 22 ? Math.sign(dx2) * k.speed : 0; if (m.vx) m.f = Math.sign(m.vx); if (own.y < m.y - 40 && m.ground && Math.abs(dx2) < 90) m.vy = -430; } }
      else if (m.alert > now && k.human) { const d = m.lx - m.x; m.vx = Math.abs(d) > 14 ? Math.sign(d) * k.speed * 0.8 : 0; if (m.vx) m.f = Math.sign(d); else if (g.tick % 12 === 0) m.f = -m.f; }
      else if (now > m.turn) { m.turn = now + 1500 + Math.random() * 3000; m.f = Math.random() < 0.5 ? -1 : 1; m.vx = Math.random() < 0.5 ? 0 : m.f * k.speed * 0.35; }
    } else if (m.ground) m.vx = 0;
    const want = m.vx; if (want || m.vy || !m.ground || (g.tick + m.id) % 8 === 0) m.ground = step(w, m, k.w - 2, k.h, dt); // standing still costs nothing
    if (want && !m.vx && m.ground) {
      const tx = Math.floor((m.x + m.f * (k.w / 2 + 6)) / TILE), ty = Math.floor(m.y / TILE); let door = false;
      if (m.alert > now) for (const y of [ty, ty + 1, ty - 1]) if (at(w, tx, y) === 106) { g.set(tx, y, 0, null, null); g.fx({ k: 'break', x: tx, y, id: 106 }); door = true; }
      if (!door) { if (tgt || own || (m.alert > now && Math.random() < 0.3)) m.vy = -430; else m.f = -m.f; }
    }
    if (m.y > w.h * TILE) gone();
  }
}
// What each client draws: 0 calm, 1 alert, 2 aiming or winding up, 3 on the floor.
export const mobView = (m: Mob, now: number) => [m.id, m.t, Math.round(m.x), Math.round(m.y), m.f, Math.round(m.hp / m.max * 100), now < m.down ? 3 : m.wind ? 2 : m.alert > now ? 1 : 0, m.wind ? Math.round(m.aim * 100) / 100 : 0];
