// Bundles src/main.ts into one file Nakama can load. Nakama finds match handlers by reading
// top-level function names, so the footer declares plain functions that call into the bundle.
import { build } from 'esbuild';
import { mkdirSync } from 'node:fs';
mkdirSync('build', { recursive: true });
const h = ['Init', 'JoinAttempt', 'Join', 'Leave', 'Loop', 'Terminate', 'Signal'];
const footer = h.map(n => `function match${n}(ctx,l,nk,d,t,s,a,b){return G.match${n}(ctx,l,nk,d,t,s,a,b);}`).join('\n') + `
function rpcEnterWorld(ctx,l,nk,p){return G.rpcEnterWorld(ctx,l,nk,p);}
function rpcCity(ctx,l,nk,p){return G.rpcCity(ctx,l,nk,p);}
function InitModule(ctx,l,nk,init){
  init.registerRpc('enter_world',rpcEnterWorld);
  init.registerRpc('city',rpcCity);
  init.registerMatch('world',{matchInit:matchInit,matchJoinAttempt:matchJoinAttempt,matchJoin:matchJoin,matchLeave:matchLeave,matchLoop:matchLoop,matchTerminate:matchTerminate,matchSignal:matchSignal});
  G.setup(ctx,l,nk);
}`;
await build({ entryPoints: ['src/main.ts'], bundle: true, format: 'iife', globalName: 'G', target: 'es2017', outfile: 'build/index.js', footer: { js: footer } });
console.log('server module built');
