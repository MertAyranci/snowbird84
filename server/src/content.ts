import items from '../../shared/content/items.json';
import eco from '../../shared/content/economy.json';

export interface Item {
  id: number; key: string; name: string; kind: string; hard?: number; price?: number; grow?: number; drop?: number[];
  mine?: boolean; use?: string; chill?: string; food?: number; spoil?: boolean; heat?: number; dmg?: number; range?: number;
  rate?: number; dig?: number; chop?: number; slot?: string; speed?: number; jump?: number; trunk?: number; crop?: number;
  boat?: boolean; plane?: boolean; kick?: boolean; pellets?: number; quiet?: boolean; rank?: number; perk?: string;
}
export const SEED = 1000; // item id + SEED is the seed that grows that block
export const E = eco as any;
const byId: { [id: number]: Item } = {};
for (const it of items as Item[]) {
  byId[it.id] = it;
  if (it.grow && it.kind !== 'cropseed')
    byId[it.id + SEED] = { id: it.id + SEED, key: 'seed', name: it.name + ' Seed', kind: 'seed', price: Math.ceil((it.price || 2) / 2), grow: it.grow };
}
export const item = (id: number): Item | undefined => byId[id];
const splice: { [k: string]: number } = {};
for (const [a, b, r] of E.splices) splice[Math.min(a, b) + '+' + Math.max(a, b)] = r;
export const spliceOf = (a: number, b: number): number | undefined => splice[Math.min(a, b) + '+' + Math.max(a, b)];
const sold: { [id: number]: boolean } = {};
for (const k in E.shops) for (const id of E.shops[k].sell) sold[id] = true;

// Deterministic noise, so every world agrees on today's prices without sharing state.
export function noise(seed: string): number {
  let h = 2166136261;
  for (let i = 0; i < seed.length; i++) { h ^= seed.charCodeAt(i); h = Math.imul(h, 16777619); }
  h ^= h >>> 15; h = Math.imul(h, 2246822507); h ^= h >>> 13; h = Math.imul(h, 3266489909); h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}
export const gameDay = (now: number) => Math.floor(now / E.dayMs);
export function sellPrice(id: number, now: number): number {
  const it = item(id)!; const demand = 0.8 + 0.45 * noise('d' + gameDay(now) + ':' + id);
  return Math.max(1, Math.floor((it.price || 1) * demand * (sold[id] ? 0.6 : 1)));
}
export function smugglePrice(id: number, now: number, side: 'buy' | 'sell'): number {
  const row = E.smuggle.find((r: any) => r.item === id); if (!row || !row[side]) return 0;
  const slot = Math.floor(now / 600000);
  return Math.round(row[side] * (0.85 + 0.3 * noise(side + slot + ':' + id)));
}
export const rankOf = (respect: number): number => { let r = 0; for (let k = 0; k < E.ranks.length; k++) if (respect >= E.ranks[k][0]) r = k; return r; };
