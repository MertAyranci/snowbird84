// Compresses client/build into deploy/web, which is what gets committed and deployed.
import { brotliCompressSync, constants as c } from 'node:zlib'; import fs from 'node:fs';
const from = new URL('../client/build/', import.meta.url), to = new URL('./web/', import.meta.url); fs.rmSync(to, { recursive: true, force: true }); fs.mkdirSync(to);
let n = 0; for (const f of fs.readdirSync(from).filter(f => !f.startsWith('.') && !f.endsWith('.import'))) { const d = fs.readFileSync(new URL(f, from)), z = brotliCompressSync(d, { params: { [c.BROTLI_PARAM_QUALITY]: d.length > 5e6 ? 9 : 11, [c.BROTLI_PARAM_LGWIN]: 24, [c.BROTLI_PARAM_SIZE_HINT]: d.length } }); fs.writeFileSync(new URL(f + '.br', to), z); n += z.length; }
console.log(`packed ${(n / 1e6).toFixed(1)} MB`);
