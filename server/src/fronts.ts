// Rackets: every shop in the city is a front that can be taken, stocked, guarded and lost.
import { E, item, rankOf } from './content';
import { Player, addTo, countIn } from './player';
import { Front, Stack } from './world';
import { SYS, news } from './store';
import { spawn } from './mobs';
import { respect } from './combat';
import type { Game } from './match';

export const side = (p: Player) => p.crew ? { own: p.crew.id, name: p.crew.name, color: p.crew.color } : { own: p.id, name: p.name, color: 'ffd76e' };
export const mine = (p: Player, f?: Front) => !!f && (f.own === p.id || (!!p.crew && f.own === p.crew.id));
export const frontName = (g: Game, use: string) => use.indexOf('shop:') === 0 ? E.shops[use.slice(5)].title : ({ bank: 'Biscayne Savings & Loan', launder: 'Suds Coin Laundry', news: 'the Newsstand' } as any)[use] || use;

// Income since the last visit. Stock sells itself at one unit a minute for more than the port pays.
export function due(f: Front, use: string, now: number): { pay: number; left: Stack[]; sold: number; full: boolean } {
  const min = Math.max(0, Math.min(E.front.capMin, (now - f.at) / 60000)); let units = Math.floor(min), pay = E.fronts[use][0] * min, sold = 0; const left: Stack[] = [];
  for (const s of f.stock) { const n = Math.min(units, s.n); units -= n; sold += n; pay += n * item(s.i)!.price! * E.front.stockBonus; if (s.n > n) left.push({ i: s.i, n: s.n - n }); }
  return { pay: Math.floor(pay), left, sold, full: min >= E.front.capMin };
}
export function frontUi(g: Game, p: Player, use: string, now: number) {
  const f = g.w.fronts[use], own = mine(p, f), d = f ? due(f, use, now) : null;
  g.ui(p, { kind: 'front', use, title: frontName(g, use), owner: f ? f.name : '', color: f ? f.color : '', mine: own, rate: E.fronts[use][0], pay: own && d ? d.pay : 0, full: own && d ? d.full : false, stock: own ? f.stock : [], guards: own ? f.guards : 0, foes: E.fronts[use][1] + (f ? f.guards : 0), grace: f ? Math.max(0, Math.ceil((f.grace - now) / 1000)) : 0 });
}
export function frontAct(g: Game, p: Player, q: any, now: number) {
  const use = typeof q.use === 'string' && Object.prototype.hasOwnProperty.call(E.fronts, q.use) ? q.use : ''; if (!use || !g.w.zone) return; const at = g.near(p, use); if (at < 0) return g.toast(p, 'Walk closer.', true); const f = g.w.fronts[use], own = mine(p, f);
  if (q.op === 'take') {
    if (own) return; if (g.siege) return g.toast(p, 'There is already a war on this street.', true); if (f && f.grace > now) return g.toast(p, 'Too many police around. Come back in a few minutes.', true); if (p.trade || p.duel || p.run) return;
    const n = E.fronts[use][1] + (f ? f.guards : 0), x = at % g.w.w, y = Math.floor(at / g.w.w); g.siege = { use, by: p.id, until: now + 150000 }; let made = 0;
    for (let k = 0; k < n; k++) { const s = k % 2 ? 1 : -1, t = k % 4 === 3 ? 'heavy' : k % 2 ? 'gunman' : 'thug'; if (spawn(g, t, x + s * (7 + k * 2), g.w.spawn[1], { siege: use, alert: now + 1e9, f: -s, next: now + 900 })) made++; }
    if (!made) { g.siege = undefined; return g.toast(p, 'Nobody is around to fight. Try again.', true); }
    g.say(`${p.name} is moving in on ${frontName(g, use)}.`); g.ui(p, { kind: 'close' }); return g.toast(p, `Put down all ${made} guards. You have two and a half minutes.`);
  }
  if (!own) return;
  if (q.op === 'collect') { const d = due(f, use, now); if (d.pay < 1) return g.toast(p, 'Nothing in the till yet.'); p.dirty += d.pay; f.stock = d.left; f.at = now; g.wDirty = true; g.bump(p, 'collected', d.pay); g.fx({ k: 'cash', x: p.x, y: p.y - 30, n: d.pay }); g.toast(p, `$${d.pay} from ${frontName(g, use)}${d.sold ? `, ${d.sold} units of product sold` : ''}.`); }
  if (q.op === 'stock') {
    const n = Math.floor(Number(q.n)); if (E.front.stock.indexOf(q.i) < 0 || !(n > 0) || countIn(p.inv, q.i) < n) return; const d = due(f, use, now), have = d.left.reduce((a, s) => a + s.n, 0); if (have + n > E.front.stockMax) return g.toast(p, `The back room holds ${E.front.stockMax} units.`, true);
    p.dirty += d.pay; f.at = now; f.stock = d.left; g.take(p, q.i, n); addTo(f.stock, 20, q.i, n); g.wDirty = true; g.bump(p, 'stocked', n); g.toast(p, `${n} x ${item(q.i)!.name} in the back room.${d.pay ? ` You also collect $${d.pay}.` : ''}`);
  }
  if (q.op === 'guard') { if (f.guards >= E.front.maxGuards) return g.toast(p, 'No room for more guards.', true); if (!g.pay(p, E.front.guard)) return g.toast(p, `A guard costs $${E.front.guard}.`, true); f.guards++; g.wDirty = true; g.toast(p, 'One more pair of eyes on the door.'); }
  frontUi(g, p, use, now);
}
export function won(g: Game, now: number) {
  const s = g.siege!; g.siege = undefined; const p = g.players[s.by]; if (!p) return; const old = g.w.fronts[s.use], loot = old ? Math.floor(due(old, s.use, now).pay / 2) : 0, me = side(p);
  g.w.fronts[s.use] = { own: me.own, name: me.name, color: me.color, at: now, stock: [], guards: 0, grace: now + E.front.graceMs }; g.wDirty = true; p.dirty += loot; g.bump(p, 'fronts', 1); respect(g, p, 40);
  g.say(`${frontName(g, s.use)} now answers to ${me.name}.`); g.toast(p, `It is yours. ${loot ? `You find $${loot} in the till. ` : ''}Come back to collect.`); g.fx({ k: 'cash', x: p.x, y: p.y - 30, t: 'TAKEN OVER' });
  g.headline(old && old.own !== me.own ? `${me.name} pushed ${old.name} out of ${frontName(g, s.use)}. Neighbors counted the shots.` : `New management at ${frontName(g, s.use)} in ${g.w.title}.`); turf(g); g.save(); g.sendFronts();
}
// A public summary of who holds what, for the map.
export function turf(g: Game) {
  const by: { [name: string]: [number, string] } = {}; for (const k in g.w.fronts) { const f = g.w.fronts[k]; by[f.name] = [(by[f.name] ? by[f.name][0] : 0) + 1, f.color]; }
  try { g.nk.storageWrite([{ collection: 'turf', key: g.w.name, userId: SYS, value: { by }, permissionRead: 0, permissionWrite: 0 }]); } catch (_) { /* the map can wait */ }
}
