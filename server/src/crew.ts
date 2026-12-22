// Crews live in their own stored object. Money moves in the same transaction as the player who moves it.
import { E } from './content';
import { CrewTag, Player, look } from './player';
import { SYS, plain } from './store';
import { S } from './protocol';
import type { Game } from './match';

interface Crew { id: string; name: string; color: string; boss: string; bank: number; members: { id: string; name: string }[]; }
const COLORS = ['ff3fa4', '2ee6ff', 'ffd23f', '7dff8a', 'ff7a3f', 'b07bff', 'ff4a4a', 'f4f0ff'];
function read(g: Game, id: string): { c: Crew; ver: string } | null { const r = g.nk.storageRead([{ collection: 'crew', key: id, userId: SYS }]); return r.length ? { c: plain(r[0].value), ver: r[0].version } : null; }
const op = (c: Crew, ver: string): nkruntime.StorageWriteRequest => ({ collection: 'crew', key: c.id, userId: SYS, value: c as any, version: ver, permissionRead: 0, permissionWrite: 0 });
const tag = (c: Crew): CrewTag => ({ id: c.id, name: c.name, color: c.color });
// Applies a change to the crew and the player together, or to neither.
function tx(g: Game, p: Player, c: Crew, ver: string, change: () => void): boolean {
  const was = { cash: p.cash, dirty: p.dirty, crew: p.crew }; change(); if (g.save(undefined, [op(c, ver)])) { p.dirtySelf = true; return true; }
  Object.assign(p, was); if (!was.crew) delete p.crew; g.toast(p, 'Somebody else was at the table. Try again.', true); return false;
}
const done = (g: Game, p: Player) => { p.dirtySelf = true; g.send(S.LOOK, look(p)); };
export function checkCrew(g: Game, p: Player) { if (!p.crew) return; const r = read(g, p.crew.id); if (!r || !r.c.members.some(m => m.id === p.id)) delete p.crew; else p.crew = tag(r.c); }
export function crewUi(g: Game, p: Player) {
  if (!p.crew) return g.ui(p, { kind: 'crew', none: true, price: E.crew.price, colors: COLORS }); const r = read(g, p.crew.id); if (!r) { delete p.crew; return crewUi(g, p); }
  g.ui(p, { kind: 'crew', name: r.c.name, color: r.c.color, bank: r.c.bank, boss: r.c.boss === p.id, bossId: r.c.boss, members: r.c.members, me: p.id, max: E.crew.max });
}
export function crewAct(g: Game, p: Player, q: any) {
  const n = typeof q.n === 'number' && Math.floor(q.n) === q.n && q.n > 0 && q.n < 1e9 ? q.n : 0;
  if (q.op === 'create') {
    if (p.crew) return; const name = ('' + (q.name || '')).replace(/[^A-Za-z0-9 '&-]/g, '').replace(/ +/g, ' ').trim().slice(0, 18), id = name.toUpperCase().replace(/[^A-Z0-9]/g, ''), color = COLORS.indexOf(q.color) >= 0 ? q.color : COLORS[0]; if (id.length < 3) return g.toast(p, 'Crew names need at least three letters.', true);
    if (p.cash < E.crew.price) return g.toast(p, `Setting up costs $${E.crew.price} in clean cash.`, true); const old = read(g, id); if (old && old.c.members.length) return g.toast(p, 'That name is taken.', true);
    const c: Crew = { id, name, color, boss: p.id, bank: 0, members: [{ id: p.id, name: p.name }] }; if (!tx(g, p, c, old ? old.ver : '*', () => { p.cash -= E.crew.price; p.crew = tag(c); })) return;
    done(g, p); g.bump(p, 'crew', 1); g.headline(`A new name is being sprayed on walls: ${name}.`); g.say(`${p.name} founded ${name}.`); return crewUi(g, p);
  }
  if (!p.crew) return; const r = read(g, p.crew.id); if (!r) return; const c = r.c, boss = c.boss === p.id;
  if (q.op === 'in' && n && p.dirty >= n) { if (tx(g, p, c, r.ver, () => { p.dirty -= n; c.bank += n; })) tell(g, c, `${p.name} put $${n} in the crew safe.`, p.id); }
  else if (q.op === 'out' && n) { if (!boss) return g.toast(p, 'Only the boss opens the crew safe.', true); if (c.bank < n) return g.toast(p, 'The safe does not hold that much.', true); tx(g, p, c, r.ver, () => { c.bank -= n; p.dirty += n; }); }
  else if (q.op === 'kick' && boss && q.id !== p.id) { c.members = c.members.filter(m => m.id !== q.id); if (!tx(g, p, c, r.ver, () => { /* only the crew changes */ })) return; const o = g.players[q.id]; if (o && o.crew && o.crew.id === c.id) { delete o.crew; done(g, o); g.toast(o, `You are out of ${c.name}.`, true); } }
  else if (q.op === 'leave') { c.members = c.members.filter(m => m.id !== p.id); if (boss && c.members.length) c.boss = c.members[0].id; const pay = c.members.length ? 0 : c.bank; if (!c.members.length) c.bank = 0; if (tx(g, p, c, r.ver, () => { p.dirty += pay; delete p.crew; })) { done(g, p); tell(g, c, `${p.name} walked away from the crew.`, p.id); } }
  crewUi(g, p);
}
export function joinCrew(g: Game, p: Player, from: Player): void {
  if (p.crew || !from.crew) return; const r = read(g, from.crew.id); if (!r || !r.c.members.some(m => m.id === from.id)) return; if (r.c.members.length >= E.crew.max) return g.toast(p, 'That crew is full.', true);
  r.c.members.push({ id: p.id, name: p.name }); if (tx(g, p, r.c, r.ver, () => { p.crew = tag(r.c); })) { done(g, p); g.bump(p, 'crew', 1); tell(g, r.c, `${p.name} is in.`, ''); }
}
function tell(g: Game, c: Crew, t: string, but: string, name = '') { for (const m of c.members) if (m.id !== but) try { g.nk.notificationSend(m.id, 'crew', { t, name }, 10, null, false); } catch (_) { /* offline */ } }
export function crewChat(g: Game, p: Player, t: string) { const r = p.crew && read(g, p.crew.id); if (!r) return g.toast(p, 'You are not in a crew.', true); tell(g, r.c, t, '', p.name); }
