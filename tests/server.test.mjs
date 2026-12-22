import { Bot, patch, sleep, stored } from './bot.mjs';
import assert from 'node:assert/strict';
const tag = Date.now().toString(36).slice(-5); let pass = 0, fail = 0;
const only = process.argv[2];
const test = async (name, f) => { if (only && !name.includes(only)) return; try { await f(); pass++; console.log('ok   ' + name); } catch (e) { fail++; console.log('FAIL ' + name + '\n     ' + (e.stack || e).toString().split('\n').slice(0, 4).join('\n     ')); } };
const mk = async (n, o) => { const b = await new Bot(n + tag).login(); if (o) { await b.connect(); b.close(); await sleep(700); patch(b.id, o); } await b.connect(); return b; };
const total = (bs, id) => bs.reduce((a, b) => a + b.n(id), 0);

// Walks a level the way a careful player does: shoot what is in sight, otherwise close in, floor by floor.
async function clear(a, done, ms = 150000) {
  const t0 = Date.now(), W = a.world.w; let dir = 1; while (!done()) {
    if (Date.now() - t0 > ms) throw new Error(`not cleared, ${a.snap.m.length} left ` + JSON.stringify(a.snap.m) + ' me ' + [a.x / 32 | 0, a.y / 32 | 0]);
    if (a.self.hp < 70) await a.act('eat', { i: 173 }); const near = a.snap.m.filter(m => m[1] !== 'muscle' && Math.abs(m[3] - a.y) < 50).sort((p, q) => Math.abs(p[2] - a.x) - Math.abs(q[2] - a.x))[0];
    if (near && Math.abs(near[2] - a.x) < 380) { await a.act('shoot', { a: Math.atan2(near[3] - a.y + 6, near[2] - a.x) }); await sleep(150); if (Math.abs(near[2] - a.x) > 150) await a.go(near[2]); }
    else if (near) await a.go(near[2]); else if (!a.snap.m.length) await sleep(200); else { const f = Math.floor((a.world.h - 4) - a.y / 32) / 6 | 0, sx = f % 2 === 0 ? W - 6 : 5; if (Math.abs(a.x - sx * 32 - 16) > 10) await a.go(sx * 32 + 16); else await a.jump(); }
  }
}
const T = [
  ['two players share a world and see each other move', async () => {
    const a = await mk('ann'), b = await mk('bob'); assert.equal(a.match, b.match); await a.until(() => a.others[b.id], 'bob');
    const x0 = a.x; await a.walk(56); await b.until(() => b.snap.p.some(p => p[0] === a.id && Math.abs(p[1] - a.x) < 4), 'movement'); assert.ok(a.x > x0 + 90); assert.ok(!a.corrected);
    await a.send(4, { t: 'hey <b>bob</b>' }); await b.until(() => b.log.some(([o, d]) => o === 24 && d.t === 'hey <b>bob</b>'), 'chat'); b.close(); await a.until(() => !a.others[b.id], 'leave'); a.close();
  }],
  ['movement cheats are sent back', async () => {
    const a = await mk('cat'); const y = a.y; await a.send(1, { x: a.x + 900, y, f: 1 }); await a.until(() => a.corrected === 1, 'teleport'); await a.send(1, { x: a.x, y: y + 60, f: 1 }); await a.until(() => a.corrected === 2, 'inside floor');
    await a.send(1, { x: 'NaN', y: null }); await sleep(200); assert.ok(a.snap.p.length); a.close();
  }],
  ['shops check distance, stock, amounts and money', async () => {
    const a = await mk('dan'); await a.until(() => a.self.cash === 150, 'cash'); for (const q of [{ shop: 'market', i: 200, n: 1 }, { shop: 'boutique', i: 231, n: -5 }, { shop: '__proto__', i: 1, n: 1 }]) await a.do('buy', q);
    assert.equal(a.self.cash, 150); await a.walk(34); await a.do('buy', { shop: 'boutique', i: 231, n: -5 }); await a.do('buy', { shop: 'boutique', i: 231, n: 1.5 }); await a.do('buy', { shop: 'boutique', i: 221, n: 1 }); assert.equal(a.self.cash, 150);
    await a.do('buy', { shop: 'boutique', i: 231, n: 1 }); assert.equal(a.self.cash, 120); assert.equal(a.n(231), 1); await a.do('wear', { i: 231 }); assert.equal(a.self.wear.hat, 231); assert.equal(a.n(231), 0); await a.do('wear', { slot: 'constructor' }); a.close();
  }],
  ['farming on your own lot: till, plant, wait, harvest, sell', async () => {
    const lot = 'FARM' + tag.toUpperCase(), a = await mk('eve', { inv: [{ i: 105, n: 1 }, { i: 200, n: 1 }, { i: 151, n: 3 }] }); await a.travel(lot); const [gx, gy] = a.find(100), g = gy + 1, w = a.world.w;
    await a.walk(gx + 1); await a.send(3, { x: gx + 4, y: gy, i: 105 }); await sleep(300);
    for (const x of [1, 2, 3]) { await a.send(3, { x: gx + x, y: g, i: 200 }); await sleep(250); assert.equal(a.world.fg[g * w + gx + x], 140); await a.send(3, { x: gx + x, y: g, i: 151 }); await sleep(250); } assert.equal(a.n(151), 0);
    await a.send(2, { x: gx + 2, y: gy }); await a.until(() => /ripe/.test(a.toast), 'not ripe'); await sleep(81000 / (process.env.GROW_SPEED || 1)); for (const x of [1, 2, 3]) { await a.send(2, { x: gx + x, y: gy }); await sleep(260); } assert.ok(a.n(161) >= 6, 'cane ' + a.n(161)); a.close();
  }],
  ['land: deed protects a lot, access opens it, and it persists', async () => {
    const a = await mk('fay', { inv: [{ i: 105, n: 1 }, { i: 20, n: 50 }, { i: 1020, n: 2 }, { i: 1024, n: 2 }, { i: 102, n: 1 }] }), b = await mk('gus'); const lot = 'LOT' + tag.toUpperCase();
    await a.travel(lot); await b.travel(lot); assert.equal(a.match, b.match); const [gx, gy] = a.find(100); await a.walk(gx + 2);
    await a.send(3, { x: gx + 4, y: gy, i: 105 }); await a.until(() => a.world.fg[gy * 100 + gx + 4] === 105, 'deed'); await a.send(3, { x: gx + 3, y: gy, i: 20 }); await b.until(() => b.world.fg[gy * 100 + gx + 3] === 20, 'block');
    assert.equal(await b.breakTile(gx + 3, gy, 8), false); await a.send(4, { t: `/access ${b.name}` }); await sleep(400); assert.equal(await b.breakTile(gx + 3, gy, 8), true);
    await a.send(3, { x: gx - 1, y: gy, i: 1020 }); await sleep(250); await a.send(3, { x: gx - 1, y: gy, i: 1024 }); await a.until(() => a.world.meta[gy * 100 + gx - 1]?.s === 23, 'splice');
    a.close(); b.close(); await sleep(800); const c = await new Bot(a.name).login(); await c.connect(); assert.equal(c.world.name, lot); assert.equal(c.world.owner, a.name); assert.equal(c.world.fg[gy * 100 + gx + 4], 105); c.close();
  }],
  ['trade is atomic and a last-moment change is refused', async () => {
    const a = await mk('hal', { inv: [{ i: 178, n: 5 }], cash: 100 }), b = await mk('ivy', { inv: [{ i: 170, n: 40 }], cash: 100 });
    await a.do('ask', { id: b.id, what: 'trade' }); await b.do('answer', { what: 'trade', yes: true }); await a.do('trade', { op: 'offer', items: [{ i: 178, n: 5 }], cash: 0 }); await b.do('trade', { op: 'offer', items: [{ i: 170, n: 40 }], cash: 50 });
    await a.do('trade', { op: 'offer', items: [{ i: 178, n: 1 }], cash: 0 }); await b.do('trade', { op: 'ok', saw: [[[178, 5]], 0] }); assert.equal(b.ui.mine.ok, false); await b.do('trade', { op: 'offer', items: [{ i: 170, n: 999 }], cash: 50 }); assert.equal(b.ui.mine.items.length, 0);
    await b.do('trade', { op: 'offer', items: [{ i: 170, n: 40 }], cash: 50 }); await b.do('trade', { op: 'ok', saw: [[[178, 1]], 0] }); await a.do('trade', { op: 'ok', saw: [[[170, 40]], 50] });
    assert.equal(a.n(170), 40); assert.equal(b.n(178), 1); assert.equal(a.self.cash, 150); assert.equal(b.self.cash, 50); assert.equal(total([a, b], 178), 5); a.close(); b.close();
  }],
  ['a second login takes over without copying items', async () => {
    const a = await mk('jon', { inv: [{ i: 178, n: 7 }] }); await a.walk(48); await a.do('drop', { i: 178, n: 7 }); const c = await new Bot(a.name).login(); await c.connect(); await sleep(500); assert.equal(c.n(178), 0); await a.do('drop', { i: 178, n: 1 }).catch(() => {});
    assert.equal(c.drops.filter(d => d.i === 178).reduce((s, d) => s + d.n, 0), 7); await c.walk(46); await c.until(() => c.n(178) === 7, 'pickup'); c.close();
  }],
  ['smuggling pays dirty cash, raises heat and gets you busted', async () => {
    const a = await mk('kim', { world: 'PORT', wear: { mask: 294 }, inv: [{ i: 182, n: 2 }, { i: 183, n: 1 }, { i: 184, n: 2 }] }); await a.walk(114); await a.do('smuggle', { side: 'sell', i: 182, n: 2 }); assert.ok(a.self.dirty > 1500, 'dirty ' + a.self.dirty); assert.ok(a.self.heat >= 40);
    const t = Date.now(); await a.until(() => /BUSTED/.test(a.toast), 'bust', 30000); assert.equal(a.n(183), 0); assert.equal(a.self.heat, 0); console.log('     busted after ' + ((Date.now() - t) / 1000).toFixed(1) + 's'); a.close();
  }],
  ['bank, laundry and the captain', async () => {
    const a = await mk('leo', { world: 'DOWNTOWN', cash: 1000, dirty: 2000, heat: 20 }); await a.walk(39); await a.do('bank', { op: 'in', n: 400 }); assert.equal(a.self.savings, 400); await a.do('bank', { op: 'out', n: 9999 }); assert.equal(a.self.savings, 400); await a.do('bank', { op: 'out', n: 100 }); assert.equal(a.self.cash, 700);
    await a.do('bribe', {}); assert.equal(a.self.dirty, 2000); await a.walk(13); await a.do('launder', { n: 100 }); assert.equal(a.self.dirty, 2000); const h = a.self.heat; await a.do('bribe', {}); assert.equal(a.self.heat, 0); assert.ok(a.self.dirty < 2000 && a.self.dirty >= 2000 - 12 * Math.ceil(h + 1)); a.close();
  }],
  ['duel pays the winner', async () => {
    const a = await mk('max', { cash: 500 }), b = await mk('ned', { cash: 500 }); await a.walk(54); await b.walk(55); await a.do('ask', { id: b.id, what: 'duel', n: 100 }); await b.do('answer', { what: 'duel', yes: true }); for (let k = 0; k < 20 && a.self.cash === 500; k++) { await a.send(2, { x: 55, y: 31 }); await sleep(200); } await sleep(300); assert.equal(a.self.cash, 600); assert.equal(b.self.cash, 400); a.close(); b.close();
  }],
  ['mining the Keys and chopping the Everglades', async () => {
    const a = await mk('oli', { world: 'EVERGLADES', inv: [{ i: 201, n: 1 }, { i: 202, n: 1 }] }); const tr = a.world.fg.map((v, i) => v === 131 ? i % 180 : 0).filter(x => x > 25)[0]; await a.walk(tr - 1); await a.do('hold', { i: 201 }); assert.ok(await a.breakTile(tr, 29)); await sleep(300); assert.ok(a.n(171) > 0); a.close(); await sleep(500);
    patch(a.id, { world: 'KEYS' }); const c = await new Bot(a.name).login(); await c.connect(); await c.do('hold', { i: 202 }); await c.walk(44); for (let y = 26; y < 31; y++) { await c.breakTile(44, y); await c.walk(44); } assert.ok((c.self.stats.mine || 0) >= 1, 'mined ' + JSON.stringify(c.self.stats)); c.close();
  }],
  ['hits: rank gate, clear, pay and payout by the server', async () => {
    const a = await mk('pam', { inv: [{ i: 213, n: 1 }, { i: 206, n: 200 }, { i: 173, n: 60 }] }); await a.do('travel', { to: 'MANSION' }); assert.match(a.toast, /only opens/); await a.travel('MOTEL'); assert.ok(a.snap.m.length || (await sleep(300), a.snap.m.length)); const d0 = a.self.dirty;
    await a.do('hold', { i: 213 }); await clear(a, () => a.log.some(([o, d]) => o === 28 && d.kind === 'hit_end')); const e = a.log.find(([o, d]) => o === 28 && d.kind === 'hit_end')[1]; assert.equal(e.kills, e.total); assert.ok(e.pay >= 180 && a.self.dirty >= d0 + e.pay); assert.ok(a.self.stats['hit:MOTEL'] === 1); assert.ok(a.self.respect > 20); console.log('     motel: rank ' + e.rank + ', $' + e.pay + ', ' + e.secs + 's, ' + e.deaths + ' deaths'); a.close();
  }],
  ['fists knock down, a second blow executes, a thrown bat flies', async () => {
    const a = await mk('quin', { world: 'LITTLEHAVANA', inv: [{ i: 204, n: 1 }, { i: 173, n: 20 }] }); await a.walk(95); await a.until(() => a.snap.m.some(m => m[1] === 'thug'), 'thugs', 9000); const kills = () => a.log.filter(([o, d]) => o === 26 && d.k === 'kill' && d.by === a.id);
    for (let k = 0; k < 260 && !kills().some(([, d]) => d.how === 'execute'); k++) { const m = a.snap.m.filter(q => q[1] === 'thug').sort((p, q) => Math.abs(p[2] - a.x) - Math.abs(q[2] - a.x))[0]; if (!m) { await sleep(200); continue; } if (Math.abs(m[2] - a.x) > 44) await a.go(m[2]); else { await a.send(2, { x: Math.floor(m[2] / 32), y: Math.floor(m[3] / 32) }); await sleep(180); } if (a.self.hp < 60) await a.act('eat', { i: 173 }); }
    assert.ok(kills().some(([, d]) => d.how === 'execute'), 'execution'); assert.ok(a.self.dirty > 0); await a.do('hold', { i: 204 }); const had = a.n(204); await a.do('fling', { a: -0.4 }); assert.equal(a.n(204), had - 1); assert.ok(a.log.some(([o, d]) => o === 26 && d.k === 'throw' && d.i === 204)); a.close();
  }],
  ['fronts: take over, collect, stock, guard', async () => {
    const a = await mk('rex', { world: 'LITTLEHAVANA', inv: [{ i: 213, n: 1 }, { i: 206, n: 200 }, { i: 186, n: 30 }, { i: 173, n: 60 }], dirty: 1000 }); await a.walk(78); await a.do('hold', { i: 213 });
    await a.do('front', { use: 'news' }); if (a.ui.mine) throw new Error('already mine'); await a.do('front', { use: 'shop:arms', op: 'take' }); await a.do('front', { use: 'news', op: 'take' }); if (/police around/.test(a.toast)) { console.log('     skipped: taken minutes ago by an earlier run'); a.close(); return; }
    await clear(a, () => a.self.stats.fronts); await a.walk(78); await a.do('front', { use: 'news' }); assert.equal(a.ui.mine, true); const d = a.self.dirty; await a.do('front', { use: 'news', op: 'stock', i: 186, n: 20 }); assert.equal(a.n(186), 10); await a.do('front', { use: 'news', op: 'guard' }); assert.ok(a.self.dirty <= d - 380); assert.equal(a.ui.guards, 1);
    const r = JSON.parse((await a.socket.rpc('city', '')).payload); assert.ok(r.turf.LITTLEHAVANA[a.name], JSON.stringify(r.turf)); a.close();
  }],
  ['crews: found, invite, safe, chat, leave', async () => {
    const a = await mk('sam', { cash: 900, dirty: 700 }), b = await mk('tom', { dirty: 50 }), name = 'Crew ' + tag; await a.do('crew', { op: 'create', name, color: '2ee6ff' }); assert.equal(a.self.crew.name, name); assert.equal(a.self.cash, 900 - 500 + 0);
    await a.do('crew', { op: 'in', n: 600 }); assert.equal(a.self.dirty, 100); assert.equal(a.ui.bank, 600); await a.do('ask', { id: b.id, what: 'crew' }); await b.do('answer', { what: 'crew', yes: true }); assert.equal(b.self.crew.name, name);
    await b.do('crew', { op: 'out', n: 100 }); assert.equal(b.self.dirty, 50); await a.do('crew', { op: 'out', n: 601 }); assert.equal(a.self.dirty, 100); let heard = ''; a.socket.onnotification = n => { heard = n.content.t; }; await b.send(4, { t: '/c midnight' }); await a.until(() => heard === 'midnight', 'crew chat');
    await a.do('crew', { op: 'leave' }); assert.equal(a.self.crew, 0); await b.do('crew', { op: 'out', n: 600 }); assert.equal(b.self.dirty, 650); await b.do('crew', { op: 'leave' }); a.close(); b.close();
  }],
  ['Night Run is judged by the server', async () => {
    const a = await mk('uma', { world: 'DOWNTOWN' }), b = await mk('vic', { world: 'DOWNTOWN' }); await Promise.all([a.walk(135), b.walk(135)]); await a.do('run', { op: 'start' }); await b.do('run', { op: 'start' }); const { rows, lead } = a.ui, t0 = Date.now() - 520 + lead;
    for (const [t, blocked, bag] of rows) { await sleep(Math.max(0, t0 + t - 330 - Date.now())); await a.act('run', { op: 'lane', l: bag >= 0 ? bag : [0, 1, 2, 3].find(l => !(blocked & (1 << l))) }); }
    await a.until(() => a.ui.kind === 'run_end', 'end', 9000); assert.ok(a.ui.ok, JSON.stringify(a.ui)); assert.ok(a.ui.hits === 0 && a.ui.bags > 3); assert.ok(a.self.dirty >= 200); const e = b.log.find(([o, d]) => o === 28 && d.kind === 'run_end')[1]; assert.equal(e.ok, false); a.close(); b.close();
  }],
  ['player killing only happens in the wild', async () => {
    const o = { inv: [{ i: 213, n: 1 }, { i: 206, n: 100 }], dirty: 1000 }, a = await mk('wes', o), b = await mk('xan', o); await a.do('hold', { i: 213 }); await sleep(4200); const at = () => Math.atan2(b.y - a.y, b.x - a.x); for (const x of [[a, 54], [b, 57]]) await x[0].walk(x[1]); for (let k = 0; k < 4; k++) await a.do('shoot', { a: 0 }, 200); assert.equal(b.self.hp, 100);
    await a.travel('PORT'); await b.travel('PORT'); await a.walk(52); await b.walk(55); await a.do('hold', { i: 213 }); await sleep(3000); for (let k = 0; k < 14 && b.self.dirty === 1000; k++) await a.do('shoot', { a: at() }, 180); assert.equal(b.self.dirty, 750); assert.ok(a.self.dirty >= 1250); a.close(); b.close();
  }],
  ['players and lots from the first version are brought along', async () => {
    const a = await new Bot('yas' + tag).login(); await a.connect(); a.close(); await sleep(700); patch(a.id, { v: 1, inv: [{ i: 160, n: 10, x: 5 }, { i: 178, n: 2 }], term: [{ amt: 100, day: 1 }], energy: 3, cool: 50, cash: 10, bounty: 5 }); const c = await new Bot(a.name).login(); await c.connect(); assert.equal(c.self.cash, 10 + 5 + 100 + 80); assert.equal(c.n(178), 2); assert.equal(c.n(208), 1); assert.equal(c.self.respect, 0); c.close();
  }],
  ['muscle follows you and mask ranks hold', async () => {
    const a = await mk('zed', { world: 'CLUB', dirty: 3000, respect: 60 }); await a.walk(17); await a.do('buy', { shop: 'masks', i: 291, n: 1 }); assert.equal(a.n(291), 1); assert.equal(a.self.dirty, 2400); await a.do('buy', { shop: 'masks', i: 293, n: 1 }); assert.equal(a.n(293), 0);
    await a.walk(74); for (let k = 0; k < 3; k++) await a.do('hire'); assert.equal(a.self.guards, 2); assert.equal(a.self.dirty, 1700); await a.travel('OCEANDRIVE'); await sleep(300); assert.equal(a.snap.m.filter(m => m[1] === 'muscle').length, 2); a.close();
  }],
];
await Promise.all(T.map(([n, f]) => test(n, f)));
console.log(`${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
