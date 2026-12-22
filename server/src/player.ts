import { E, item, gameDay } from './content';
import { Stack } from './world';

export interface Look { g: number; hair: number; skin: number; style: string; }
export interface Doc { // the persisted player document
  name: string; look?: Look; cash: number; dirty: number; energy: number; cool: number; hp: number; heat: number; inv: Stack[]; trunk: Stack[];
  wear: { [slot: string]: number }; savings: number; term: { amt: number; due: number }[]; savedDay: number; world: string; lastZone: string;
  bounty: number; tut: number; tutN: number; job?: { i: number; n: number; pay: number }; stats: { [k: string]: number }; ate: number[]; risk: number; active?: string; lots: string[];
}
export interface Player extends Doc {
  id: string; sid: string; pres: nkruntime.Presence; ver: string; x: number; y: number; f: number; a: string; hold: number; ride: number; lastMove: number;
  slack: number; lastHit: number; lastPunch: number; lastChat: number; chill?: string; dirtySelf: boolean; trade?: number; duel?: string; duelStake?: number; ask: { [k: string]: any };
  energyAt: number; coolAt: number; hpAt: number; tok: number;
}
export const INV = 32, STACK = 200;

export function fresh(name: string): Doc {
  return {
    name, cash: E.start.cash, dirty: 0, energy: 100, cool: 80, hp: 100, heat: 0, inv: E.start.items.map((r: number[]) => ({ i: r[0], n: r[1] })), trunk: [], wear: { top: 222 },
    savings: 0, term: [], savedDay: gameDay(Date.now()), world: 'OCEANDRIVE', lastZone: 'OCEANDRIVE', bounty: 0, tut: 0, tutN: 0, stats: {}, ate: [], risk: 0, lots: [],
  };
}
const FIELDS = ['name', 'look', 'cash', 'dirty', 'energy', 'cool', 'hp', 'heat', 'inv', 'trunk', 'wear', 'savings', 'term', 'savedDay', 'world', 'lastZone', 'bounty', 'tut', 'tutN', 'job', 'stats', 'ate', 'risk', 'active', 'lots'];
export function toDoc(p: Player): Doc { const o: any = {}; for (const k of FIELDS) if ((p as any)[k] !== undefined) o[k] = (p as any)[k]; return o; }

export function countIn(inv: Stack[], id: number): number { let n = 0; for (const s of inv) if (s.i === id) n += s.n; return n; }
export function room(inv: Stack[], cap: number, id: number): number { let n = (cap - inv.length) * STACK; for (const s of inv) if (s.i === id && !s.x) n += STACK - s.n; return Math.max(0, n); }
// All or nothing.
export function addTo(inv: Stack[], cap: number, id: number, n: number, x?: number): boolean {
  if (n <= 0) return true; const it = item(id); if (!it) return false;
  const exp = it.spoil ? (x || gameDay(Date.now()) + 3) : undefined;
  let free = (cap - inv.length) * STACK; for (const s of inv) if (s.i === id && s.x === exp) free += STACK - s.n;
  if (free < n) return false;
  for (const s of inv) if (n > 0 && s.i === id && s.x === exp) { const k = Math.min(n, STACK - s.n); s.n += k; n -= k; }
  while (n > 0) { const k = Math.min(n, STACK); inv.push(exp ? { i: id, n: k, x: exp } : { i: id, n: k }); n -= k; }
  return true;
}
export function takeFrom(inv: Stack[], id: number, n: number): boolean {
  if (n <= 0 || countIn(inv, id) < n) return false;
  for (let k = inv.length - 1; k >= 0 && n > 0; k--) if (inv[k].i === id) { const t = Math.min(n, inv[k].n); inv[k].n -= t; n -= t; if (!inv[k].n) inv.splice(k, 1); }
  return true;
}
export function spoil(p: Doc, now: number): number { const d = gameDay(now); let n = 0; for (const list of [p.inv, p.trunk]) for (let k = list.length - 1; k >= 0; k--) if (list[k].x && list[k].x! <= d) { n += list[k].n; list.splice(k, 1); } return n; }
export function trunkCap(p: Doc): number { let c = 0; for (const s of p.inv) { const t = item(s.i)!.trunk || 0; if (t > c) c = t; } return c; }
// Bank interest is applied when the player shows up, for every game day that passed.
export function interest(p: Doc, now: number) {
  const d = gameDay(now), days = Math.min(60, d - p.savedDay);
  if (days > 0 && p.savings > 0) p.savings = Math.floor(p.savings * Math.pow(1 + E.bank.savingsPerDay, days));
  p.savedDay = d;
}
export const look = (p: Player) => ({ id: p.id, name: p.name, look: p.look, wear: p.wear, hold: p.hold, ride: p.ride, x: Math.round(p.x), y: Math.round(p.y) });
