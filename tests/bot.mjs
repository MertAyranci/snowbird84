// A headless player that speaks the real protocol and walks with the same physics as the server.
import { Client } from '@heroiclabs/nakama-js';
import { build } from '../server/node_modules/esbuild/lib/main.js';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
await build({ entryPoints: [new URL('../server/src/world.ts', import.meta.url).pathname], bundle: true, format: 'esm', outfile: `/tmp/snowbird-world-${process.pid}.mjs` });
export const W = await import(`/tmp/snowbird-world-${process.pid}.mjs`);
export const sleep = ms => new Promise(r => setTimeout(r, ms));
const HOST = process.env.HOST || '127.0.0.1', PORT = process.env.PORT || '7350';
export const sql = q => execFileSync('psql', ['-h', '127.0.0.1', '-p', '5433', '-U', 'postgres', 'nakama', '-tAc', q]).toString().trim();

const accountKey = (n, p) => { n = n.toLowerCase(); let h = `snowbird84:${n}:${p}`; for (let k = 0; k < 20000; k++) h = createHash('sha256').update(h + n).digest('hex'); return h; }; // same as net.gd

export class Bot {
  constructor(name) { this.name = name; this.log = []; this.others = {}; this.snap = { p: [], m: [] }; this.self = {}; this.drops = []; }
  async login() {
    this.client = new Client('snowbird', HOST, PORT, !!process.env.SSL);
    this.session = await this.client.authenticateCustom(accountKey(this.name, 'password-' + this.name), true, this.name);
    this.id = this.session.user_id; return this;
  }
  async connect() {
    this.socket = this.client.createSocket(!!process.env.SSL, false); this.socket.onmatchdata = m => this.on(m.op_code, JSON.parse(new TextDecoder().decode(m.data)));
    this.socket.ondisconnect = () => { this.gone = true; }; this.socket.onmatchpresence = () => {};
    await this.socket.connect(this.session, true); await this.enter(); return this;
  }
  async enter() {
    for (let k = 0; ; k++) try {
      const r = await this.socket.rpc('enter_world', ''); this.match = JSON.parse(r.payload).match; this.world = null; await this.socket.joinMatch(this.match); break;
    } catch (e) { if (k > 4) throw e; await sleep(600); }
    await this.until(() => this.world && this.self.inv, 'world');
  }
  on(op, d) {
    this.log.push([op, d]); if (this.log.length > 600) this.log.shift();
    if (op === 30) { this.world = { ...d, fg: W.unrle(d.fg), bg: W.unrle(d.bg) }; this.x = d.x; this.y = d.y; this.vx = this.vy = 0; this.drops = d.drops; this.others = {}; for (const p of d.players) this.others[p.id] = p; }
    if (op === 21) for (const [i, f, b, m] of d) { this.world.fg[i] = f; this.world.bg[i] = b; if (m) this.world.meta[i] = m; else delete this.world.meta[i]; }
    if (op === 25) this.self = d; if (op === 20) this.snap = d; if (op === 31) { this.x = d.x; this.y = d.y; this.vy = 0; this.corrected = (this.corrected || 0) + 1; }
    if (op === 28) this.ui = d; if (op === 29) this.toast = d.t; if (op === 27) this.drops = d; if (op === 22) this.others[d.id] = d; if (op === 23) delete this.others[d.id];
  }
  async until(f, what, ms = 6000) { const t = Date.now(); while (!f()) { if (Date.now() - t > ms) throw new Error(`${this.name}: timed out waiting for ${what}; last toast: ${this.toast}`); await sleep(40); } }
  send(op, d) { return this.socket.sendMatchState(this.match, op, JSON.stringify(d)); }
  act(k, d = {}) { return this.send(5, { k, ...d }); }
  async do(k, d = {}, wait = 260) { await this.act(k, d); await sleep(wait); }
  async open(x, y) { this.ui = null; await this.act('open', { x, y }); await this.until(() => this.ui, 'ui'); return this.ui; }
  n(id) { return (this.self.inv || []).filter(s => s.i === id).reduce((a, s) => a + s.n, 0); }
  find(id) { const i = this.world.fg.indexOf(id); return [i % this.world.w, Math.floor(i / this.world.w)]; }
  async walk(tx, stop = 6, ms = 60000) { // walk to tile column tx, jumping over obstacles
    const goal = tx * 32 + 16, t0 = Date.now(); let ground = true;
    while (Math.abs(this.x - goal) > stop) {
      if (Date.now() - t0 > ms) throw new Error(`${this.name} stuck at ${this.x / 32 | 0},${this.y / 32 | 0}`);
      const b = this; b.vx = Math.sign(goal - b.x) * Math.min(160, Math.abs(goal - b.x) * 10); const vx = b.vx;
      for (let k = 0; k < 6; k++) { const px = b.x; ground = W.step(this.world, b, 20, 40, 1 / 60); if (px === b.x && ground) { b.vy = -430; } b.vx = vx; }
      await this.send(1, { x: b.x, y: b.y, f: Math.sign(vx) || 1, a: 'run' }); await sleep(100);
    }
    for (let k = 0; k < 12; k++) { this.vx = 0; for (let j = 0; j < 6; j++) W.step(this.world, this, 20, 40, 1 / 60); await this.send(1, { x: this.x, y: this.y, f: 1, a: '' }); await sleep(60); }
  }
  async go(px) { // one snapshot step towards a pixel, opening cheap doors on the way
    const f = Math.sign(px - this.x) || 1; this.vx = f * Math.min(155, Math.abs(px - this.x) * 10); const vx = this.vx, tx = Math.floor((this.x + f * 26) / 32), ty = Math.floor((this.y + 12) / 32);
    if (this.world.fg[ty * this.world.w + tx] === 106) await this.send(2, { x: tx, y: ty }); else for (let k = 0; k < 6; k++) { const x = this.x, g = W.step(this.world, this, 20, 40, 1 / 60); if (x === this.x && g) this.vy = -430; this.vx = vx; }
    await this.send(1, { x: this.x, y: this.y, f, a: 'run' }); await sleep(100);
  }
  async jump() { this.vy = -430; for (let k = 0; k < 9; k++) { this.vx = 0; for (let j = 0; j < 6; j++) W.step(this.world, this, 20, 40, 1 / 60); await this.send(1, { x: this.x, y: this.y, f: 1, a: 'jump' }); await sleep(100); } }
  async travel(to) { await this.act('travel', { to }); const n = this.log.length; await this.until(() => this.log.some(([o, d], i) => o === 32 && d.to === to), 'go ' + to); this.log = []; await this.enter(); }
  async breakTile(x, y, max = 80) { const i = y * this.world.w + x, was = this.world.fg[i]; for (let k = 0; k < max && this.world.fg[i] === was; k++) { await this.send(2, { x, y }); await sleep(190); } return this.world.fg[i] !== was; }
  close() { try { this.socket.disconnect(false); } catch (_) {} }
}
// Edits a stored player directly in the test database, while they are offline.
export const patch = (id, o) => sql(`update storage set value = value || '${JSON.stringify(o)}'::jsonb where collection='player' and user_id='${id}'`);
export const stored = id => JSON.parse(sql(`select value from storage where collection='player' and user_id='${id}'`));
