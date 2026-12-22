// CPU used by the server with players spread over the busiest places. The free host gives a tenth of a core. Run: node cpu.mjs
import { Bot, patch, sleep } from './bot.mjs';
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
const pid = execSync('pgrep -x nakama').toString().trim().split('\n')[0], cpu = () => { const f = readFileSync(`/proc/${pid}/stat`, 'utf8').split(' '); return (+f[13] + +f[14]) / 100; }, tag = Date.now().toString(36).slice(-4);
const use = async (what, f) => { const c = cpu(), t = Date.now(); await f(); console.log(`${what}: ${((cpu() - c) / (Date.now() - t) * 100000).toFixed(1)}% of a core`); };
await use('nobody online', () => sleep(4000)); const bs = [], home = {};
for (const w of ['OCEANDRIVE', 'LITTLEHAVANA', 'PORT', 'MOTEL', 'MANSION', 'KEYS']) { const b = await new Bot('c' + w.slice(0, 6) + tag).login(); await b.connect(); b.close(); await sleep(600); patch(b.id, { world: w, respect: 9000, wear: { mask: 294 } }); await b.connect(); home[w] = Math.floor(b.x / 32); bs.push([b, w]); }
await use('6 players in 6 worlds, walking', () => Promise.all(bs.map(async ([b, w]) => { const t = Date.now(); while (Date.now() - t < 12000) await b.walk(home[w] + (Math.floor((Date.now() - t) / 2500) % 2) * 6, 8, 5000).catch(() => {}); })));
process.exit();
