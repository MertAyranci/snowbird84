import { E } from './content';
import { World, at, step, solid } from './world';
import { Player, countIn } from './player';
import { PH, PW, TILE } from './protocol';
import type { Game } from './match';

export interface Mob { id: number; t: string; x: number; y: number; vx: number; vy: number; f: number; hp: number; max: number; hit: number; turn: number; tgt?: string; ground: boolean; }
const KIND: { [t: string]: { hp: number; speed: number; dmg: number; w: number; h: number; see: number } } = {
  gator: { hp: 60, speed: 70, dmg: 14, w: 44, h: 20, see: 170 }, boar: { hp: 34, speed: 95, dmg: 8, w: 32, h: 24, see: 120 },
  goon: { hp: 80, speed: 105, dmg: 12, w: 20, h: 40, see: 260 }, cop: { hp: 120, speed: 128, dmg: 0, w: 20, h: 40, see: 900 },
};
const QUOTA: { [z: string]: [string, number][] } = { EVERGLADES: [['gator', 7], ['boar', 6]], PORT: [['goon', 2]], KEYS: [['gator', 2], ['goon', 2]] };
export const POLICED = ['OCEANDRIVE', 'DOWNTOWN', 'LITTLEHAVANA', 'PORT', 'KEYS'];
export const contraband = (p: Player) => countIn(p.inv, 182) + countIn(p.inv, 183) + countIn(p.inv, 184);

function spawn(g: Game, t: string, x: number, tgt?: string) {
  const w = g.w, k = KIND[t]; let y = w.spawn[1] - 8; if (y < 0) y = 0;
  while (y < w.h && !solid(at(w, x, y))) { if (at(w, x, y) === 13) return; y++; }
  if (Math.abs(y - w.spawn[1]) > 4) return;
  g.mobs.push({ id: g.w.seq++, t, x: x * TILE + 16, y: y * TILE - k.h / 2 - 0.1, vx: 0, vy: 0, f: 1, hp: k.hp, max: k.hp, hit: 0, turn: 0, tgt, ground: true });
}
export function mobTick(g: Game, now: number) {
  const w = g.w, ps = g.list(), dt = 0.1;
  if (g.tick % 40 === 0 && ps.length) {
    for (const [t, n] of QUOTA[w.name] || []) if (g.mobs.filter(m => m.t === t).length < n) { const x = 4 + Math.floor(Math.random() * (w.w - 8)); if (Math.abs(x - w.spawn[0]) > 10) spawn(g, t, x); }
    if (POLICED.indexOf(w.name) >= 0) for (const p of ps) { const want = p.heat >= 60 ? 2 : p.heat >= 25 ? 1 : 0; if (g.mobs.filter(m => m.tgt === p.id && m.t === 'cop').length < want) spawn(g, 'cop', Math.max(2, Math.min(w.w - 3, Math.floor(p.x / TILE) + (Math.random() < 0.5 ? -14 : 14))), p.id); }
  }
  for (let q = g.mobs.length - 1; q >= 0; q--) {
    const m = g.mobs[q], k = KIND[m.t];
    let tgt: Player | undefined;
    if (m.t === 'cop') { tgt = g.players[m.tgt!]; if (!tgt || tgt.heat < 15) { g.mobs.splice(q, 1); continue; } }
    else { let best = k.see; for (const p of ps) { if (p.hp <= 0 || (m.t === 'goon' && !contraband(p))) continue; const d = Math.abs(p.x - m.x); if (d < best && Math.abs(p.y - m.y) < 90) { best = d; tgt = p; } } }
    if (now - m.hit > 350) {
      if (tgt) { m.f = tgt.x > m.x ? 1 : -1; m.vx = Math.abs(tgt.x - m.x) > 8 ? m.f * k.speed * (m.t === 'cop' && tgt.heat >= 60 ? 1.15 : 1) : 0; }
      else { if (now > m.turn) { m.turn = now + 1500 + Math.random() * 3000; m.f = Math.random() < 0.5 ? -1 : 1; m.vx = Math.random() < 0.5 ? 0 : m.f * k.speed * 0.4; } }
    }
    const want = m.vx; m.ground = step(w, m, k.w - 2, k.h, dt);
    if (want && !m.vx && m.ground) { if (tgt || Math.random() < 0.3) m.vy = -430; else m.f = -m.f; }
    if (m.y > w.h * TILE) { g.mobs.splice(q, 1); continue; }
    if (!tgt || Math.abs(tgt.x - m.x) > (k.w + PW) / 2 + 6 || Math.abs(tgt.y - m.y) > (k.h + PH) / 2) continue;
    if (m.t === 'cop') { g.bust(tgt); g.mobs.splice(q, 1); }
    else if (now - m.hit > 900) { m.hit = now; g.hurt(tgt, k.dmg, m.x); }
  }
}
export function mobHit(g: Game, p: Player, m: Mob, dmg: number, now: number) {
  m.hp -= dmg; m.hit = now; m.vx = (m.x > p.x ? 1 : -1) * 150; m.vy = -160; g.fx({ k: 'dmg', x: m.x, y: m.y - 16, n: dmg });
  if (m.t === 'cop') { p.heat = Math.min(100, p.heat + 10); p.dirtySelf = true; }
  if (m.hp > 0) return;
  g.mobs.splice(g.mobs.indexOf(m), 1);
  const b = E.bounties[m.t] || 0; if (b) { p.bounty += b; g.bump(p, 'hunt', 1); g.toast(p, `Bounty of $${b} is waiting at the courthouse.`); }
  if (m.t === 'gator') g.drop(180, 1, m.x, m.y); if (m.t === 'boar') g.drop(181, 1, m.x, m.y);
  if (m.t === 'goon' && Math.random() < 0.5) g.drop(Math.random() < 0.15 ? 182 : 184, 1, m.x, m.y);
  if (m.t === 'cop') p.heat = 100;
  p.dirtySelf = true;
}
