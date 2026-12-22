import { Bot, patch, sleep, stored } from './bot.mjs';
import assert from 'node:assert/strict';
const tag = Date.now().toString(36).slice(-5); let pass = 0, fail = 0;
const only = process.argv[2];
const test = async (name, f) => { if (only && !name.includes(only)) return; try { await f(); pass++; console.log('ok   ' + name); } catch (e) { fail++; console.log('FAIL ' + name + '\n     ' + (e.stack || e).toString().split('\n').slice(0, 4).join('\n     ')); } };
const mk = async (n, o) => { const b = await new Bot(n + tag).login(); if (o) { await b.connect(); b.close(); await sleep(700); patch(b.id, o); } await b.connect(); return b; };
const total = (bs, id) => bs.reduce((a, b) => a + b.n(id), 0);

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
    const a = await mk('dan'); await a.until(() => a.self.cash === 200, 'cash'); for (const q of [{ shop: 'market', i: 150, n: 1 }, { shop: 'boutique', i: 231, n: -5 }, { shop: '__proto__', i: 1, n: 1 }]) await a.do('buy', q);
    assert.equal(a.self.cash, 200); await a.walk(34); await a.do('buy', { shop: 'boutique', i: 231, n: -5 }); await a.do('buy', { shop: 'boutique', i: 231, n: 1.5 }); await a.do('buy', { shop: 'boutique', i: 221, n: 1 }); assert.equal(a.self.cash, 200);
    await a.do('buy', { shop: 'boutique', i: 231, n: 1 }); assert.equal(a.self.cash, 170); assert.equal(a.n(231), 1); await a.do('wear', { i: 231 }); assert.equal(a.self.wear.hat, 231); assert.equal(a.n(231), 0); await a.do('wear', { slot: 'constructor' }); a.close();
  }],
  ['farming: till, plant, wait, harvest, sell', async () => {
    const a = await mk('eve', { world: 'LITTLEHAVANA' }); await a.walk(97); const g = 30; let tilled = 0;
    for (const x of [96, 97, 98]) { await a.send(3, { x, y: g, i: 200 }); await sleep(250); if (a.world.fg[g * a.world.w + x] === 140) tilled++; } assert.equal(tilled, 3);
    for (const x of [96, 97, 98]) { await a.send(3, { x, y: g, i: 150 }); await sleep(250); } assert.equal(a.n(150), 3); await a.send(2, { x: 97, y: g - 1 }); await a.until(() => /ripe/.test(a.toast), 'not ripe'); await sleep(process.env.GROW_SPEED ? 121000 / process.env.GROW_SPEED : 121000);
    for (const x of [96, 97, 98]) { await a.send(2, { x, y: g - 1 }); await sleep(260); } assert.ok(a.n(160) >= 6, 'oranges ' + a.n(160)); await a.walk(75); const c = a.self.cash; await a.do('sell', { shop: 'market', i: 160, n: a.n(160) }); assert.ok(a.self.cash > c); assert.equal(a.n(160), 0); a.close();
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
    const a = await mk('kim', { world: 'PORT', inv: [{ i: 182, n: 3 }, { i: 183, n: 1 }] }); await a.walk(114); await a.do('smuggle', { side: 'sell', i: 182, n: 3 }); assert.ok(a.self.dirty > 2300, 'dirty ' + a.self.dirty); assert.ok(a.self.heat >= 60);
    const t = Date.now(); await a.until(() => /BUSTED/.test(a.toast), 'bust', 30000); assert.equal(a.n(183), 0); assert.equal(a.self.heat, 0); console.log('     busted after ' + ((Date.now() - t) / 1000).toFixed(1) + 's'); a.close();
  }],
  ['bank, dice, laundry and court', async () => {
    const a = await mk('leo', { world: 'DOWNTOWN', cash: 1000, dirty: 1000, bounty: 55 }); await a.walk(39); await a.do('bank', { op: 'in', n: 400 }); assert.equal(a.self.savings, 400); await a.do('bank', { op: 'out', n: 9999 }); assert.equal(a.self.savings, 400); await a.do('bank', { op: 'term', n: 100 }); assert.equal(a.self.cash, 500);
    await a.walk(13); await a.do('court', { op: 'bounty' }); assert.equal(a.self.cash, 555); await a.do('launder', { n: 100 }); assert.equal(a.self.dirty, 1000); a.close();
  }],
  ['duel pays the winner', async () => {
    const a = await mk('max', { cash: 500 }), b = await mk('ned', { cash: 500 }); await a.walk(54); await b.walk(55); await a.do('ask', { id: b.id, what: 'duel', n: 100 }); await b.do('answer', { what: 'duel', yes: true }); for (let k = 0; k < 20 && a.self.cash === 500; k++) { await a.send(2, { x: 55, y: 31 }); await sleep(200); } await sleep(300); assert.equal(a.self.cash, 600); assert.equal(b.self.cash, 400); a.close(); b.close();
  }],
  ['mining the Keys and chopping the Everglades', async () => {
    const a = await mk('oli', { world: 'EVERGLADES', inv: [{ i: 201, n: 1 }, { i: 202, n: 1 }] }); const tr = a.world.fg.map((v, i) => v === 131 ? i % 180 : 0).filter(x => x > 25)[0]; await a.walk(tr - 1); await a.do('hold', { i: 201 }); assert.ok(await a.breakTile(tr, 29)); await sleep(300); assert.ok(a.n(171) > 0); a.close(); await sleep(500);
    patch(a.id, { world: 'KEYS' }); const c = await new Bot(a.name).login(); await c.connect(); await c.do('hold', { i: 202 }); await c.walk(44); for (let y = 26; y < 31; y++) { await c.breakTile(44, y); await c.walk(44); } assert.ok((c.self.stats.mine || 0) >= 1, 'mined ' + JSON.stringify(c.self.stats)); c.close();
  }],
  ['travel follows roads', async () => {
    const a = await mk('pam'); await a.do('travel', { to: 'KEYS' }); assert.match(a.toast, /no road/); const e = a.self.energy; await a.travel('PORT'); assert.ok(a.self.energy <= e - 7); await a.travel('KEYS'); assert.equal(a.world.name, 'KEYS'); const r = JSON.parse((await a.socket.rpc('city', '')).payload); assert.ok(r.online >= 1); a.close();
  }],
];
await Promise.all(T.map(([n, f]) => test(n, f)));
console.log(`${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
