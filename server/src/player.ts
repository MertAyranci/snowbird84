import { E, item, gameDay } from './content';
import { Stack } from './world';

export interface Look { g: number; hair: number; skin: number; }
export interface CrewTag { id: string; name: string; color: string; }
export interface Doc { // the persisted player document
  v: number; name: string; look?: Look; cash: number; dirty: number; hp: number; heat: number; inv: Stack[]; trunk: Stack[];
  wear: { [slot: string]: number }; savings: number; savedDay: number; world: string; lastZone: string; respect: number; crew?: CrewTag; guards: number; payroll: number;
  tut: number; tutN: number; stats: { [k: string]: number }; best: { [hit: string]: number }; active?: string; lots: string[];
}
export interface Run { at: number; rows: number[][]; hist: number[][]; next: number; hits: number; bags: number; }
export interface Player extends Doc {
  id: string; sid: string; pres: nkruntime.Presence; ver: string; x: number; y: number; px: number; f: number; a: string; hold: number; ride: number; lastMove: number;
  slack: number; lastHit: number; lastPunch: number; lastMelee: number; lastChat: number; lastEat: number; chill?: string; dirtySelf: boolean; trade?: number; duel?: string; duelStake?: number; ask: { [k: string]: any };
  coolAt: number; hpAt: number; tok: number; safe: number; combo: number; comboAt: number; shots: number; job: { kills: number; deaths: number; score: number; top: number }; run?: Run; runAt: number;
}
export const INV = 32, STACK = 200, VERSION = 2;

export function fresh(name: string): Doc {
  return {
    v: VERSION, name, cash: E.start.cash, dirty: 0, hp: 100, heat: 0, inv: E.start.items.map((r: number[]) => ({ i: r[0], n: r[1] })), trunk: [], wear: { top: 222 },
    savings: 0, savedDay: gameDay(Date.now()), world: 'OCEANDRIVE', lastZone: 'OCEANDRIVE', respect: 0, guards: 0, payroll: 0, tut: 0, tutN: 0, stats: {}, best: {}, lots: [],
  };
}
// Brings a player saved by an older version up to date. Items that left the game are paid out in cash.
const GONE: { [id: number]: number } = { 150: 3, 152: 5, 160: 8, 162: 12, 176: 28 };
export function migrate(d: any): Doc {
  if (d.v === VERSION) return d;
  let cash = d.bounty || 0; for (const t of d.term || []) cash += t.amt;
  for (const k of ['inv', 'trunk']) d[k] = (d[k] || []).filter((s: Stack) => { delete s.x; if (item(s.i)) return true; cash += (GONE[s.i] || 1) * s.n; return false; });
  d.cash += cash; for (const k of ['bounty', 'term', 'energy', 'cool', 'ate', 'risk', 'job']) delete d[k];
  d.respect = 0; d.guards = 0; d.payroll = 0; d.best = {}; d.tut = 0; d.tutN = 0; d.v = VERSION; addTo(d.inv, INV, 208, 1); return d;
}
const FIELDS = ['v', 'name', 'look', 'cash', 'dirty', 'hp', 'heat', 'inv', 'trunk', 'wear', 'savings', 'savedDay', 'world', 'lastZone', 'respect', 'crew', 'guards', 'payroll', 'tut', 'tutN', 'stats', 'best', 'active', 'lots'];
export function toDoc(p: Player): Doc { const o: any = {}; for (const k of FIELDS) if ((p as any)[k] !== undefined) o[k] = (p as any)[k]; return o; }

export function countIn(inv: Stack[], id: number): number { let n = 0; for (const s of inv) if (s.i === id) n += s.n; return n; }
// All or nothing.
export function addTo(inv: Stack[], cap: number, id: number, n: number): boolean {
  if (n <= 0) return true; if (!item(id)) return false;
  let free = (cap - inv.length) * STACK; for (const s of inv) if (s.i === id) free += STACK - s.n;
  if (free < n) return false;
  for (const s of inv) if (n > 0 && s.i === id) { const k = Math.min(n, STACK - s.n); s.n += k; n -= k; }
  while (n > 0) { const k = Math.min(n, STACK); inv.push({ i: id, n: k }); n -= k; }
  return true;
}
export function takeFrom(inv: Stack[], id: number, n: number): boolean {
  if (n <= 0 || countIn(inv, id) < n) return false;
  for (let k = inv.length - 1; k >= 0 && n > 0; k--) if (inv[k].i === id) { const t = Math.min(n, inv[k].n); inv[k].n -= t; n -= t; if (!inv[k].n) inv.splice(k, 1); }
  return true;
}
export function trunkCap(p: Doc): number { let c = 0; for (const s of p.inv) { const t = item(s.i)!.trunk || 0; if (t > c) c = t; } return c; }
// Bank interest is applied when the player shows up, for every game day that passed.
export function interest(p: Doc, now: number) {
  const d = gameDay(now), days = Math.min(60, d - p.savedDay);
  if (days > 0 && p.savings > 0) p.savings = Math.floor(p.savings * Math.pow(1 + E.bank.savingsPerDay, days));
  p.savedDay = d;
}
export const look = (p: Player) => ({ id: p.id, name: p.name, look: p.look, wear: p.wear, hold: p.hold, ride: p.ride, x: Math.round(p.x), y: Math.round(p.y), crew: p.crew || 0 });
export const mask = (p: Player, id: number) => p.wear.mask === id;
