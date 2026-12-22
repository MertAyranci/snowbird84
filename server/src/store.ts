import { World, generate, rle, unrle } from './world';
import { Doc, fresh, migrate } from './player';
import { E, item } from './content';
export const SYS = '00000000-0000-0000-0000-000000000000';

// Values read from storage are views on database memory. Work on a plain copy, or changes to nested lists get lost.
export const plain = (v: any): any => JSON.parse(JSON.stringify(v));
export function readDoc(nk: nkruntime.Nakama, uid: string): { doc: Doc; ver: string } | null {
  const r = nk.storageRead([{ collection: 'player', key: 'state', userId: uid }]);
  return r.length ? { doc: migrate(plain(r[0].value)), ver: r[0].version } : null;
}
export function writeDoc(nk: nkruntime.Nakama, uid: string, doc: Doc, ver: string): string {
  return nk.storageWrite([{ collection: 'player', key: 'state', userId: uid, value: doc as any, version: ver, permissionRead: 0, permissionWrite: 0 }])[0].version;
}
export function loadWorld(nk: nkruntime.Nakama, name: string): { w: World; ver: string } {
  const r = nk.storageRead([{ collection: 'world', key: name, userId: SYS }]);
  if (!r.length) return { w: generate(name), ver: '*' };
  const v = plain(r[0].value), w = v as World;
  if (v.zone) { // public zones are rebuilt from code, keeping only what players left there
    const g = generate(name); g.drops = v.drops || []; g.seq = v.seq || 1; g.fronts = v.fronts || {}; g.drops = g.drops.filter(d => item(d.i));
    return { w: g, ver: r[0].version };
  }
  w.fg = unrle(v.fg); w.bg = unrle(v.bg); tidy(w, v);
  return { w, ver: r[0].version };
}
// Lots saved by an older version may hold tiles and goods that are no longer in the game.
function tidy(w: World, v: any) {
  for (const list of [w.fg, w.bg]) for (let i = 0; i < list.length; i++) if (list[i] && !item(list[i])) list[i] = 0;
  for (const i in w.meta) { const m = w.meta[i]; if (m.items) m.items = m.items.filter(s => item(s.i)); if (m.c && !item(m.c)) { delete w.meta[i]; w.fg[+i] = 0; } }
  w.drops = w.drops.filter(d => item(d.i)); w.fronts = {};
  for (const s of v.vault || []) if (item(s.i)) w.drops.push({ id: w.seq++, i: s.i, n: s.n, x: w.spawn[0] * 32 + 16, y: w.spawn[1] * 32 + 12, at: Date.now() });
  delete v.vault; delete v.deals;
}
export const isHit = (name: string) => !!E.hits[name];
export function worldOp(w: World, ver: string): nkruntime.StorageWriteRequest {
  const value: any = w.zone ? { zone: true, drops: w.drops, seq: w.seq, fronts: w.fronts } : Object.assign({}, w, { fg: rle(w.fg), bg: rle(w.bg) });
  return { collection: 'world', key: w.name, userId: SYS, value, version: ver, permissionRead: 0, permissionWrite: 0 };
}
export function news(nk: nkruntime.Nakama, day: number, text: string) {
  for (let k = 0; k < 3; k++) try {
    const r = nk.storageRead([{ collection: 'news', key: '' + day, userId: SYS }]);
    const lines = r.length ? (r[0].value as any).lines : []; if (lines.length > 14) return; lines.push(text);
    nk.storageWrite([{ collection: 'news', key: '' + day, userId: SYS, value: { lines }, version: r.length ? r[0].version : '*', permissionRead: 0, permissionWrite: 0 }]); return;
  } catch (e) { /* another world wrote first: read again */ }
}
export { fresh };
