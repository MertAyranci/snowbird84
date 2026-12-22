// Two real browsers play the exported game together. Run: node browser.mjs
import { createRequire } from 'node:module';
import { execSync } from 'node:child_process';
const { chromium } = createRequire(execSync('npm root -g').toString().trim() + '/')('playwright');
const URL_ = process.env.URL || 'http://127.0.0.1:8080/?port=7350', tag = Date.now().toString(36).slice(-4);
const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
export const sleep = ms => new Promise(r => setTimeout(r, ms));
export async function player(name, w = 1280, h = 720, touch = false) {
  const c = await b.newContext({ viewport: { width: w, height: h }, hasTouch: touch }), p = await c.newPage(); p.errs = [];
  p.on('console', m => { if (m.type() === 'error' || /ERROR/.test(m.text())) p.errs.push(m.text().slice(0, 300)); }); p.on('pageerror', e => p.errs.push('' + e));
  await p.goto(URL_); await p.waitForFunction(() => !document.getElementById('load'), null, { timeout: 60000 }); await sleep(1500);
  p.shot = n => p.screenshot({ path: `out/${n}.jpg`, type: 'jpeg', quality: 80 }); p.nm = name + tag; return p;
}
export const done = () => b.close();
