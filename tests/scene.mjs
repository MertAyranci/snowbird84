// Signs prepared players in through a real browser, for looking at one thing at a time.
import { player, sleep } from './browser.mjs';
import { Bot, patch } from './bot.mjs';
export async function scene(name, state = {}, w = 1280, h = 720) {
  const p = await player(name, w, h), a = await new Bot(p.nm).login(); await a.connect(); a.close(); await sleep(500); patch(a.id, { look: { g: 1, hair: 6, skin: 1 }, tut: 14, ...state }); p.uid = a.id;
  await p.mouse.click(w / 2, h / 2 + 32); await p.keyboard.type(p.nm, { delay: 10 }); await p.mouse.click(w / 2, h / 2 + 82); await p.keyboard.type('password-' + p.nm, { delay: 10 }); await sleep(150); await p.keyboard.press('Enter'); await sleep(3500);
  // A bot in the same place reports where the player is, so the script can walk to a tile.
  p.walk = async tile => { if (!p.eye) { p.eye = await new Bot('eye' + p.nm).login(); await p.eye.connect(); p.eye.close(); await sleep(500); patch(p.eye.id, { world: state.world || 'OCEANDRIVE' }); await p.eye.connect(); await sleep(300); }
    const at = () => (p.eye.snap.p.find(q => q[0] === p.uid) || [0, 0])[1] / 32 - 0.5; const key = at() < tile ? 'd' : 'a', t0 = Date.now(); await p.keyboard.down(key); while ((key === 'd' ? at() < tile - 0.6 : at() > tile + 0.6) && Date.now() - t0 < 60000) await sleep(60); await p.keyboard.up(key); await sleep(500); };
  return p;
}
