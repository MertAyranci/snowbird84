// Everything a player can do from a menu. Each handler re-checks distance, ownership and money.
import { E, SEED, gameDay, item, sellPrice, smugglePrice } from './content';
import { INV, Player, addTo, countIn, look, takeFrom, trunkCap } from './player';
import { Game, Trade, int } from './match';
import { contraband } from './mobs';
import { S, TILE } from './protocol';
import { SYS } from './store';
import { World } from './world';

type Fn = (g: Game, p: Player, q: any, now: number) => void;
const amount = (n: any, max = 1e9): number => int(n) && n > 0 && n <= max ? n : 0;
const other = (g: Game, p: Player, id: any, dist = 220): Player | undefined => { const o = typeof id === 'string' ? g.players[id] : undefined; return o && o !== p && Math.abs(o.x - p.x) < dist && Math.abs(o.y - p.y) < dist ? o : undefined; };
const lookChange = (g: Game, p: Player) => { p.dirtySelf = true; g.send(S.LOOK, look(p)); };
const locked = (p: Player, id: number) => !!item(id)!.trunk && p.trunk.length > 0;

function shopNear(g: Game, p: Player, s: any) { const shop = typeof s === 'string' && Object.prototype.hasOwnProperty.call(E.shops, s) ? E.shops[s] : null; return shop && g.near(p, 'shop:' + s) >= 0 ? shop : null; }
function reach(g: Game, p: Player, q: any, use: string): number { if (!int(q.x) || !int(q.y)) return -1; const w = g.w, i = q.y * w.w + q.x, k = q.x >= 0 && q.y >= 0 && q.x < w.w && q.y < w.h ? item(w.fg[i]) : undefined; return k && (k.use === use || k.kind === use) && Math.abs(q.x * TILE + 16 - p.x) < 5 * TILE && Math.abs(q.y * TILE + 16 - p.y) < 5 * TILE ? i : -1; }

function safeUi(g: Game, p: Player, i: number) { g.ui(p, { kind: 'safe', x: i % g.w.w, y: Math.floor(i / g.w.w), items: g.w.meta[i].items || [] }); }
function tradeUi(g: Game, t: Trade) { for (const id of [t.a, t.b]) { const p = g.players[id], o = g.players[id === t.a ? t.b : t.a]; if (p && o) g.ui(p, { kind: 'trade', with: o.name, mine: t.o[p.id], theirs: t.o[o.id] }); } }
function courtUi(g: Game, p: Player) {
  const w: World = g.w; g.ui(p, { kind: 'court', bounty: p.bounty, lots: p.lots, here: w.name });
}
const REPORTS = 5;

const F: { [k: string]: Fn } = {
  look(g, p, q) { if (p.look) return; const n = (v: any, m: number) => int(v) && v >= 0 && v < m ? v : 0; p.look = { g: n(q.g, 2), hair: n(q.hair, 8), skin: n(q.skin, 5), style: ['disco', 'beach', 'cafe'].indexOf(q.style) >= 0 ? q.style : 'beach' }; lookChange(g, p); },
  hold(g, p, q) { p.hold = int(q.i) && countIn(p.inv, q.i) ? q.i : 0; g.send(S.LOOK, look(p)); },
  shoot(g, p, q, now) { g.shoot(p, now); },
  emote(g, p, q) { if (['wave', 'dance', 'laugh', 'shrug'].indexOf(q.e) >= 0) g.fx({ k: 'emote', id: p.id, e: q.e }); },
  open(g, p, q, now) {
    if (!int(q.x) || !int(q.y)) return; const w = g.w, i = q.y * w.w + q.x, k = item(w.fg[i]); if (!k || Math.abs(q.x * TILE + 16 - p.x) > 5 * TILE || Math.abs(q.y * TILE + 16 - p.y) > 5 * TILE) return;
    const m = w.meta[i] || {}, u = k.use || '';
    if (k.chill) { const st = p.look && p.look.style; if (st !== k.chill) return g.toast(p, `Not your style. You unwind ${st === 'disco' ? 'on a dance floor' : st === 'cafe' ? 'at a domino table' : 'on a beach lounger'}.`); p.chill = k.chill; p.dirtySelf = true; return g.fx({ k: 'emote', id: p.id, e: k.chill === 'disco' ? 'dance' : 'relax' }); }
    if (k.kind === 'door') return g.mayBuild(p) ? g.ui(p, { kind: 'door', x: q.x, y: q.y, pub: !!m.pub, names: m.names || [] }) : g.toast(p, g.canPass(p, i) ? 'Come on in.' : 'Private. You are not on the list.', !g.canPass(p, i));
    if (u.indexOf('shop:') === 0) { const s = u.slice(5), shop = E.shops[s]; return g.ui(p, { kind: 'shop', shop: s, title: shop.title, sell: shop.sell.map((id: number) => [id, item(id)!.price]), buy: shop.buy.map((id: number) => [id, sellPrice(id, now, p.cool)]) }); }
    if (u.indexOf('smuggle:') === 0) { const side = u.slice(8) as 'buy' | 'sell'; return g.ui(p, { kind: 'smuggle', side, rows: E.smuggle.map((r: any) => [r.item, smugglePrice(r.item, now, side)]) }); }
    if (u === 'bank') return g.ui(p, { kind: 'bank' }); if (u === 'dice') return g.ui(p, { kind: 'dice' }); if (u === 'launder') return g.ui(p, { kind: 'launder', cut: E.launderCut });
    if (u === 'court') return courtUi(g, p); if (u === 'news') return F.news(g, p, {}, now); if (u === 'arcade') return g.ui(p, { kind: 'arcade' });
    if (u === 'payphone') return F.phone(g, p, q, now); if (u === 'kitchen') return g.ui(p, { kind: 'craft' });
    if (u === 'sign') return g.ui(p, { kind: 'sign', x: q.x, y: q.y, t: m.t || '', edit: g.mayBuild(p) });
    if (u === 'safe') return g.mayBuild(p) ? safeUi(g, p, i) : g.toast(p, 'The safe is locked.', true);
    if (u === 'counter') return g.mayBuild(p) ? g.ui(p, { kind: 'counter', x: q.x, y: q.y, amt: m.amt || 0, left: m.amt ? Math.max(0, Math.ceil((E.counterMs - (now - (m.at || 0))) / 1000)) : 0, cut: E.counterCut }) : undefined;
    if (u === 'deed') return g.ui(p, { kind: 'deed', owner: w.ownerName, mine: g.owns(p), access: w.access, deals: w.deals.filter(d => d.until > now).map(d => [d.id, d.name, d.share, d.until]), vault: g.owns(p) ? w.vault : [] });
  },
  // --- shops and crafting ---
  buy(g, p, q) {
    const shop = shopNear(g, p, q.shop), n = amount(q.n, 200); if (!shop || !n || shop.sell.indexOf(q.i) < 0) return; const it = item(q.i)!, cost = it.price! * n;
    if (p.cash < cost) return g.toast(p, 'Not enough clean cash.', true); if (!g.give(p, q.i, n)) return g.toast(p, 'Your bag is full.', true);
    p.cash -= cost; g.toast(p, `Bought ${n} x ${it.name} for $${cost}.`); if (it.kind === 'vehicle') g.headline(`${p.name} was seen leaving Ocean Motors with a new ${it.name.replace(' Title', '').toLowerCase()}.`);
  },
  sell(g, p, q, now) {
    const shop = shopNear(g, p, q.shop), n = amount(q.n, 6400); if (!shop || !n || shop.buy.indexOf(q.i) < 0 || !g.take(p, q.i, n)) return;
    const pay = sellPrice(q.i, now, p.cool) * n; p.cash += pay; g.bump(p, 'sold', n); g.toast(p, `Sold ${n} x ${item(q.i)!.name} for $${pay}.`);
  },
  craft(g, p, q, now) {
    const r = int(q.r) ? E.recipes[q.r] : null; if (!r) return; if (r.at && g.near(p, r.at) < 0) return g.toast(p, 'You need a cafe kitchen for that.', true);
    if (p.ask.craft && p.ask.craft > now) return g.toast(p, `Busy for ${Math.ceil((p.ask.craft - now) / 1000)} more seconds.`, true);
    for (const [i, n] of r.in) if (countIn(p.inv, i) < n) return g.toast(p, 'You are missing materials.', true);
    for (const [i, n] of r.in) g.take(p, i, n); g.giveOrDrop(p, r.out[0], r.out[1]); p.ask.craft = now + (r.secs || 1) * 1000; g.bump(p, 'craft', 1); g.toast(p, `Made ${r.out[1]} x ${item(r.out[0])!.name}.`);
    g.ui(p, { kind: 'craft_wait', secs: r.secs || 1 });
  },
  eat(g, p, q, now) {
    const it = item(q.i); if (!it || !it.food || !countIn(p.inv, q.i)) return; p.ate = p.ate.filter(t => now - t < E.foodWindowMs);
    if (p.ate.length >= E.foodMax) return g.toast(p, `You are full. Try again in ${Math.ceil((E.foodWindowMs - (now - p.ate[0])) / 60000)} minutes.`, true);
    if (p.energy >= 100) return g.toast(p, 'You are not hungry.'); g.take(p, q.i, 1); p.ate.push(now); p.energy = Math.min(100, p.energy + it.food); p.hp = p.duel ? p.hp : Math.min(100, p.hp + 20); g.fx({ k: 'eat', id: p.id, x: p.x, y: p.y });
  },
  wear(g, p, q) {
    const it = item(q.i); if (it && it.slot && countIn(p.inv, q.i)) { const old = p.wear[it.slot]; g.take(p, q.i, 1); p.wear[it.slot] = q.i; if (old) g.giveOrDrop(p, old, 1); return lookChange(g, p); }
    if (typeof q.slot === 'string' && Object.prototype.hasOwnProperty.call(p.wear, q.slot)) { const id = p.wear[q.slot]; if (!g.give(p, id, 1)) return g.toast(p, 'Your bag is full.', true); delete p.wear[q.slot]; lookChange(g, p); }
  },
  ride(g, p, q) {
    if (p.ride) { p.ride = 0; return lookChange(g, p); } if (g.w.indoor) return g.toast(p, 'Not in the club.', true);
    let best = 0; for (const s of p.inv) { const v = item(s.i)!; if (v.kind === 'vehicle' && !v.boat && !v.plane && (!best || v.speed! > item(best)!.speed!)) best = s.i; }
    if (!best) return g.toast(p, 'You need a scooter or convertible title. See Ocean Motors downtown.', true); p.ride = best; p.chill = undefined; lookChange(g, p);
  },
  trunk(g, p, q) {
    const n = amount(q.n, 6400), cap = trunkCap(p); if (!n || !cap || !item(q.i)) return; if (item(q.i)!.kind === 'vehicle') return;
    if (q.out) { if (countIn(p.trunk, q.i) < n) return; const x = (p.trunk.find(s => s.i === q.i) || {} as any).x; if (!addTo(p.inv, INV, q.i, n, x)) return g.toast(p, 'Your bag is full.', true); takeFrom(p.trunk, q.i, n); }
    else { if (countIn(p.inv, q.i) < n) return; const x = (p.inv.find(s => s.i === q.i) || {} as any).x; if (!addTo(p.trunk, cap, q.i, n, x)) return g.toast(p, 'The trunk is full.', true); g.take(p, q.i, n); } p.dirtySelf = true;
  },
  risk(g, p, q) { p.risk = int(q.i) && countIn(p.inv, q.i) ? q.i : 0; p.dirtySelf = true; },
  drop(g, p, q) { const n = amount(q.n, 200); if (!n || !item(q.i)) return; if (locked(p, q.i)) return g.toast(p, 'Empty the trunk first.', true); if (g.take(p, q.i, n)) g.drop(q.i, n, p.x + p.f * 44, p.y); },
  trash(g, p, q) { const n = amount(q.n, 200); if (n && item(q.i) && !locked(p, q.i) && g.take(p, q.i, n)) g.toast(p, 'Tossed.'); },
  // --- money ---
  bank(g, p, q, now) {
    if (g.near(p, 'bank') < 0) return; const n = amount(q.n); if (q.op !== 'claim' && !n) return;
    if (q.op === 'in' && p.cash >= n) { p.cash -= n; p.savings += n; } else if (q.op === 'out' && p.savings >= n) { p.savings -= n; p.cash += n; }
    else if (q.op === 'term' && p.cash >= n && n >= 50 && p.term.length < 5) { p.cash -= n; p.term.push({ amt: n, due: gameDay(now) + E.bank.termDays }); }
    else if (q.op === 'claim') { const d = gameDay(now); let got = 0; p.term = p.term.filter(t => { if (t.due > d) return true; got += Math.floor(t.amt * (1 + E.bank.termRate)); return false; }); if (!got) return g.toast(p, 'Nothing has matured yet.'); p.cash += got; g.toast(p, `Collected $${got}.`); }
    else return g.toast(p, 'The teller shakes their head.', true); p.dirtySelf = true;
  },
  launder(g, p, q) { const n = amount(q.n); if (!n || g.near(p, 'launder') < 0 || p.dirty < n) return; const c = Math.floor(n * (1 - E.launderCut)); p.dirty -= n; p.cash += c; g.bump(p, 'laundered', n); g.toast(p, `$${n} in, $${c} out. Squeaky clean.`); },
  counter(g, p, q, now) {
    const i = reach(g, p, q, 'counter'); if (i < 0 || !g.mayBuild(p)) return; const m = g.w.meta[i] || (g.w.meta[i] = {});
    if (m.amt) { if (now - (m.at || 0) < E.counterMs) return g.toast(p, 'Still counting.'); const c = Math.floor(m.amt * (1 - E.counterCut)); p.cash += c; g.bump(p, 'laundered', m.amt); m.amt = 0; g.toast(p, `Counted and clean: $${c}.`); }
    else { const n = amount(q.n, E.counterMax); if (!n || p.dirty < n) return g.toast(p, `Feed it up to $${E.counterMax} of dirty cash.`, true); p.dirty -= n; m.amt = n; m.at = now; g.toast(p, 'The machine starts to flutter. Come back in five minutes.'); } g.wDirty = true; p.dirtySelf = true; g.ui(p, { kind: 'close' });
  },
  smuggle(g, p, q, now) {
    const side = q.side === 'sell' ? 'sell' : 'buy', n = amount(q.n, 200), price = smugglePrice(q.i, now, side); if (!n || !price || g.near(p, 'smuggle:' + side) < 0) return; const it = item(q.i)!;
    if (side === 'buy') { const cost = price * n, d = Math.min(p.dirty, cost); if (p.dirty + p.cash < cost) return g.toast(p, 'Come back with money.', true); if (!g.give(p, q.i, n)) return g.toast(p, 'Your bag is full.', true); p.dirty -= d; p.cash -= cost - d; g.toast(p, `${n} x ${it.name}. Get it to the port.`); }
    else { if (!g.take(p, q.i, n)) return; const pay = price * n; p.dirty += pay; p.heat = Math.min(100, p.heat + it.heat! * n); g.bump(p, 'smuggled', n); g.fx({ k: 'cash', x: p.x, y: p.y - 30, n: pay }); g.toast(p, `$${pay} in dirty cash. Launder it downtown.`); if (pay >= 3000) g.headline('Police report a suspicious amount of cash changing hands at the port.'); }
  },
  dice(g, p, q) {
    const n = amount(q.n, E.dice.max); if (g.near(p, 'dice') < 0 || n < E.dice.min) return g.toast(p, `Bets are $${E.dice.min} to $${E.dice.max}.`, true); if (p.cash < n) return g.toast(p, 'Not enough clean cash.', true);
    const r = () => 1 + Math.floor(Math.random() * 6), me = [r(), r()], house = [r(), r()], win = me[0] + me[1] > house[0] + house[1]; p.cash += win ? n : -n; p.dirtySelf = true; g.ui(p, { kind: 'dice', me, house, win, n }); g.fx({ k: 'dice', id: p.id, me, win });
  },
  phone(g, p) {
    if (g.near(p, 'payphone') < 0 && !countIn(p.inv, 270)) return;
    if (!p.job) { const pool = [160, 161, 162, 163, 170, 171, 177, 175, 172, 180], i = pool[Math.floor(Math.random() * pool.length)], pr = item(i)!.price!, n = Math.max(1, Math.round((60 + Math.random() * 140) / pr)); p.job = { i, n, pay: Math.round(pr * n * 1.7) + 15 }; p.dirtySelf = true; }
    g.ui(p, { kind: 'phone', job: p.job });
  },
  job(g, p, q) {
    if (g.near(p, 'payphone') < 0 && !countIn(p.inv, 270)) return; const j = p.job; if (!j) return; if (q.op === 'drop') { p.job = undefined; p.dirtySelf = true; return g.ui(p, { kind: 'close' }); }
    if (!g.take(p, j.i, j.n)) return g.toast(p, 'You do not have the goods yet.', true); p.cash += j.pay; p.job = undefined; g.bump(p, 'jobs', 1); g.toast(p, `Job done. $${j.pay}.`); g.ui(p, { kind: 'close' });
  },
  // --- court ---
  court(g, p, q, now) {
    if (g.near(p, 'court') < 0) return;
    if (q.op === 'bounty') { if (!p.bounty) return g.toast(p, 'No bounties on file.'); g.toast(p, `The clerk counts out $${p.bounty}.`); p.cash += p.bounty; p.bounty = 0; p.dirtySelf = true; return courtUi(g, p); }
    if (q.op === 'report') { const name = ('' + q.name).slice(0, 20), t = ('' + q.t).slice(0, 300); if (!t || now - (p.ask.report || 0) < 60000 / REPORTS) return; p.ask.report = now; g.nk.storageWrite([{ collection: 'reports', key: now + '-' + p.id.slice(0, 8), userId: SYS, value: { from: p.name, about: name, t }, permissionRead: 0, permissionWrite: 0 }]); g.toast(p, 'Your petition was filed.'); }
  },
  // --- land ---
  access(g, p, q) {
    if (!g.owns(p)) return g.toast(p, 'Only the deed holder can do that.', true); const n = ('' + (q.name || '')).trim().toLowerCase().slice(0, 20); if (!n) return; g.w.access = g.w.access.filter(a => a !== n); if (q.on) { if (g.w.access.length >= 30) return; g.w.access.push(n); } g.wDirty = true; g.sendOwner(); g.toast(p, q.on ? `${n} may build here.` : `${n} may no longer build here.`);
  },
  deal(g, p, q, now) { // a handshake deal: the worker farms and digs here for a share, the rest goes to the lot vault
    if (!g.owns(p)) return; if (q.op === 'end') { g.w.deals = g.w.deals.filter(d => d.id !== q.id); g.wDirty = true; return; }
    const name = ('' + q.name).trim().toLowerCase(), o = g.list().find(x => x.name.toLowerCase() === name), share = amount(q.share, 90), days = amount(q.days, 30); if (!o || o === p) return g.toast(p, 'They have to be here to shake on it.', true); if (share < 10 || !days) return;
    o.ask.deal = { from: p.id, share, days, at: now }; g.ui(o, { kind: 'ask', what: 'deal', from: p.id, t: `${p.name} offers a handshake deal: farm and dig here for ${days} days and keep ${share}% of everything.` }); g.toast(p, `Offer sent to ${o.name}.`);
  },
  vault(g, p) { if (!g.owns(p) || g.near(p, 'deed') < 0) return; const w = g.w; for (let k = w.vault.length - 1; k >= 0; k--) if (g.give(p, w.vault[k].i, w.vault[k].n)) w.vault.splice(k, 1); g.wDirty = true; g.ui(p, { kind: 'close' }); },
  door(g, p, q) { const i = reach(g, p, q, 'door'); if (i < 0 || !g.mayBuild(p)) return; g.w.meta[i] = { pub: !!q.pub, names: (Array.isArray(q.names) ? q.names : []).slice(0, 20).map((n: any) => ('' + n).trim().toLowerCase().slice(0, 20)).filter((n: string) => n) }; g.changed[i] = true; g.wDirty = true; },
  sign(g, p, q) { const i = reach(g, p, q, 'sign'); if (i < 0 || !g.mayBuild(p)) return; g.w.meta[i] = { t: ('' + (q.t || '')).slice(0, 120) }; g.changed[i] = true; g.wDirty = true; },
  safe(g, p, q) {
    const i = reach(g, p, q, 'safe'), n = amount(q.n, 6400); if (i < 0 || !n || !g.mayBuild(p) || !item(q.i)) return; const m = g.w.meta[i] || (g.w.meta[i] = {}), box = m.items || (m.items = []);
    if (q.out) { if (countIn(box, q.i) < n) return; const x = (box.find(s => s.i === q.i) || {} as any).x; if (!addTo(p.inv, INV, q.i, n, x)) return g.toast(p, 'Your bag is full.', true); takeFrom(box, q.i, n); }
    else { if (locked(p, q.i) || countIn(p.inv, q.i) < n) return; const x = (p.inv.find(s => s.i === q.i) || {} as any).x; if (!addTo(box, 20, q.i, n, x)) return g.toast(p, 'The safe is full.', true); g.take(p, q.i, n); } p.dirtySelf = true; g.wDirty = true; safeUi(g, p, i);
  },
  // --- between players ---
  ask(g, p, q, now) {
    const o = other(g, p, q.id); if (!o || (q.what !== 'trade' && q.what !== 'duel') || p.trade || o.trade || p.duel || o.duel) return; if (now - (p.ask.last || 0) < 2000) return; p.ask.last = now;
    const stake = q.what === 'duel' ? (int(q.n) && q.n >= 0 ? Math.min(q.n, 100000) : 0) : 0; if (stake > p.cash || stake > o.cash) return g.toast(p, 'One of you cannot cover that stake.', true);
    o.ask[q.what] = { from: p.id, stake, at: now }; g.ui(o, { kind: 'ask', what: q.what, from: p.id, t: q.what === 'trade' ? `${p.name} wants to trade.` : `${p.name} challenges you to a duel for $${stake}.` }); g.toast(p, 'Asked. Waiting for an answer.');
  },
  answer(g, p, q, now) {
    const what = ['trade', 'duel', 'deal'].indexOf(q.what) >= 0 ? q.what : '', a = what ? p.ask[what] : null; if (!a) return; delete p.ask[what]; const o = other(g, p, a.from, what === 'deal' ? 1e6 : 400); if (!o || now - a.at > 30000) return g.toast(p, 'That offer is gone.', true); if (!q.yes) return g.toast(o, `${p.name} said no.`, true);
    if (what === 'deal') { if (!g.owns(o)) return; g.w.deals = g.w.deals.filter(d => d.worker !== p.id && d.until > now); g.w.deals.push({ id: g.w.seq++, worker: p.id, name: p.name, share: a.share, until: now + a.days * E.dayMs }); g.wDirty = true; return g.say(`${o.name} and ${p.name} shook on a deal.`); }
    if (p.trade || o.trade || p.duel || o.duel) return;
    if (what === 'trade') { const t: Trade = { id: g.w.seq++, a: o.id, b: p.id, o: {} }; t.o[o.id] = { items: [], cash: 0, ok: false }; t.o[p.id] = { items: [], cash: 0, ok: false }; g.trades[t.id] = t; p.trade = o.trade = t.id; return tradeUi(g, t); }
    if (a.stake > p.cash || a.stake > o.cash) return; p.duel = o.id; o.duel = p.id; p.duelStake = o.duelStake = a.stake; p.hp = o.hp = 100; p.dirtySelf = o.dirtySelf = true; g.say(`Duel! ${o.name} against ${p.name} for $${a.stake}.`);
  },
  trade(g, p, q) {
    const t = p.trade ? g.trades[p.trade] : undefined; if (!t) return; const oid = t.a === p.id ? t.b : t.a, o = g.players[oid], me = t.o[p.id], th = t.o[oid]; if (!o || q.op === 'cancel') return g.endTrade(p, 'The trade was called off.');
    if (q.op === 'offer') {
      const items: any[] = []; for (const r of Array.isArray(q.items) ? q.items.slice(0, 8) : []) { const n = amount(r && r.n, 6400); if (!n || !item(r.i) || items.some(s => s.i === r.i) || countIn(p.inv, r.i) < n || locked(p, r.i)) continue; items.push({ i: r.i, n }); }
      me.items = items; me.cash = int(q.cash) && q.cash >= 0 ? Math.min(q.cash, p.cash) : 0; me.ok = th.ok = false; return tradeUi(g, t);
    }
    if (q.op !== 'ok') return;
    // The client sends back what it saw, so an offer changed at the last moment is never accepted by accident.
    if (JSON.stringify([th.items.map(s => [s.i, s.n]), th.cash]) !== JSON.stringify(q.saw)) return tradeUi(g, t); me.ok = true; if (!th.ok) return tradeUi(g, t);
    const pi = JSON.parse(JSON.stringify(p.inv)), oi = JSON.parse(JSON.stringify(o.inv)); let ok = p.cash >= me.cash && o.cash >= th.cash;
    const mx = me.items.map(s => (p.inv.find(v => v.i === s.i) || {} as any).x), tx = th.items.map(s => (o.inv.find(v => v.i === s.i) || {} as any).x);
    for (const s of me.items) ok = ok && !locked(p, s.i) && takeFrom(pi, s.i, s.n); for (const s of th.items) ok = ok && !locked(o, s.i) && takeFrom(oi, s.i, s.n);
    me.items.forEach((s, k) => { ok = ok && addTo(oi, INV, s.i, s.n, mx[k]); }); th.items.forEach((s, k) => { ok = ok && addTo(pi, INV, s.i, s.n, tx[k]); });
    if (!ok) return g.endTrade(p, 'The trade fell through: missing goods or a full bag.');
    p.inv = pi; o.inv = oi; p.cash += th.cash - me.cash; o.cash += me.cash - th.cash; for (const v of [p, o]) { if (!countIn(v.inv, v.hold)) v.hold = 0; lookChange(g, v); g.bump(v, 'trades', 1); } g.endTrade(p, 'Pleasure doing business.');
  },
  // --- the city ---
  news(g, p, _q, now) {
    if (g.near(p, 'news') < 0 && !_q.any) return; const day = gameDay(now), keys = []; for (let d = day; d > day - 7; d--) keys.push({ collection: 'news', key: '' + d, userId: SYS }); const by: any = {}; for (const r of g.nk.storageRead(keys)) by[r.key] = (r.value as any).lines;
    g.ui(p, { kind: 'news', day, issues: keys.map(k => [+k.key, by[k.key] || [], E.smuggle.length ? [160, 163, 171, 178].map(id => [id, sellPrice(id, +k.key * E.dayMs + 1, 0)]) : []]) });
  },
  travel(g, p, q) {
    const raw = ('' + (q.to || '')).toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 16); if (!raw) return; if (p.duel) return g.toast(p, 'Finish the duel first.', true); const z = E.zones[raw], from = p.lastZone, w = g.w; if (raw === w.name) return g.toast(p, 'You are already here.');
    let cost = 0;
    if (z) {
      const has = (f: string) => p.inv.some(s => !!(item(s.i) as any)[f]), coast = ['OCEANDRIVE', 'PORT', 'KEYS'], road = E.zones[from].roads.indexOf(raw) >= 0 || raw === from;
      const boat = has('boat') && coast.indexOf(raw) >= 0 && coast.indexOf(from) >= 0, plane = has('plane');
      if (!road && !boat && !plane) return g.toast(p, `There is no road from ${E.zones[from].name} to ${z.name}. Go through a neighbouring stop.`, true);
      cost = plane || boat || raw === from ? 0 : p.inv.some(s => item(s.i)!.kind === 'vehicle') ? 2 : E.energy.travel;
    } else if (raw.length < 3) return g.toast(p, 'Lot names need at least three letters.', true);
    if (cost && p.energy < cost) { if (p.energy < 1) return g.toast(p, 'Too tired to travel. Rest a minute.', true); cost = Math.floor(p.energy); }
    p.energy -= cost; p.world = raw; g.bump(p, 'visit', 1); const pres = p; g.save(); g.send(S.GO, { to: raw }, pres);
  },
};
export function act(g: Game, p: Player, q: any, now: number) { if (typeof q.k === 'string' && Object.prototype.hasOwnProperty.call(F, q.k)) F[q.k](g, p, q, now); }
