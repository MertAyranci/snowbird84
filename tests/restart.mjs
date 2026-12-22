// Items and land must survive a server restart. Run with "before", restart the server, then "after".
import { Bot, patch, sleep } from './bot.mjs'; import fs from 'node:fs'; import assert from 'node:assert/strict'; const F = '/tmp/snowbird-restart.json';
if (process.argv[2] === 'before') {
  const b = await new Bot('rs' + Date.now().toString(36).slice(-5)).login(); await b.connect(); b.close(); await sleep(700); patch(b.id, { inv: [{ i: 105, n: 1 }, { i: 20, n: 9 }] }); await b.connect();
  await b.travel(('R' + b.name).toUpperCase()); const [gx, gy] = b.find(100); await b.send(3, { x: gx + 2, y: gy, i: 105 }); await sleep(300); await b.send(3, { x: gx + 3, y: gy, i: 20 }); await b.until(() => b.world.fg[gy * 100 + gx + 3] === 20, 'block');
  fs.writeFileSync(F, JSON.stringify({ n: b.name, i: gy * 100 + gx + 3 })); console.log('placed, now stopping without leaving'); process.exit(0);
} else { const s = JSON.parse(fs.readFileSync(F)), b = await new Bot(s.n).login(); await b.connect(); assert.equal(b.world.fg[s.i], 20); assert.equal(b.world.owner, s.n); assert.equal(b.n(20), 8); console.log('ok   land, blocks and bag survived the restart'); process.exit(0); }
