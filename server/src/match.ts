import { E, Item, SEED, gameDay, item, spliceOf } from './content';
import { C, PH, PW, S, TICK, TILE } from './protocol';
import { Meta, Stack, World, at, hits, rle, solid } from './world';
import { INV, Player, addTo, countIn, interest, look, spoil, takeFrom, toDoc } from './player';
import { loadWorld, news, readDoc, worldOp } from './store';
import { Mob, contraband, mobHit, mobTick } from './mobs';
import { weather } from './env';
import { act } from './actions';

const MAX_PLAYERS = 40, REACH = 4.6, EMPTY_TICKS = 300, SAVE_TICKS = 50;
export interface Trade { id: number; a: string; b: string; o: { [id: string]: { items: Stack[]; cash: number; ok: boolean } }; }

export class Game {
  w!: World; ver = ''; players: { [id: string]: Player } = {}; mobs: Mob[] = []; trades: { [id: number]: Trade } = {};
  dmg: { [i: string]: [number, number] } = {}; changed: { [i: number]: true } = {}; wDirty = false; dDirty = false; tick = 0; empty = 0; dead = false;
  growX = 1; nk!: nkruntime.Nakama; log!: nkruntime.Logger; d!: nkruntime.MatchDispatcher; id = '';

  list(): Player[] { return Object.keys(this.players).map(k => this.players[k]); }
  send(op: number, data: any, to?: Player) { this.d.broadcastMessage(op, JSON.stringify(data), to ? [to.pres] : null, null, true); }
  toast(p: Player, t: string, bad?: boolean) { this.send(S.TOAST, { t, bad: !!bad }, p); }
  fx(o: any) { this.send(S.FX, o); }
  say(t: string) { this.send(S.CHAT, { sys: true, t }); }
  ui(p: Player, o: any) { this.send(S.UI, o, p); }
  headline(t: string) { news(this.nk, gameDay(Date.now()), t); }
  bump(p: Player, k: string, n: number) {
    p.stats[k] = (p.stats[k] || 0) + n; const q = E.tutorial[p.tut]; p.dirtySelf = true;
    if (q && q.goal[0] === k) { p.tutN += n; if (p.tutN >= q.goal[1]) { p.cash += q.reward; p.tut++; p.tutN = 0; this.toast(p, `Done! You earned $${q.reward}.`); this.fx({ k: 'cash', x: p.x, y: p.y - 30, n: q.reward }); } }
  }
  give(p: Player, id: number, n: number): boolean { if (!addTo(p.inv, INV, id, n)) return false; p.dirtySelf = true; return true; }
  giveOrDrop(p: Player, id: number, n: number) { if (n > 0 && !this.give(p, id, n)) this.drop(id, n, p.x, p.y); }
  take(p: Player, id: number, n: number): boolean { if (!takeFrom(p.inv, id, n)) return false; p.dirtySelf = true; if (!countIn(p.inv, p.hold)) { p.hold = 0; this.send(S.LOOK, look(p)); } return true; }
  drop(i: number, n: number, x: number, y: number) {
    const w = this.w; if (w.drops.length > 250) w.drops.shift();
    w.drops.push({ id: w.seq++, i, n, x: Math.round(x + (Math.random() - 0.5) * 14), y: Math.round(y), at: Date.now() }); this.dDirty = true; this.wDirty = true;
  }
  // --- tiles -------------------------------------------------------------------------------
  set(x: number, y: number, fg: number | null, bg: number | null, meta?: Meta | null) {
    const i = y * this.w.w + x; if (fg !== null) this.w.fg[i] = fg; if (bg !== null) this.w.bg[i] = bg;
    if (meta) this.w.meta[i] = meta; else if (meta === null) delete this.w.meta[i];
    this.changed[i] = true; this.wDirty = true;
  }
  metaView(i: number): any { const m = this.w.meta[i]; if (!m) return 0; return { t: m.t, pub: m.pub, names: m.names, c: m.c, s: m.s, at: m.at }; }
  owns(p: Player) { return this.w.owner === p.id; }
  mayBuild(p: Player) { return !this.w.zone && (!this.w.owner || this.owns(p) || this.w.access.indexOf(p.name.toLowerCase()) >= 0); }
  deal(p: Player) { const now = Date.now(); return this.w.deals.find(d => d.worker === p.id && d.until > now); }
  near(p: Player, use: string): number { // index of a station the player can reach, or -1
    const cx = Math.floor(p.x / TILE), cy = Math.floor(p.y / TILE), w = this.w;
    for (let y = cy - 4; y <= cy + 4; y++) for (let x = cx - 4; x <= cx + 4; x++) { if (x < 0 || y < 0 || x >= w.w || y >= w.h) continue; const k = item(w.fg[y * w.w + x]); if (k && k.use === use) return y * w.w + x; }
    return -1;
  }
  canPass(p: Player, i: number) { const m = this.w.meta[i] || {}; return !!m.pub || this.mayBuild(p) || (m.names || []).indexOf(p.name.toLowerCase()) >= 0; }
  blocked(p: Player, x: number, y: number) {
    const w = this.w; if (hits(w, x, y, PW - 2, PH - 2)) return true;
    const tx = Math.floor(x / TILE); for (const ty of [Math.floor((y - PH / 2 + 2) / TILE), Math.floor((y + PH / 2 - 2) / TILE)]) if (at(w, tx, ty) === 101 && !this.canPass(p, ty * w.w + tx)) return true;
    return false;
  }
  // Pays a yield to the player, or splits it under a handshake deal.
  earn(p: Player, id: number, n: number) {
    const d = !this.w.zone && this.w.owner && !this.mayBuild(p) ? this.deal(p) : undefined;
    if (!d) return this.giveOrDrop(p, id, n);
    let mine = 0; for (let k = 0; k < n; k++) if (Math.random() * 100 < d.share) mine++;
    this.giveOrDrop(p, id, mine); if (n - mine > 0) { addTo(this.w.vault, 60, id, n - mine); this.wDirty = true; }
  }
  spend(p: Player, e: number): boolean { if (p.energy < e) { this.toast(p, 'You are worn out. Eat something or rest.', true); return false; } p.energy = Math.round((p.energy - e) * 10) / 10; p.dirtySelf = true; return true; }

  punch(p: Player, x: number, y: number, now: number) {
    if (now - p.lastPunch < 170) return; p.lastPunch = now;
    const w = this.w, held = item(p.hold), tx = x * TILE + 16, ty = y * TILE + 16;
    this.fx({ k: 'swing', id: p.id, x, y });
    const dmg = (held && held.kind === 'tool' && held.dmg) || 7;
    for (const m of this.mobs) if (Math.abs(m.x - p.x) < 62 && Math.abs(m.y - p.y) < 46 && (m.x - p.x) * (tx - p.x) >= -200 && Math.abs(m.x - tx) < 50) return mobHit(this, p, m, dmg, now);
    const foe = p.duel ? this.players[p.duel] : undefined;
    if (foe && Math.abs(foe.x - p.x) < 60 && Math.abs(foe.y - p.y) < 46) return this.duelHit(p, foe, dmg);
    if (x < 0 || y < 0 || x >= w.w || y >= w.h || Math.abs(tx - p.x) > REACH * TILE || Math.abs(ty - p.y) > REACH * TILE) return;
    const i = y * w.w + x, fg = w.fg[i], bg = w.bg[i], id = fg && fg !== 13 ? fg : bg, it = item(id); if (!it) return;
    if (it.kind === 'crop') return this.harvest(p, x, y, now);
    const why = this.mayBreak(p, it, x, y); if (why) { if (why !== '-') this.toast(p, why, true); return; }
    if ((it.mine || it.kind === 'tree') && p.energy < 1) { this.toast(p, 'You are worn out. Eat something or rest.', true); return; }
    const power = held ? (it.mine && held.dig) || (it.kind === 'tree' && held.chop) || 1 : 1;
    const h = this.dmg[i] && now - this.dmg[i][1] < 5000 ? this.dmg[i][0] + power : power;
    this.dmg[i] = [h, now]; this.fx({ k: 'hit', x, y, p: h / (it.hard || 1) });
    if (h >= (it.hard || 1)) { delete this.dmg[i]; this.break(p, it, x, y, id === fg, now); }
  }
  mayBreak(p: Player, it: Item, x: number, y: number): string {
    if (!it.hard) { return it.id === 105 && this.owns(p) ? '' : '-'; }
    const w = this.w;
    if (w.zone) { if (it.kind === 'tree') return ''; if (w.name === 'KEYS' && (it.mine || it.id === 3) && y > w.spawn[1] + 2 && y < w.h - 2) return ''; return 'That is city property.'; }
    if (this.mayBuild(p)) return ''; if (this.deal(p) && (it.mine || it.kind === 'tree' || it.id === 2)) return '';
    return `This lot belongs to ${w.ownerName}.`;
  }
  break(p: Player, it: Item, x: number, y: number, isFg: boolean, now: number) {
    const w = this.w, i = y * w.w + x, m = w.meta[i];
    if (it.id === 105) { w.owner = undefined; w.ownerName = undefined; w.access = []; w.deals = []; p.lots = p.lots.filter(n => n !== w.name); this.say(`${p.name} pulled the deed. This lot is up for grabs.`); this.sendOwner(); }
    if (m && m.items) for (const s of m.items) this.drop(s.i, s.n, x * TILE + 16, y * TILE + 16);
    if (m && m.amt) { p.dirty += m.amt; p.dirtySelf = true; }
    if (w.zone) w.regrow.push([i, w.fg[i], w.bg[i], now + (it.kind === 'tree' ? 240000 : 900000)]);
    if (isFg) this.set(x, y, 0, null, null); else this.set(x, y, null, 0);
    this.fx({ k: 'break', x, y, id: it.id });
    if (it.kind === 'tree') { this.spend(p, E.energy.chop); this.bump(p, 'chop', 1); } if (it.mine) { this.spend(p, E.energy.mine); this.bump(p, 'mine', 1); }
    if (it.drop) { const [id, a, b] = it.drop; this.earn(p, id, a + Math.floor(Math.random() * (b - a + 1))); if (id === 179 || id === 178) this.fx({ k: 'cash', x: x * TILE, y: y * TILE, t: item(id)!.name }); return; }
    if (it.kind === 'block' && it.mine) { if (Math.random() < 0.5) this.earn(p, it.id, 1); return; }
    if ((it.price || 0) >= 20 || !it.grow) { if (it.id > 7 || Math.random() < 0.6) this.earn(p, it.id, 1); return; }
    const r = Math.random(); if (r < 0.75) this.earn(p, it.id, 1); if (r > 0.6) this.earn(p, it.id + SEED, 1);
  }
  harvest(p: Player, x: number, y: number, now: number) {
    const w = this.w, i = y * w.w + x, m = w.meta[i] || {}, src = item(m.c || (m.s || 0) + SEED); if (!src) return this.set(x, y, 0, null, null);
    const age = this.growX * (now - (m.at || 0)) / 1000, grow = src.grow || 60;
    if (w.zone ? (m.by !== p.id && age < grow + 600) : !(this.mayBuild(p) || this.deal(p))) return this.toast(p, 'That crop belongs to someone else.', true);
    if (age < grow) return this.toast(p, `Not ripe yet: ${Math.ceil(grow - age)} seconds to go.`);
    this.set(x, y, 0, null, null); this.fx({ k: 'break', x, y, id: 141 });
    if (m.c) this.earn(p, src.crop!, 2 + Math.floor(Math.random() * 2)); else { this.earn(p, m.s!, 3 + Math.floor(Math.random() * 3)); if (Math.random() < 0.45) this.earn(p, m.s! + SEED, 1 + Math.floor(Math.random() * 2)); }
    this.bump(p, 'harvest', 1);
  }
  use(p: Player, x: number, y: number, hold: number, now: number): void {
    const w = this.w; if (x < 0 || y < 0 || x >= w.w || y >= w.h || Math.abs(x * TILE + 16 - p.x) > REACH * TILE || Math.abs(y * TILE + 16 - p.y) > REACH * TILE) return;
    const i = y * w.w + x, fg = w.fg[i], here = item(fg), it = item(hold);
    if (!it || !countIn(p.inv, hold)) return;
    const farm = this.mayBuild(p) || !!this.deal(p) || w.zone;
    if (hold === 200) {
      if ((fg !== 2 && fg !== 4) || at(w, x, y - 1) !== 0) return; if (!farm || (w.zone && fg !== 2)) return this.toast(p, w.zone ? 'Only the farm dirt can be tilled here.' : 'This is not your land.', true);
      if (!this.spend(p, E.energy.till)) return; this.set(x, y, 140, null); if (w.zone) w.regrow.push([i, 2, w.bg[i], now + 1200000]); this.bump(p, 'till', 1); return;
    }
    if (it.kind === 'cropseed') {
      if (fg === 140 && at(w, x, y - 1) === 0) return this.use(p, x, y - 1, hold, now);
      if (fg !== 0 || at(w, x, y + 1) !== 140 || !farm) return; this.take(p, hold, 1); this.set(x, y, 141, null, { c: hold, at: now, by: p.id }); this.bump(p, 'plant', 1); return;
    }
    if (!this.mayBuild(p)) return this.toast(p, w.zone ? 'You cannot build on city property. Open the map and name your own lot.' : `This lot belongs to ${w.ownerName}.`, true);
    if (it.kind === 'seed') {
      const base = hold - SEED, m = w.meta[i];
      if (fg === 142 && m && m.s) { const r = spliceOf(m.s, base); if (!r) return this.toast(p, 'Those two do not mix.', true); this.take(p, hold, 1); this.set(x, y, 142, null, { s: r, at: now, by: p.id }); this.toast(p, `Splice! It is growing into ${item(r)!.name}.`); return; }
      if (fg !== 0 || !solid(at(w, x, y + 1))) return; this.take(p, hold, 1); this.set(x, y, 142, null, { s: base, at: now, by: p.id }); return;
    }
    if (it.kind === 'bg') { if (w.bg[i] === hold) return; if (w.bg[i]) return this.toast(p, 'Break the old wall first.', true); this.take(p, hold, 1); this.set(x, y, null, hold); this.bump(p, 'build', 1); return; }
    if (['block', 'platform', 'deco', 'door'].indexOf(it.kind) < 0 || here) return;
    if (it.kind === 'block') for (const q of this.list()) if (Math.abs(q.x - (x * TILE + 16)) < (PW + TILE) / 2 - 1 && Math.abs(q.y - (y * TILE + 16)) < (PH + TILE) / 2 - 1) return;
    if (hold === 105) { if (w.owner) return this.toast(p, 'This lot already has a deed.', true); w.owner = p.id; w.ownerName = p.name; p.lots.push(w.name); this.bump(p, 'deed', 1); this.say(`${p.name} now owns ${w.title}.`); this.headline(`${p.name} bought the lot known as ${w.title}.`); this.sendOwner(); }
    this.take(p, hold, 1); const u = it.use;
    this.set(x, y, hold, null, u === 'safe' ? { items: [] } : u === 'sign' ? { t: '' } : it.kind === 'door' ? { pub: false, names: [] } : u === 'counter' ? { amt: 0, at: 0 } : undefined); this.bump(p, 'build', 1);
  }
  sendOwner() { this.send(S.ENV, { owner: this.w.ownerName || '', ownerId: this.w.owner || '', access: this.w.access }); }
  shoot(p: Player, now: number) {
    const g = item(p.hold); if (!g || g.kind !== 'gun' || now - p.lastPunch < (g.rate || 450)) return;
    if (!this.take(p, 206, 1)) return this.toast(p, 'Out of ammo. Everglades Outfitters sells more.', true);
    p.lastPunch = now; let best = g.range! * TILE, hit: Mob | undefined, foe: Player | undefined;
    for (let d = 16; d < best; d += 16) if (solid(at(this.w, Math.floor((p.x + p.f * d) / TILE), Math.floor((p.y - 4) / TILE)))) best = d;
    for (const m of this.mobs) { const d = (m.x - p.x) * p.f; if (d > 0 && d < best && Math.abs(m.y - p.y) < 30) { best = d; hit = m; } }
    if (p.duel) { const q = this.players[p.duel], d = q ? (q.x - p.x) * p.f : -1; if (d > 0 && d < best && Math.abs(q.y - p.y) < 30) { best = d; foe = q; } }
    this.fx({ k: 'shot', id: p.id, x: p.x, y: p.y - 4, f: p.f, d: best });
    if (this.w.zone && this.w.name !== 'EVERGLADES') { p.heat = Math.min(100, p.heat + 6); p.dirtySelf = true; }
    if (foe) this.duelHit(p, foe, g.dmg!); else if (hit) mobHit(this, p, hit, g.dmg!, now);
  }
  // --- people ------------------------------------------------------------------------------
  hurt(p: Player, n: number, fromX: number) {
    p.hp = Math.max(0, p.hp - n); p.lastHit = Date.now(); p.chill = undefined; p.dirtySelf = true; this.fx({ k: 'hurt', id: p.id, x: p.x, y: p.y, n, f: p.x > fromX ? 1 : -1 });
    if (p.hp <= 0) this.die(p);
  }
  die(p: Player) {
    if (p.risk && countIn(p.inv, p.risk) && !(item(p.risk)!.trunk && p.trunk.length)) { const r = p.risk; this.take(p, r, 1); this.drop(r, 1, p.x, p.y); }
    const lost = Math.floor(p.dirty * 0.1); p.dirty -= lost; p.hp = 100; p.energy = Math.max(10, p.energy - 10); p.ride = 0; this.endTrade(p, 'The trade was called off.');
    this.fx({ k: 'die', x: p.x, y: p.y }); this.spawnAt(p); this.toast(p, lost ? `You wake up at Jackson Memorial, $${lost} of dirty cash lighter.` : 'You wake up at Jackson Memorial.', true); this.send(S.LOOK, look(p));
  }
  spawnAt(p: Player) { p.x = this.w.spawn[0] * TILE + 16; p.y = this.w.spawn[1] * TILE + TILE - PH / 2 - 0.1; p.slack = 0; this.send(S.CORRECT, { x: p.x, y: p.y }, p); }
  bust(p: Player) {
    const had = contraband(p); for (const id of [182, 183, 184]) { const n = countIn(p.inv, id); if (n) this.take(p, id, n); }
    const seized = Math.floor(p.dirty * 0.5), fine = Math.min(500, Math.floor(p.cash * 0.1)); p.dirty -= seized; p.cash -= fine; p.heat = 0; p.ride = 0; this.bump(p, 'busted', 1);
    this.fx({ k: 'bust', x: p.x, y: p.y }); this.spawnAt(p); this.toast(p, `BUSTED. Seized: ${had} contraband and $${seized} dirty. Fine: $${fine}.`, true);
    if (had > 0) this.headline(`Vice detectives seized ${had} crates from ${p.name} in ${this.w.title}.`); this.send(S.LOOK, look(p));
  }
  duelHit(p: Player, foe: Player, dmg: number) {
    foe.hp -= dmg; foe.dirtySelf = true; foe.lastHit = Date.now(); this.fx({ k: 'hurt', id: foe.id, x: foe.x, y: foe.y, n: dmg, f: foe.x > p.x ? 1 : -1 });
    if (foe.hp <= 0) this.endDuel(p, foe);
  }
  endDuel(win: Player, lose: Player) {
    const pot = Math.min(win.duelStake || 0, lose.cash); lose.cash -= pot; win.cash += pot; for (const q of [win, lose]) { q.duel = undefined; q.hp = 100; q.dirtySelf = true; }
    this.bump(win, 'duels', 1); this.say(`${win.name} beat ${lose.name} in a duel for $${pot}.`); this.headline(`${win.name} beat ${lose.name} in a duel at ${this.w.title}.`);
  }
  endTrade(p: Player, why: string) { const t = p.trade ? this.trades[p.trade] : undefined; if (!t) { p.trade = undefined; return; } delete this.trades[t.id]; for (const id of [t.a, t.b]) { const q = this.players[id]; if (q) { q.trade = undefined; this.ui(q, { kind: 'trade_end', t: why }); } } }

  // --- saving ------------------------------------------------------------------------------
  // The world and every player in it are written in one transaction, so items cannot be duplicated or lost between them.
  save(clear?: Player): boolean {
    const ops: nkruntime.StorageWriteRequest[] = [], ps = this.list();
    for (const p of ps) { const doc = toDoc(p); if (p === clear) delete doc.active; ops.push({ collection: 'player', key: 'state', userId: p.id, value: doc as any, version: p.ver, permissionRead: 0, permissionWrite: 0 }); }
    if (this.wDirty) ops.push(worldOp(this.w, this.ver)); if (!ops.length) return true;
    try {
      const acks = this.nk.storageWrite(ops); for (const a of acks) if (a.collection === 'player') { const p = this.players[a.userId]; if (p) p.ver = a.version; } else this.ver = a.version;
      this.wDirty = false; return true;
    } catch (e) { this.log.error('save failed in %s: %s', this.w.name, '' + e); return false; }
  }
  remove(p: Player) {
    if (this.players[p.id] !== p) return; if (p.duel) { const q = this.players[p.duel]; if (q) this.endDuel(q, p); } this.endTrade(p, 'The other side walked away.');
    if (!this.save(p)) this.save(p);
    try { this.nk.leaderboardRecordWrite('networth', p.id, p.name, Math.max(0, Math.floor(p.cash + p.savings)), 0, {}); } catch (_) { /* cosmetic */ }
    delete this.players[p.id]; this.send(S.LEAVE, { id: p.id }); this.label();
  }
  label() { try { this.d.matchLabelUpdate(JSON.stringify({ world: this.w.name, n: Object.keys(this.players).length })); } catch (_) { /* not started */ } }
  self(p: Player) {
    this.send(S.SELF, { cash: p.cash, dirty: p.dirty, energy: Math.floor(p.energy), cool: Math.floor(p.cool), hp: p.hp, heat: Math.floor(p.heat), inv: p.inv, trunk: p.trunk, wear: p.wear, look: p.look, savings: p.savings, term: p.term, bounty: p.bounty, tut: p.tut, tutN: p.tutN, job: p.job, risk: p.risk, ride: p.ride, lots: p.lots, chill: p.chill || '', stats: p.stats }, p); p.dirtySelf = false;
  }
  welcome(p: Player) {
    const w = this.w, meta: any = {}; for (const i in w.meta) meta[i] = this.metaView(+i);
    this.send(S.WORLD, { name: w.name, title: w.title, w: w.w, h: w.h, zone: w.zone, indoor: !!w.indoor, fg: rle(w.fg), bg: rle(w.bg), meta, drops: w.drops, x: p.x, y: p.y, you: p.id, name_: p.name, owner: w.ownerName || '', ownerId: w.owner || '', access: w.access, players: this.list().map(look), now: Date.now(), env: weather(this.nk, Date.now()), last: p.lastZone }, p);
  }
}

// Each match runs in its own VM. State stays here instead of being copied through Nakama every tick.
const games: { [id: string]: Game } = {};
const stub = { state: {} };
const bind = (ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, d?: nkruntime.MatchDispatcher): Game => { const g = games[ctx.matchId!]; g.nk = nk; g.log = l; if (d) g.d = d; return g; };

export function matchInit(ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, params: any) {
  const g = new Game(); games[ctx.matchId!] = g; g.id = ctx.matchId!; g.growX = Number((ctx.env || {}).GROW_SPEED) || 1; const r = loadWorld(nk, params.world); g.w = r.w; g.ver = r.ver;
  return { state: {}, tickRate: TICK, label: JSON.stringify({ world: params.world, n: 0 }) };
}
export function matchJoinAttempt(ctx: any, l: any, nk: any, d: any, tick: number, state: any, pres: nkruntime.Presence) {
  const g = bind(ctx, l, nk, d); if (g.dead) return { state: {}, accept: false, rejectMessage: 'closing' };
  if (g.list().length >= MAX_PLAYERS) return { state: {}, accept: false, rejectMessage: 'full' };
  const r = readDoc(nk, pres.userId); if (!r || r.doc.active !== g.id) return { state: {}, accept: false, rejectMessage: 'stale' };
  return { state: {}, accept: true };
}
export function matchJoin(ctx: any, l: any, nk: any, d: any, tick: number, state: any, press: nkruntime.Presence[]) {
  const g = bind(ctx, l, nk, d), now = Date.now();
  for (const pres of press) {
    const r = readDoc(nk, pres.userId); if (!r || r.doc.active !== g.id) { d.matchKick([pres]); continue; }
    interest(r.doc, now); spoil(r.doc, now);
    const p = Object.assign(r.doc, { id: pres.userId, sid: pres.sessionId, pres, ver: r.ver, x: 0, y: 0, f: 1, a: '', hold: 0, ride: 0, lastMove: now, slack: 60, lastHit: 0, lastPunch: 0, lastChat: 0, dirtySelf: true, ask: {}, energyAt: now, coolAt: now, hpAt: now, tok: 60 }) as Player;
    g.players[p.id] = p; p.x = g.w.spawn[0] * TILE + 16; p.y = g.w.spawn[1] * TILE + TILE - PH / 2 - 0.1;
    if (g.w.zone) p.lastZone = g.w.name;
    g.welcome(p); g.send(S.JOIN, look(p)); if (!(p.stats.visit > 0)) g.headline(`A newcomer called ${p.name} stepped off the bus in Miami.`);
    p.stats.visit = p.stats.visit || 1; g.label();
  }
  return stub;
}
export function matchLeave(ctx: any, l: any, nk: any, d: any, tick: number, state: any, press: nkruntime.Presence[]) {
  const g = bind(ctx, l, nk, d); for (const pres of press) { const p = g.players[pres.userId]; if (p && p.sid === pres.sessionId) g.remove(p); } return stub;
}
export function matchSignal(ctx: any, l: any, nk: any, d: any, tick: number, state: any, data: string) {
  const g = bind(ctx, l, nk, d), q = JSON.parse(data);
  if (q.k === 'abort') g.dead = true;
  if (q.k === 'release') { const p = g.players[q.id]; if (p) { const pres = p.pres; g.remove(p); try { d.matchKick([pres]); } catch (_) { /* already gone */ } } }
  return { state: {}, data: 'ok' };
}
export function matchTerminate(ctx: any, l: any, nk: any, d: any) { const g = bind(ctx, l, nk, d); for (const p of g.list()) g.remove(p); g.save(); return stub; }

export function matchLoop(ctx: any, l: any, nk: any, d: any, tick: number, state: any, msgs: nkruntime.MatchMessage[]) {
  const g = bind(ctx, l, nk, d), now = Date.now(); g.tick = tick;
  if (g.dead) return null;
  if (!g.list().length) { if (++g.empty > EMPTY_TICKS) { if (g.save()) { g.dead = true; delete games[g.id]; return null; } g.empty = 0; } return stub; }
  g.empty = 0;
  for (const p of g.list()) { const v = item(p.ride), s = item(p.wear.feet || 0); p.slack = Math.min(130, p.slack + 160 * Math.max((v && v.speed) || 1, (s && s.speed) || 1) * 0.1 * 1.25); p.tok = Math.min(60, p.tok + 4); }
  for (const m of msgs) {
    const p = g.players[m.sender.userId]; if (!p || p.sid !== m.sender.sessionId || p.tok < 1) continue; p.tok--;
    let q: any; try { q = JSON.parse(nk.binaryToString(m.data)); } catch (_) { continue; } if (!q || typeof q !== 'object') continue;
    try {
      if (m.opCode === C.MOVE) move(g, p, q); else if (m.opCode === C.PUNCH) { if (int(q.x) && int(q.y)) g.punch(p, q.x, q.y, now); }
      else if (m.opCode === C.USE) { if (int(q.x) && int(q.y) && int(q.i)) g.use(p, q.x, q.y, q.i, now); } else if (m.opCode === C.CHAT) chat(g, p, '' + q.t, now); else if (m.opCode === C.ACT) act(g, p, q, now);
    } catch (e: any) { l.error('%s failed for %s: %s', '' + m.opCode, p.name, '' + (e && e.stack || e)); }
  }
  for (const p of g.list()) vitals(g, p, now);
  mobTick(g, now); world(g, now);
  const ch = Object.keys(g.changed); if (ch.length) { g.send(S.TILES, ch.map(k => [+k, g.w.fg[+k], g.w.bg[+k], g.metaView(+k)])); g.changed = {}; }
  pickup(g, now); if (g.dDirty) { g.send(S.DROPS, g.w.drops); g.dDirty = false; }
  g.d.broadcastMessage(S.SNAP, JSON.stringify({ t: now, p: g.list().map(p => [p.id, Math.round(p.x), Math.round(p.y), p.f, p.a, p.hp]), m: g.mobs.map(m => [m.id, m.t, Math.round(m.x), Math.round(m.y), m.f, Math.round(m.hp / m.max * 100)]) }), null, null, false);
  for (const p of g.list()) if (p.dirtySelf) g.self(p);
  if (tick % SAVE_TICKS === 0) g.save();
  if (tick % 600 === 0) g.send(S.ENV, { env: weather(nk, now), now });
  return stub;
}
export const int = (n: any): n is number => typeof n === 'number' && isFinite(n) && Math.floor(n) === n;

function move(g: Game, p: Player, q: any) {
  const { x, y } = q; if (typeof x !== 'number' || typeof y !== 'number' || !isFinite(x) || !isFinite(y)) return;
  const dx = Math.abs(x - p.x), dy = Math.abs(y - p.y), now = Date.now();
  if (dx > p.slack + 6 || dy > 60 + (now - p.lastMove) * 0.62 || x < 0 || x > g.w.w * TILE || g.blocked(p, x, y)) return g.send(S.CORRECT, { x: p.x, y: p.y }, p);
  p.slack = Math.max(0, p.slack - dx); p.lastMove = now; if (dx > 2 && p.chill) { p.chill = undefined; p.dirtySelf = true; }
  p.x = x; p.y = y; p.f = q.f < 0 ? -1 : 1; p.a = ('' + (q.a || '')).slice(0, 8);
  if (y > g.w.h * TILE) g.spawnAt(p);
}
function chat(g: Game, p: Player, t: string, now: number) {
  t = t.replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, 140); if (!t || now - p.lastChat < 700) return; p.lastChat = now;
  if (t[0] === '/') { const [c, ...r] = t.slice(1).split(' '); if (c === 'access' || c === 'revoke') return act(g, p, { k: 'access', name: r.join(' '), on: c === 'access' }, now); if (c === 'who') return g.toast(p, 'Here: ' + g.list().map(q => q.name).join(', ')); return g.toast(p, 'Commands: /who, /access Name, /revoke Name'); }
  g.send(S.CHAT, { id: p.id, name: p.name, t });
}
function vitals(g: Game, p: Player, now: number) {
  if (now - p.energyAt > E.energy.regenSecs * 1000) { p.energyAt = now; if (p.cool > 0 && p.energy < 100) { p.energy = Math.min(100, p.energy + 1); p.dirtySelf = true; } }
  if (now - p.coolAt > (p.chill ? 500 : E.coolDrainSecs * 1000)) {
    p.coolAt = now; if (p.chill) { p.cool = Math.min(100, p.cool + 3); if (p.cool >= 100) { p.chill = undefined; g.bump(p, 'chill', 1); g.toast(p, 'Cool as they come.'); } } else if (p.cool > 0) p.cool--; p.dirtySelf = true;
  }
  if (now - p.hpAt > 3000) { p.hpAt = now; if (!p.duel && p.hp < 100 && now - p.lastHit > 8000) { p.hp = Math.min(100, p.hp + 4); p.dirtySelf = true; } if (p.heat > 0) { p.heat = Math.max(0, p.heat - (contraband(p) ? 0.3 : 0.8)); p.dirtySelf = true; } }
}
function pickup(g: Game, now: number) {
  const w = g.w; for (const p of g.list()) for (let k = w.drops.length - 1; k >= 0; k--) { const d = w.drops[k]; if (now - d.at < 900 || Math.abs(d.x - p.x) > 22 || Math.abs(d.y - p.y) > 34) continue; if (g.give(p, d.i, d.n)) { w.drops.splice(k, 1); g.dDirty = true; g.wDirty = true; g.fx({ k: 'pick', id: p.id, x: d.x, y: d.y, i: d.i, n: d.n }); } }
}
function world(g: Game, now: number) {
  const w = g.w; if (g.tick % 10) return;
  for (let k = w.regrow.length - 1; k >= 0; k--) { const [i, fg, bg, t] = w.regrow[k]; if (now < t) continue; const x = i % w.w, y = Math.floor(i / w.w); if (g.list().some(p => Math.abs(p.x - x * TILE - 16) < 60 && Math.abs(p.y - y * TILE - 16) < 60)) continue; if (at(w, x, y - 1) === 141) continue; g.set(x, y, fg, bg); w.regrow.splice(k, 1); }
  for (let k = w.drops.length - 1; k >= 0; k--) if (now - w.drops[k].at > 1800000) { w.drops.splice(k, 1); g.dDirty = true; g.wDirty = true; }
  if (w.name === 'KEYS' && g.tick % 2400 === 0 && w.drops.filter(d => d.i === 182).length < 2) { g.drop(182, 1, (12 + Math.random() * 14) * TILE, w.spawn[1] * TILE + 20); g.say('Something square just washed ashore on the west beach.'); }
}
