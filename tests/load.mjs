// N bots walk around one world. Reports how evenly server snapshots arrive. Run: node load.mjs 30
import { Bot, sleep } from './bot.mjs';
const n = +process.argv[2] || 30, tag = Date.now().toString(36).slice(-4), bots = [];
for (let k = 0; k < n; k++) bots.push(new Bot('ld' + k + 'x' + tag).login().then(b => b.connect()));
const bs = await Promise.all(bots); const gaps = []; let last = 0, bytes = 0;
const on = bs[0].on.bind(bs[0]); bs[0].on = (op, d) => { if (op === 20) { const t = performance.now(); if (last) gaps.push(t - last); last = t; bytes += JSON.stringify(d).length; } on(op, d); };
const t0 = Date.now(); await Promise.all(bs.map(async (b, i) => { while (Date.now() - t0 < 15000) await b.walk(48 + (i * 7 + Math.floor((Date.now() - t0) / 3000) * 5) % 12, 8).catch(() => {}); }));
gaps.sort((a, b) => a - b); const q = p => gaps[Math.floor(gaps.length * p)].toFixed(0);
console.log(`${n} players: snapshot gap median ${q(.5)} ms, 95% ${q(.95)} ms, max ${q(.999)} ms; ${(bytes / 15 / 1024).toFixed(1)} KB/s per player; corrections ${bs.reduce((a, b) => a + (b.corrected || 0), 0)}`);
bs.forEach(b => b.close()); await sleep(500); process.exit(0);
