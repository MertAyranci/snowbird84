import { E, Item, SEED, gameDay, item, spliceOf } from './content';
import { C, PH, PW, S, TICK, TILE } from './protocol';
import { hitMob, respect, swing } from './combat';
import { Meta, Stack, World, at, generate, hits, rle, solid } from './world';
import { INV, Player, addTo, countIn, interest, look, mask, takeFrom, toDoc } from './player';
import { won } from './fronts';
import { checkCrew, crewChat } from './crew';
import { runTick } from './run';
import { isHit, loadWorld, news, readDoc, worldOp } from './store';
import { Mob, contraband, mobTick, mobView, spawn } from './mobs';
import { weather } from './env';
import { act } from './actions';

const MAX_PLAYERS = 40, REACH = 4.6, EMPTY_TICKS = 300, SAVE_TICKS = 50;
export interface Trade { id: number; a: string; b: string; o: { [id: string]: { items: Stack[]; cash: number; ok: boolean } }; }

export interface Ray { d: number; m?: Mob; p?: Player; t?: number; }

export class Game {
  hit?: { start: number; total: number; left: number; doneAt: number }; siege?: { use: string; by: string; until: number }; hitMob = hitMob;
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
  zone(): any { return E.zones[this.w.name] || {}; }
  board(id: string, p: Player, v: number) { try { this.nk.leaderboardRecordWrite(id, p.id, p.name, Math.max(0, Math.floor(v)), 0, {}); } catch (_) { /* cosmetic */ } }
  pay(p: Player, n: number): boolean { if (p.dirty + p.cash < n) return false; const d = Math.min(p.dirty, n); p.dirty -= d; p.cash -= n - d; p.dirtySelf = true; return true; } // dirty money first
  bump(p: Player, k: string, n: number) {
    p.stats[k] = (p.stats[k] || 0) + n; const q = E.story[p.tut]; p.dirtySelf = true;
    if (q && q.goal[0] === k) { p.tutN += n; if (p.tutN >= q.goal[1]) { p.cash += q.reward; p.tut++; p.tutN = 0; this.toast(p, `Done! $${q.reward} in clean cash.`); this.fx({ k: 'cash', x: p.x, y: p.y - 30, n: q.reward }); respect(this, p, 10); } }
  }
  give(p: Player, id: number, n: number): boolean { if (!addTo(p.inv, INV, id, n)) return false; p.dirtySelf = true; return true; }
  earn(p: Player, id: number, n: number) { this.giveOrDrop(p, id, n); }
  giveOrDrop(p: Player, id: number, n: number) { if (n > 0 && !this.give(p, id, n)) this.drop(id, n, p.x, p.y); }
  take(p: Player, id: number, n: number): boolean { if (!takeFrom(p.inv, id, n)) return false; p.dirtySelf = true; if (!countIn(p.inv, p.hold)) { p.hold = 0; this.send(S.LOOK, look(p)); } return true; }
  drop(i: number, n: number, x: number, y: number, exact = false) {
    const w = this.w; if (n < 1) return; if (w.drops.length > 250) w.drops.shift(); if (!exact) x += (Math.random() - 0.5) * 14; x = Math.max(20, Math.min(w.w * TILE - 20, x));
    let ty = Math.max(0, Math.floor(y / TILE)); const tx = Math.floor(x / TILE); for (let k = 0; k < 40 && ty < w.h - 1; k++, ty++) { const b = item(at(w, tx, ty + 1)); if (b && (b.kind === 'block' || b.kind === 'platform')) break; }
    w.drops.push({ id: w.seq++, i, n, x: Math.round(x), y: ty * TILE + 14, at: Date.now() }); this.dDirty = true; this.wDirty = true;
  }
  // First thing on a straight line: a wall, a mob or a player that passes the filter.
  ray(x: number, y: number, a: number, max: number, f: { mobs?: (m: Mob) => boolean; players?: (p: Player) => boolean }): Ray {
    const c = Math.cos(a), s = Math.sin(a), out: Ray = { d: max }; for (let d = 6; d < max; d += 8) { const tx = Math.floor((x + c * d) / TILE), ty = Math.floor((y + s * d) / TILE); if (solid(at(this.w, tx, ty))) { out.d = d; out.t = ty * this.w.w + tx; break; } }
    const test = (qx: number, qy: number, hw: number, hh: number): number => { const dx = qx - x, dy = qy - y, t = dx * c + dy * s; return t > 0 && t < out.d + hw && Math.abs(dx * s - dy * c) < hh * Math.abs(c) + hw * Math.abs(s) + 3 ? Math.max(1, t - hw) : -1; };
    if (f.mobs) for (const m of this.mobs) if (m.hp > 0 && f.mobs(m)) { const t = test(m.x, m.y, 11, 19); if (t > 0 && t < out.d) { out.d = t; out.m = m; out.p = undefined; out.t = undefined; } }
    if (f.players) for (const p of this.list()) if (f.players(p)) { const t = test(p.x, p.y, 10, 19); if (t > 0 && t < out.d) { out.d = t; out.p = p; out.m = undefined; out.t = undefined; } }
    return out;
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
  punch(p: Player, x: number, y: number, now: number) {
    if (now - p.lastPunch < 170 || p.run) return; p.lastPunch = now;
    const w = this.w, held = item(p.hold), tx = x * TILE + 16, ty = y * TILE + 16; this.fx({ k: 'swing', id: p.id, x, y });
    if (swing(this, p, tx, now)) return;
    if (x < 0 || y < 0 || x >= w.w || y >= w.h || Math.abs(tx - p.x) > REACH * TILE || Math.abs(ty - p.y) > REACH * TILE) return;
    const i = y * w.w + x, fg = w.fg[i], bg = w.bg[i], id = fg && fg !== 13 ? fg : bg, it = item(id); if (!it) return;
    if (it.kind === 'crop') return this.harvest(p, x, y, now);
    const why = this.mayBreak(p, it, x, y); if (why) { if (why !== '-') this.toast(p, why, true); return; }
    const power = held ? (it.mine && held.dig) || (it.kind === 'tree' && held.chop) || 1 : 1;
    const h = this.dmg[i] && now - this.dmg[i][1] < 5000 ? this.dmg[i][0] + power : power;
    this.dmg[i] = [h, now]; this.fx({ k: 'hit', x, y, p: h / (it.hard || 1) });
    if (h >= (it.hard || 1)) { delete this.dmg[i]; this.break(p, it, x, y, id === fg, now); }
  }
  mayBreak(p: Player, it: Item, x: number, y: number): string {
    if (!it.hard) { return it.id === 105 && this.owns(p) ? '' : '-'; }
    const w = this.w;
    if (it.kick && this.zone().hit) return ''; if (w.zone) { if (it.kind === 'tree') return ''; if (w.name === 'KEYS' && (it.mine || it.id === 3) && y > w.spawn[1] + 2 && y < w.h - 2) return ''; return 'That is city property.'; }
    if (this.mayBuild(p)) return '';
    return `This lot belongs to ${w.ownerName}.`;
  }
  break(p: Player, it: Item, x: number, y: number, isFg: boolean, now: number) {
    const w = this.w, i = y * w.w + x, m = w.meta[i];
    if (it.id === 105) { w.owner = undefined; w.ownerName = undefined; w.access = []; p.lots = p.lots.filter(n => n !== w.name); this.say(`${p.name} pulled the deed. This lot is up for grabs.`); this.sendOwner(); }
    if (m && m.items) for (const s of m.items) this.drop(s.i, s.n, x * TILE + 16, y * TILE + 16);
    if (m && m.amt) { p.dirty += m.amt; p.dirtySelf = true; }
    if (w.zone && !this.hit) w.regrow.push([i, w.fg[i], w.bg[i], now + (it.kind === 'tree' ? 240000 : 900000)]);
    if (isFg) this.set(x, y, 0, null, null); else this.set(x, y, null, 0);
    this.fx({ k: 'break', x, y, id: it.id });
    if (it.kind === 'tree') this.bump(p, 'chop', 1); if (it.mine) this.bump(p, 'mine', 1); if (it.kick) { if (isFg) for (const y2 of [y - 1, y + 1]) if (at(w, x, y2) === 106) this.set(x, y2, 0, null, null); if (this.hit) { for (const m of this.mobs) if (!m.owner && Math.abs(m.x - x * TILE - 16) < 70 && Math.abs(m.y - y * TILE) < 60 && (m.x - p.x) * (x * TILE + 16 - p.x) > 0) hitMob(this, p, m, 5, 'throw', now); return; } }
    if (it.drop) { const [id, a, b] = it.drop; this.earn(p, id, a + Math.floor(Math.random() * (b - a + 1))); if (id === 179 || id === 178) this.fx({ k: 'cash', x: x * TILE, y: y * TILE, t: item(id)!.name }); return; }
    if (it.kind === 'block' && it.mine) { if (Math.random() < 0.5) this.earn(p, it.id, 1); return; }
    if ((it.price || 0) >= 20 || !it.grow) { if (it.id > 7 || Math.random() < 0.6) this.earn(p, it.id, 1); return; }
    const r = Math.random(); if (r < 0.75) this.earn(p, it.id, 1); if (r > 0.6) this.earn(p, it.id + SEED, 1);
  }
  harvest(p: Player, x: number, y: number, now: number) {
    const w = this.w, i = y * w.w + x, m = w.meta[i] || {}, src = item(m.c || (m.s || 0) + SEED); if (!src) return this.set(x, y, 0, null, null);
    const age = this.growX * (now - (m.at || 0)) / 1000, grow = src.grow || 60;
    if (w.zone ? (m.by !== p.id && age < grow + 600) : !this.mayBuild(p)) return this.toast(p, 'That crop belongs to someone else.', true);
    if (age < grow) return this.toast(p, `Not ripe yet: ${Math.ceil(grow - age)} seconds to go.`);
    this.set(x, y, 0, null, null); this.fx({ k: 'break', x, y, id: 141 });
    if (m.c) this.earn(p, src.crop!, 2 + Math.floor(Math.random() * 2)); else { this.earn(p, m.s!, 3 + Math.floor(Math.random() * 3)); if (Math.random() < 0.45) this.earn(p, m.s! + SEED, 1 + Math.floor(Math.random() * 2)); }
    this.bump(p, 'harvest', 1);
  }
  use(p: Player, x: number, y: number, hold: number, now: number): void {
    const w = this.w; if (x < 0 || y < 0 || x >= w.w || y >= w.h || Math.abs(x * TILE + 16 - p.x) > REACH * TILE || Math.abs(y * TILE + 16 - p.y) > REACH * TILE) return;
    const i = y * w.w + x, fg = w.fg[i], here = item(fg), it = item(hold);
    if (!it || !countIn(p.inv, hold)) return;
    const farm = this.mayBuild(p);
    if (hold === 200) {
      if ((fg !== 2 && fg !== 4) || at(w, x, y - 1) !== 0) return; if (!farm) return this.toast(p, 'Grow things on your own lot.', true);
      this.set(x, y, 140, null); this.bump(p, 'till', 1); return;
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
  // --- people ------------------------------------------------------------------------------
  spawnAt(p: Player) { p.x = this.w.spawn[0] * TILE + 16; p.y = this.w.spawn[1] * TILE + TILE - PH / 2 - 0.1; p.slack = 0; this.send(S.CORRECT, { x: p.x, y: p.y }, p); }
  bust(p: Player) {
    const had = contraband(p); for (const s of p.inv.slice()) if (item(s.i)!.kind === 'contraband') this.take(p, s.i, s.n); this.failSiege(p);
    const seized = Math.floor(p.dirty * 0.5), fine = Math.min(500, Math.floor(p.cash * 0.1)); p.dirty -= seized; p.cash -= fine; p.heat = 0; p.ride = 0; this.bump(p, 'busted', 1);
    this.fx({ k: 'bust', x: p.x, y: p.y }); this.spawnAt(p); this.toast(p, `BUSTED. Seized: ${had} contraband and $${seized} dirty. Fine: $${fine}.`, true);
    if (had > 0) this.headline(`Vice detectives seized ${had} packages from ${p.name} in ${this.w.title}.`); this.send(S.LOOK, look(p));
  }
  endDuel(win: Player, lose: Player) {
    const pot = Math.min(win.duelStake || 0, lose.cash); lose.cash -= pot; win.cash += pot; for (const q of [win, lose]) { q.duel = undefined; q.hp = 100; q.safe = Date.now() + 3000; q.dirtySelf = true; }
    this.bump(win, 'duels', 1); this.say(`${win.name} beat ${lose.name} in a duel for $${pot}.`); this.headline(`${win.name} beat ${lose.name} in a duel at ${this.w.title}.`);
  }
  endTrade(p: Player, why: string) { const t = p.trade ? this.trades[p.trade] : undefined; if (!t) { p.trade = undefined; return; } delete this.trades[t.id]; for (const id of [t.a, t.b]) { const q = this.players[id]; if (q) { q.trade = undefined; this.ui(q, { kind: 'trade_end', t: why }); } } }

  // --- hits and turf wars ------------------------------------------------------------------
  openHit(now: number) {
    if (!isHit(this.w.name)) return; this.mobs = this.mobs.filter(m => m.owner); this.trades = {}; for (const [t, x, y] of this.w.foes || []) { const m = spawn(this, t, x, y); if (m) m.home = true; }
    const n = this.mobs.filter(m => m.home).length; this.hit = { start: now, total: n, left: n, doneAt: 0 }; for (const p of this.list()) p.job = { kills: 0, deaths: 0, score: 0, top: 0 };
  }
  sendHit() { if (this.hit) this.send(S.ENV, { hit: { left: this.hit.left, total: this.hit.total, start: this.hit.start, done: this.hit.doneAt } }); }
  sendFronts() { const f: any = {}; for (const k in this.w.fronts) f[k] = [this.w.fronts[k].name, this.w.fronts[k].color]; this.send(S.ENV, { fronts: f }); }
  mobGone(m: Mob, p?: Player) {
    if (m.siege && this.siege && !this.mobs.some(q => q.siege)) won(this, Date.now());
    const h = this.hit; if (!m.home || !h || h.doneAt) return; h.left = this.mobs.filter(q => q.home).length; this.sendHit(); if (h.left) return;
    const now = h.doneAt = Date.now(), o = E.hits[this.w.name], secs = Math.round((now - h.start) / 1000), ps = this.list(); let share = 0; for (const q of ps) if (q.job.kills) share++;
    for (const q of ps) {
      const j = q.job; if (!j.kills) { this.ui(q, { kind: 'hit_end', name: o.name, none: true }); continue; }
      const score = Math.max(0, j.score + Math.max(0, o.par - secs) * 40 - j.deaths * 1500), per = score / (h.total * 260 / share), k = per > 3.2 ? 5 : per > 2.2 ? 4 : per > 1.4 ? 3 : per > 0.8 ? 2 : per > 0.35 ? 1 : 0;
      const pay = Math.round(o.pay * [0.6, 0.8, 1, 1.2, 1.5, 2][k] * Math.min(1, j.kills * share / h.total + 0.25) * (mask(q, 295) ? 1.4 : 1)); q.dirty += pay; if (score > (q.best[this.w.name] || 0)) { q.best[this.w.name] = score; this.board('hit_' + this.w.name, q, score); }
      this.bump(q, 'hit', 1); this.bump(q, 'hit:' + this.w.name, 1); respect(this, q, 15 + o.rank * 15 + k * 5); this.ui(q, { kind: 'hit_end', name: o.name, rank: 'FDCBAS'[k], score, secs, kills: j.kills, deaths: j.deaths, top: j.top, pay, total: h.total });
    }
    this.headline(`${h.total} bodies carried out of ${o.name}. ${share > 1 ? 'Police are looking for a crew in masks.' : 'Police are looking for one person in a mask.'}`); this.save();
  }
  failSiege(p: Player) { const s = this.siege; if (!s || s.by !== p.id) return; this.siege = undefined; this.mobs = this.mobs.filter(m => !m.siege); this.say(`${p.name} was driven off.`); }
  sendHome(p: Player) { p.world = p.lastZone; this.save(); this.send(S.GO, { to: p.world }, p); }

  // --- saving ------------------------------------------------------------------------------
  // The world and every player in it are written in one transaction, so items cannot be duplicated or lost between them.
  save(clear?: Player, extra: nkruntime.StorageWriteRequest[] = []): boolean {
    const ops: nkruntime.StorageWriteRequest[] = extra.slice(), ps = this.list();
    for (const p of ps) { const doc = toDoc(p); if (p === clear) delete doc.active; ops.push({ collection: 'player', key: 'state', userId: p.id, value: doc as any, version: p.ver, permissionRead: 0, permissionWrite: 0 }); }
    if (this.wDirty && !this.hit) ops.push(worldOp(this.w, this.ver)); if (!ops.length) return true;
    try {
      const acks = this.nk.storageWrite(ops); for (const a of acks) if (a.collection === 'player') { const p = this.players[a.userId]; if (p) p.ver = a.version; } else if (a.collection === 'world') this.ver = a.version;
      this.wDirty = false; return true;
    } catch (e) { this.log.error('save failed in %s: %s', this.w.name, '' + e); return false; }
  }
  remove(p: Player) {
    if (this.players[p.id] !== p) return; p.run = undefined; this.failSiege(p); this.mobs = this.mobs.filter(m => m.owner !== p.id && m.tgt !== p.id); if (p.duel) { const q = this.players[p.duel]; if (q) this.endDuel(q, p); } this.endTrade(p, 'The other side walked away.');
    if (!this.save(p)) this.save(p);
    this.board('networth', p, p.cash + p.savings + p.dirty); this.board('respect', p, p.respect);
    delete this.players[p.id]; this.send(S.LEAVE, { id: p.id }); this.label();
  }
  label() { try { this.d.matchLabelUpdate(JSON.stringify({ world: this.w.name, n: Object.keys(this.players).length })); } catch (_) { /* not started */ } }
  self(p: Player) {
    this.send(S.SELF, { cash: p.cash, dirty: p.dirty, hp: p.hp, heat: Math.floor(p.heat), inv: p.inv, trunk: p.trunk, wear: p.wear, look: p.look, savings: p.savings, tut: p.tut, tutN: p.tutN, ride: p.ride, lots: p.lots, chill: p.chill || '', stats: p.stats, respect: p.respect, crew: p.crew || 0, guards: p.guards, payroll: p.payroll, best: p.best }, p); p.dirtySelf = false;
  }
  welcome(p: Player) {
    const w = this.w, meta: any = {}; for (const i in w.meta) meta[i] = this.metaView(+i);
    this.send(S.WORLD, { name: w.name, title: w.title, w: w.w, h: w.h, zone: w.zone, indoor: !!w.indoor, fg: rle(w.fg), bg: rle(w.bg), meta, drops: w.drops, x: p.x, y: p.y, you: p.id, name_: p.name, owner: w.ownerName || '', ownerId: w.owner || '', access: w.access, players: this.list().map(look), now: Date.now(), env: weather(this.nk, Date.now()), last: p.lastZone, pvp: !!this.zone().pvp }, p);
    this.sendHit(); this.sendFronts();
  }
}

// Each match runs in its own VM. State stays here instead of being copied through Nakama every tick.
const games: { [id: string]: Game } = {};
const stub = { state: {} };
const bind = (ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, d?: nkruntime.MatchDispatcher): Game => { const g = games[ctx.matchId!]; g.nk = nk; g.log = l; if (d) g.d = d; return g; };

export function matchInit(ctx: nkruntime.Context, l: nkruntime.Logger, nk: nkruntime.Nakama, params: any) {
  const g = new Game(); games[ctx.matchId!] = g; g.id = ctx.matchId!; g.growX = Number((ctx.env || {}).GROW_SPEED) || 1; const r = loadWorld(nk, params.world); g.w = r.w; g.ver = r.ver; g.openHit(Date.now());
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
    interest(r.doc, now);
    const p = Object.assign(r.doc, { id: pres.userId, sid: pres.sessionId, pres, ver: r.ver, x: 0, y: 0, px: 0, f: 1, a: '', hold: 0, ride: 0, lastMove: now, slack: 60, lastHit: 0, lastPunch: 0, lastMelee: 0, lastChat: 0, lastEat: 0, dirtySelf: true, ask: {}, coolAt: now, hpAt: now, tok: 60, safe: now + 4000, combo: 0, comboAt: 0, shots: 0, job: { kills: 0, deaths: 0, score: 0, top: 0 }, runAt: 0 }) as Player;
    g.players[p.id] = p; p.x = g.w.spawn[0] * TILE + 16; p.y = g.w.spawn[1] * TILE + TILE - PH / 2 - 0.1;
    p.px = p.x; checkCrew(g, p); if (g.w.zone && !g.hit) p.lastZone = g.w.name; if (g.hit && !g.list().some(q => q !== p) && !g.hit.doneAt) g.hit.start = now;
    g.welcome(p); g.send(S.JOIN, look(p)); if (!(p.stats.visit > 0)) g.headline(`A newcomer called ${p.name} stepped off the bus in Miami.`);
    p.stats.visit = p.stats.visit || 1; g.bump(p, 'at:' + g.w.name, 1); for (let k = 0; k < p.guards; k++) spawn(g, 'muscle', g.w.spawn[0] + k + 1, g.w.spawn[1], { owner: p.id }); g.label();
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
  if (!g.list().length) { if (++g.empty > EMPTY_TICKS) { if (g.hit || g.save()) { g.dead = true; delete games[g.id]; return null; } g.empty = 0; } return stub; }
  g.empty = 0;
  for (const p of g.list()) { const v = item(p.ride), s = item(p.wear.feet || 0); p.slack = Math.min(130, p.slack + 160 * Math.max((v && v.speed) || 1, (s && s.speed) || 1, mask(p, 291) ? 1.2 : 1) * 0.1 * 1.25); p.tok = Math.min(60, p.tok + 4); }
  for (const m of msgs) {
    const p = g.players[m.sender.userId]; if (!p || p.sid !== m.sender.sessionId || p.tok < 1) continue; p.tok--;
    let q: any; try { q = JSON.parse(nk.binaryToString(m.data)); } catch (_) { continue; } if (!q || typeof q !== 'object') continue;
    try {
      if (m.opCode === C.MOVE) move(g, p, q); else if (m.opCode === C.PUNCH) { if (int(q.x) && int(q.y)) g.punch(p, q.x, q.y, now); }
      else if (m.opCode === C.USE) { if (int(q.x) && int(q.y) && int(q.i)) g.use(p, q.x, q.y, q.i, now); } else if (m.opCode === C.CHAT) chat(g, p, '' + q.t, now); else if (m.opCode === C.ACT) act(g, p, q, now);
    } catch (e: any) { l.error('%s failed for %s: %s', '' + m.opCode, p.name, '' + (e && e.stack || e)); }
  }
  for (const p of g.list()) vitals(g, p, now);
  mobTick(g, now); for (const p of g.list()) p.px = p.x; jobs(g, now); world(g, now);
  const ch = Object.keys(g.changed); if (ch.length) { g.send(S.TILES, ch.map(k => [+k, g.w.fg[+k], g.w.bg[+k], g.metaView(+k)])); g.changed = {}; }
  pickup(g, now); if (g.dDirty) { g.send(S.DROPS, g.w.drops); g.dDirty = false; }
  g.d.broadcastMessage(S.SNAP, JSON.stringify({ t: now, p: g.list().map(p => [p.id, Math.round(p.x), Math.round(p.y), p.f, p.a, p.hp]), m: g.mobs.map(m => mobView(m, now)) }), null, null, false);
  for (const p of g.list()) if (p.dirtySelf) g.self(p);
  if (tick % SAVE_TICKS === 0) g.save();
  if (tick % 600 === 0) g.send(S.ENV, { env: weather(nk, now), now });
  return stub;
}
export const int = (n: any): n is number => typeof n === 'number' && isFinite(n) && Math.floor(n) === n;

function move(g: Game, p: Player, q: any) {
  const { x, y } = q; if (p.run) return; if (typeof x !== 'number' || typeof y !== 'number' || !isFinite(x) || !isFinite(y)) return;
  const dx = Math.abs(x - p.x), dy = Math.abs(y - p.y), now = Date.now();
  if (dx > p.slack + 6 || dy > 60 + (now - p.lastMove) * 0.62 || x < 0 || x > g.w.w * TILE || g.blocked(p, x, y)) return g.send(S.CORRECT, { x: p.x, y: p.y }, p);
  p.slack = Math.max(0, p.slack - dx); p.lastMove = now; if (dx > 2 && p.chill) { p.chill = undefined; p.dirtySelf = true; }
  p.x = x; p.y = y; p.f = q.f < 0 ? -1 : 1; p.a = ('' + (q.a || '')).slice(0, 8);
  if (y > g.w.h * TILE) g.spawnAt(p);
}
function chat(g: Game, p: Player, t: string, now: number) {
  t = t.replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, 140); if (!t || now - p.lastChat < 700) return; p.lastChat = now;
  if (t[0] === '/') { const [c, ...r] = t.slice(1).split(' '); if (c === 'access' || c === 'revoke') return act(g, p, { k: 'access', name: r.join(' '), on: c === 'access' }, now); if (c === 'c' || c === 'crew') return crewChat(g, p, r.join(' ')); if (c === 'who') return g.toast(p, 'Here: ' + g.list().map(q => q.name).join(', ')); return g.toast(p, 'Commands: /c message to your crew, /who, /access Name, /revoke Name'); }
  g.send(S.CHAT, { id: p.id, name: p.name, t });
}
function vitals(g: Game, p: Player, now: number) {
  if (p.run) return runTick(g, p, now);
  if (p.chill && now - p.coolAt > 500) { p.coolAt = now; p.heat = Math.max(0, p.heat - 2.5); if (!p.duel) p.hp = Math.min(100, p.hp + 3); p.dirtySelf = true; if (p.heat <= 0 && p.hp >= 100) { p.chill = undefined; g.toast(p, 'Nobody is looking for you anymore.'); } }
  if (now - p.hpAt > 1000) { p.hpAt = now; if (!p.duel && p.hp < 100 && now - p.lastHit > 5000) { p.hp = Math.min(100, p.hp + 5); p.dirtySelf = true; } if (p.heat > 0) { p.heat = Math.max(0, p.heat - (contraband(p) ? 0.12 : 0.3)); p.dirtySelf = true; } }
}
function jobs(g: Game, now: number) {
  const s = g.siege; if (s && now > s.until) { const p = g.players[s.by]; if (p) g.failSiege(p); else { g.siege = undefined; g.mobs = g.mobs.filter(m => !m.siege); } }
  if (s && g.siege && !g.mobs.some(m => m.siege)) won(g, now);
  const h = g.hit; if (h && h.doneAt && now - h.doneAt > 30000) { for (const p of g.list()) g.sendHome(p); g.w = generate(g.w.name); g.openHit(now); g.hit!.start = now; g.changed = {}; }
}
function pickup(g: Game, now: number) {
  const w = g.w; for (const p of g.list()) for (let k = w.drops.length - 1; k >= 0; k--) { const d = w.drops[k]; if (now - d.at < 900 || Math.abs(d.x - p.x) > 22 || Math.abs(d.y - p.y) > 34) continue; if (g.give(p, d.i, d.n)) { w.drops.splice(k, 1); g.dDirty = true; g.wDirty = true; g.fx({ k: 'pick', id: p.id, x: d.x, y: d.y, i: d.i, n: d.n }); } }
}
function world(g: Game, now: number) {
  const w = g.w; if (g.tick % 10) return;
  for (let k = w.regrow.length - 1; k >= 0; k--) { const [i, fg, bg, t] = w.regrow[k]; if (now < t) continue; const x = i % w.w, y = Math.floor(i / w.w); if (g.list().some(p => Math.abs(p.x - x * TILE - 16) < 60 && Math.abs(p.y - y * TILE - 16) < 60)) continue; if (at(w, x, y - 1) === 141) continue; g.set(x, y, fg, bg); w.regrow.splice(k, 1); }
  for (let k = w.drops.length - 1; k >= 0; k--) if (now - w.drops[k].at > 1800000) { w.drops.splice(k, 1); g.dDirty = true; g.wDirty = true; }
  if ((w.name === 'KEYS' || w.name === 'EVERGLADES') && g.tick % 3600 === 1200) airdrop(g, now);
  if (w.name === 'KEYS' && g.tick % 2400 === 0 && w.drops.filter(d => d.i === 182).length < 2) { g.drop(182, 1, (12 + Math.random() * 14) * TILE, w.spawn[1] * TILE + 20); g.say('Something square just washed ashore on the west beach.'); }
}
// A smuggler's plane empties its hold. The people who ordered it are never far behind.
function airdrop(g: Game, now: number) {
  const w = g.w, x = w.name === 'KEYS' ? 98 + Math.floor(Math.random() * 18) : 60 + Math.floor(Math.random() * 90); if (w.drops.filter(d => d.i === 182).length > 5) return;
  g.fx({ k: 'plane', x: x * TILE }); for (let k = 0; k < 3; k++) g.drop(182, 1, (x + k * 3 - 3) * TILE + 16, (w.spawn[1] - 1) * TILE); for (const [t, d] of [['gunman', 7], ['thug', -7], ['gunman', -9], ['heavy', 9]] as [string, number][]) spawn(g, t, x + d);
  g.say('A plane just dropped its load. So did somebody\'s blood pressure.');
}
