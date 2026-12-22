import { E } from './content';
import { fresh, readDoc, writeDoc, SYS } from './store';

// Finds or creates the one live match for a world. The lock object is written with a version check.
function matchFor(nk: nkruntime.Nakama, world: string): string {
  for (let k = 0; k < 4; k++) {
    const r = nk.storageRead([{ collection: 'world_lock', key: world, userId: SYS }]);
    if (r.length) { const id = (r[0].value as any).id; let m = null; try { m = nk.matchGet(id); } catch (_) { /* gone */ } if (m) return id; }
    const id = nk.matchCreate('world', { world });
    try { nk.storageWrite([{ collection: 'world_lock', key: world, userId: SYS, value: { id }, version: r.length ? r[0].version : '*', permissionRead: 0, permissionWrite: 0 }]); return id; }
    catch (_) { try { nk.matchSignal(id, '{"k":"abort"}'); } catch (e) { /* closing */ } }
  }
  throw new Error('world busy');
}
// Moves the caller's session to the world saved in their document. The client never picks the world here.
export function rpcEnterWorld(ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const uid = ctx.userId; if (!uid) throw new Error('no user');
  let cur = readDoc(nk, uid);
  if (cur && cur.doc.active) {
    try { if (nk.matchGet(cur.doc.active)) nk.matchSignal(cur.doc.active, JSON.stringify({ k: 'release', id: uid })); } catch (_) { /* that match already ended */ }
    cur = readDoc(nk, uid);
  }
  const doc = cur ? cur.doc : fresh(ctx.username || 'Drifter');
  const id = matchFor(nk, doc.world);
  doc.active = id; writeDoc(nk, uid, doc, cur ? cur.ver : '*');
  return JSON.stringify({ match: id, world: doc.world });
}
export function rpcCity(ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const pop: { [k: string]: number } = {}; let online = 0;
  for (const m of nk.matchList(100, true, null, 0, 100, '*')) { try { const b = JSON.parse(m.label || '{}'); pop[b.world] = (pop[b.world] || 0) + (b.n || 0); online += b.n || 0; } catch (_) { /* skip */ } }
  const top = (id: string) => { try { return (nk.leaderboardRecordsList(id, [], 10).records || []).map(r => ({ name: r.username, v: Number(r.score) })); } catch (_) { return []; } };
  const turf: any = {}; for (const r of nk.storageRead(Object.keys(E.zones).map(z => ({ collection: 'turf', key: z, userId: SYS })))) turf[r.key] = (r.value as any).by;
  const hits: any = {}; for (const h in E.hits) hits[h] = top('hit_' + h).slice(0, 3);
  return JSON.stringify({ pop, online, rich: top('networth'), wanted: top('respect'), run: top('run').slice(0, 5), hits, turf, zones: Object.keys(E.zones) });
}
export function setup(ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama) {
  nk.leaderboardCreate('networth', true, 'descending' as any, 'set' as any);
  for (const b of ['respect', 'run'].concat(Object.keys(E.hits).map(h => 'hit_' + h))) nk.leaderboardCreate(b, true, 'descending' as any, (b === 'respect' ? 'set' : 'best') as any);
  l.info('Snowbird module ready');
}
