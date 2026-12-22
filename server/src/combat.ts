// Violence. Every blow, bullet and kill is resolved here from server state.
import { E, item } from './content';
import { Player, countIn, look, mask } from './player';
import { PH, S, TILE } from './protocol';
import { KIND, Mob, contraband, noise, sees } from './mobs';
import { rankOf } from './content';
import type { Game } from './match';

const COMBO_MS = 5000;
const POINTS: { [how: string]: number } = { fist: 200, melee: 200, gun: 100, execute: 400, throw: 300, car: 250, muscle: 0 };

export const foes = (g: Game, p: Player, q: Player, now: number) => p !== q && !q.run && (p.duel === q.id || (!!g.zone().pvp && !p.duel && !q.duel && q.safe < now && !(p.crew && q.crew && p.crew.id === q.crew.id)));
export function heat(p: Player, n: number, now: number) { p.heat = Math.min(100, p.heat + n * (p.payroll > now ? 0.4 : 1)); p.dirtySelf = true; }
export function respect(g: Game, p: Player, n: number) {
  const was = rankOf(p.respect); p.respect += n; p.dirtySelf = true; const is = rankOf(p.respect);
  if (is > was) { g.ui(p, { kind: 'rankup', rank: E.ranks[is][1] }); g.say(`${p.name} is now known as ${E.ranks[is][1]}.`); if (is >= 3) g.headline(`Sources call ${p.name} the new ${E.ranks[is][1].toLowerCase()} on the street.`); }
}
export function hurt(g: Game, p: Player, n: number, fromX: number, by?: Player) {
  const now = Date.now(); if (p.safe > now || p.run || p.hp <= 0) return; if (mask(p, 294)) n = Math.round(n * 0.7);
  p.hp = Math.max(0, p.hp - n); p.lastHit = now; p.chill = undefined; p.dirtySelf = true; g.fx({ k: 'hurt', id: p.id, x: Math.round(p.x), y: Math.round(p.y), n, f: p.x > fromX ? 1 : -1 });
  if (p.hp <= 0) die(g, p, by);
}
export function die(g: Game, p: Player, by?: Player) {
  const now = Date.now(); let lost = 0; g.fx({ k: 'die', id: p.id, x: Math.round(p.x), y: Math.round(p.y), f: p.f, by: by ? by.name : '' }); g.failSiege(p);
  if (g.hit) p.job.deaths++;
  else {
    lost = Math.floor(p.dirty * 0.25); p.dirty -= lost;
    for (const s of p.inv.slice()) if (item(s.i)!.kind === 'contraband') { const n = Math.ceil(s.n / 2), i = s.i; if (g.take(p, i, n)) g.drop(i, n, p.x, p.y); }
    if (by) { by.dirty += lost; respect(g, by, 8); g.bump(by, 'murders', 1); g.say(`${by.name} put ${p.name} on the pavement.`); if (lost >= 500) g.headline(`${p.name} was found in ${g.w.title} without a wallet. Witnesses saw nothing.`); }
  }
  p.combo = 0; p.hp = 100; p.ride = 0; p.safe = now + 2500; g.endTrade(p, 'The trade was called off.'); g.spawnAt(p); g.send(S.LOOK, look(p));
  if (!g.hit) g.toast(p, lost ? `You wake up at County General, $${lost} of dirty cash lighter.` : 'You wake up at County General.', true);
}
export function duelHit(g: Game, p: Player, foe: Player, dmg: number) {
  foe.hp -= dmg; foe.dirtySelf = true; foe.lastHit = Date.now(); g.fx({ k: 'hurt', id: foe.id, x: foe.x, y: foe.y, n: dmg, f: foe.x > p.x ? 1 : -1 }); if (foe.hp <= 0) g.endDuel(p, foe);
}
const strike = (g: Game, p: Player, q: Player, dmg: number) => p.duel === q.id ? duelHit(g, p, q, dmg) : hurt(g, q, Math.round(dmg * 0.6), p.x, p);

export function hitMob(g: Game, p: Player, m: Mob, dmg: number, how: string, now: number) {
  if (m.hp <= 0) return; const k = KIND[m.t], floor = now < m.down; m.alert = now + 6000; m.lx = p.x; m.hitBy = p.id;
  if (floor && (how === 'melee' || how === 'fist')) { dmg = 999; how = 'execute'; }
  m.hp -= dmg; if (m.t !== 'boss' && m.t !== 'heavy') m.wind = 0; if (dmg < 900) g.fx({ k: 'dmg', x: Math.round(m.x), y: Math.round(m.y - 16), n: dmg });
  m.vx = (m.x > p.x ? 1 : -1) * 150; if (m.t !== 'boss') { m.vy = -140; m.stun = now + (how === 'gun' ? 120 : 380); }
  if (how === 'throw' || (how === 'fist' && k.human && m.t !== 'boss')) { m.down = now + (m.t === 'heavy' ? 900 : 2600); m.stun = m.down; m.wind = 0; }
  if (m.t === 'cop' || m.t === 'vice') heat(p, 10, now);
  if (m.hp <= 0) killMob(g, p, m, how, now);
}
export function killMob(g: Game, p: Player | undefined, m: Mob, how: string, now: number) {
  const i = g.mobs.indexOf(m); if (i < 0) return; g.mobs.splice(i, 1); m.hp = 0; const k = KIND[m.t]; let pts = 0;
  if (p) {
    if (how !== 'muscle') { p.combo = now - p.comboAt < COMBO_MS ? p.combo + 1 : 1; p.comboAt = now; pts = (POINTS[how] || 100) * p.combo; p.job.score += pts; p.job.top = Math.max(p.job.top, p.combo); }
    p.job.kills++; p.dirtySelf = true;
    if (k.human) {
      g.bump(p, 'kills', 1); if (how === 'gun') g.bump(p, 'gunkills', 1); respect(g, p, how === 'muscle' ? 1 : m.t === 'boss' ? 60 : m.t === 'heavy' ? 4 : 2);
      const pay = Math.round((k.pay || 0) * (0.7 + Math.random() * 0.6)); p.dirty += pay;
      if (p.combo === 6 && how !== 'muscle') g.headline(`Six found dead in ${g.w.title}. Detectives have no suspects and no appetite.`);
    }
    if (m.t === 'cop' || m.t === 'vice') { p.heat = 100; g.bump(p, 'cops', 1); } else if (k.human && !g.hit && g.zone().name && g.w.name !== 'EVERGLADES') heat(p, 6, now);
  }
  g.fx({ k: 'kill', m: m.id, x: Math.round(m.x), y: Math.round(m.y), f: p && p.x > m.x ? -1 : 1, how, by: p ? p.id : '', c: p && how !== 'muscle' ? p.combo : 0, n: pts });
  if (m.t === 'gator') g.drop(180, 1, m.x, m.y); if (m.t === 'boar') g.drop(181, 1, m.x, m.y);
  const r = Math.random(); if (m.t === 'gunman' || m.t === 'vice') { g.drop(206, 4 + Math.floor(Math.random() * 6), m.x, m.y); if (r < 0.06) g.drop(205, 1, m.x, m.y); } if (m.t === 'heavy') { g.drop(206, 12, m.x, m.y); if (r < 0.08) g.drop(212, 1, m.x, m.y); }
  if (m.t === 'thug' && r < 0.12) g.drop(r < 0.03 ? 201 : 204, 1, m.x, m.y); if (m.t === 'boss') { g.drop(182, 2, m.x, m.y); g.drop(213, r < 0.3 ? 1 : 0, m.x, m.y); }
  g.mobGone(m, p);
}
// Bare hands knock people down, blades cut through everyone in reach. Returns true when someone was hit.
export function swing(g: Game, p: Player, tx: number, now: number): boolean {
  const held = item(p.hold), armed = !!held && held.kind === 'tool' && !!held.dmg, how = armed ? 'melee' : 'fist', dmg = armed ? held!.dmg! : mask(p, 290) ? 200 : 12, side = tx >= p.x ? 1 : -1; let any = false;
  for (const m of g.mobs.slice()) if (!m.owner && Math.abs(m.x - p.x) < 64 && Math.abs(m.y - p.y) < 48 && ((m.x - p.x) * side > -14) && sees(g.w, p.x, p.y - 8, m.x, m.y - 4)) { any = true; if (now - p.lastMelee >= 230) hitMob(g, p, m, dmg, how, now); }
  for (const q of g.list()) if (foes(g, p, q, now) && Math.abs(q.x - p.x) < 60 && Math.abs(q.y - p.y) < 46 && (q.x - p.x) * side > -14 && sees(g.w, p.x, p.y - 8, q.x, q.y - 8)) { any = true; if (now - p.lastMelee >= 230) strike(g, p, q, armed ? dmg : 12); }
  if (any && now - p.lastMelee >= 230) { p.lastMelee = now; p.safe = 0; } return any;
}
export function shoot(g: Game, p: Player, a: any, now: number) {
  const w = item(p.hold); if (!w || w.kind !== 'gun' || now - p.lastPunch < (w.rate || 450) - 40 || p.run) return; if (typeof a !== 'number' || !isFinite(a)) a = p.f > 0 ? 0 : Math.PI;
  const free = mask(p, 293) && p.shots++ % 2 === 1; if (!free && !g.take(p, 206, 1)) { p.lastPunch = now; return g.toast(p, 'Click. Out of ammo.', true); }
  p.lastPunch = now; p.safe = 0; p.f = Math.cos(a) < 0 ? -1 : 1; const rays: number[][] = [];
  for (let n = 0; n < (w.pellets || 1); n++) {
    const b = a + (w.pellets ? (n / (w.pellets - 1) - 0.5) * 0.34 : (Math.random() - 0.5) * (w.rate! < 200 ? 0.09 : 0.02));
    const r = g.ray(p.x, p.y - 6, b, w.range! * TILE, { mobs: m => !m.owner, players: q => foes(g, p, q, now) }); rays.push([Math.round(b * 1000) / 1000, Math.round(r.d)]);
    if (r.m) hitMob(g, p, r.m, w.dmg!, 'gun', now); else if (r.p) strike(g, p, r.p, w.dmg!); else if (r.t !== undefined && g.w.fg[r.t] === 106) { g.set(r.t % g.w.w, Math.floor(r.t / g.w.w), 0, null, null); g.fx({ k: 'break', x: r.t % g.w.w, y: Math.floor(r.t / g.w.w), id: 106 }); }
  }
  g.fx({ k: 'shot', id: p.id, x: Math.round(p.x), y: Math.round(p.y - 6), r: rays, w: p.hold }); if (!w.quiet) { noise(g, p.x, p.y, 460, now); if (g.w.zone && !g.hit && g.w.name !== 'EVERGLADES') heat(p, 2.5, now); }
}
export function fling(g: Game, p: Player, a: any, now: number) {
  const id = p.hold, w = item(id); if (!w || (w.kind !== 'tool' && w.kind !== 'gun') || now - p.lastPunch < 300 || p.run || typeof a !== 'number' || !isFinite(a) || !g.take(p, id, 1)) return;
  p.lastPunch = now; p.safe = 0; const r = g.ray(p.x, p.y - 6, a, 9 * TILE, { mobs: m => !m.owner, players: q => foes(g, p, q, now) }), d = Math.max(0, r.d - 14);
  g.fx({ k: 'throw', id: p.id, i: id, x: Math.round(p.x), y: Math.round(p.y - 6), a, d: Math.round(d) }); if (r.m) hitMob(g, p, r.m, w.kind === 'tool' && w.dmg && w.dmg >= 50 ? w.dmg : 14, 'throw', now); else if (r.p) strike(g, p, r.p, 25);
  g.drop(id, 1, p.x + Math.cos(a) * d, p.y - 6 + Math.sin(a) * d, true);
}
