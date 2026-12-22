// Night Run. The road is dealt by the server, and the server decides what was hit from the lanes it was told about.
import { E, item } from './content';
import { Player } from './player';
import { heat, respect } from './combat';
import type { Game } from './match';

export function runStart(g: Game, p: Player, now: number) {
  if (p.run || p.trade || p.duel || g.siege && g.siege.by === p.id || g.near(p, 'run') < 0) return; if (now < p.runAt) return g.toast(p, `The car is still warm. ${Math.ceil((p.runAt - now) / 1000)} seconds.`, true);
  const rows: number[][] = [], hard = Math.min(0.25, (p.stats.run || 0) * 0.02); let t = 2600, free = 1;
  while (t < E.run.secs * 1000 - 1500) { // each row: time in ms, blocked lanes as bits, lane with a bag or -1. The free lane never moves more than two at a time.
    free = Math.max(0, Math.min(3, free + Math.floor(Math.random() * 5) - 2)); let mask = 0; for (let l = 0; l < 4; l++) if (l !== free && Math.random() < 0.42 + hard) mask |= 1 << l; if (!mask) mask = 1 << ((free + 2) % 4);
    rows.push([Math.round(t), mask, Math.random() < 0.45 ? free : -1, Math.floor(Math.random() * 6)]); t += 1050 - 420 * (t / (E.run.secs * 1000)) + Math.random() * 160;
  }
  p.run = { at: now + 1200, rows, hist: [[0, 1]], next: 0, hits: 0, bags: 0 }; p.chill = undefined; g.ui(p, { kind: 'run', rows, secs: E.run.secs, lead: 1200, lives: E.run.lives });
}
export function runLane(p: Player, lane: any, now: number) { const r = p.run; if (r && typeof lane === 'number' && lane >= 0 && lane <= 3 && Math.floor(lane) === lane && r.hist.length < 400) r.hist.push([now - r.at, lane]); }
export function runTick(g: Game, p: Player, now: number) {
  const r = p.run!, t = now - r.at; let news = false;
  while (r.next < r.rows.length && t > r.rows[r.next][0] + 450) { // half a second of grace covers slow connections
    const [at, mask, bag] = r.rows[r.next++]; const lanes: number[] = []; let cur = 1; for (const [h, l] of r.hist) { if (h <= at - 60) cur = l; else if (h <= at + 400) lanes.push(l); } lanes.push(cur);
    if (lanes.every(l => !!(mask & (1 << l)))) { r.hits++; news = true; } else if (bag >= 0 && lanes.indexOf(bag) >= 0) { r.bags++; news = true; }
  }
  if (r.hits >= E.run.lives || t > E.run.secs * 1000 + 600) return runEnd(g, p, r.hits < E.run.lives, now);
  if (news) g.ui(p, { kind: 'run_state', hits: r.hits, bags: r.bags });
}
export function runEnd(g: Game, p: Player, ok: boolean, now: number) {
  const r = p.run!; p.run = undefined; p.runAt = now + E.run.coolMs; p.safe = now + 2000; const fast = p.inv.reduce((a, s) => Math.max(a, item(s.i)!.kind === 'vehicle' ? item(s.i)!.speed! : 1), 1), pay = ok ? Math.round((E.run.base + E.run.bag * r.bags) * (1 + (fast - 1) * 0.5) * (r.hits ? 1 : 1.25)) : E.run.bag * r.bags >> 1;
  p.dirty += pay; heat(p, ok ? 6 : 20, now); if (ok) { g.bump(p, 'run', 1); respect(g, p, 12); if (r.bags * 100 - r.hits * 50 > (p.best.run || 0)) { p.best.run = r.bags * 100 - r.hits * 50; g.board('run', p, p.best.run); } } p.dirtySelf = true;
  g.ui(p, { kind: 'run_end', ok, pay, bags: r.bags, hits: r.hits });
}
