// Writes both the plain and the compressed file, because Caddy needs the plain one to exist.
import { brotliDecompressSync } from 'node:zlib'; import fs from 'node:fs'; import path from 'node:path';
const [, , from, to] = process.argv; fs.mkdirSync(to, { recursive: true });
for (const f of fs.readdirSync(from)) { const z = fs.readFileSync(path.join(from, f)); fs.writeFileSync(path.join(to, f), z); fs.writeFileSync(path.join(to, f.replace(/\.br$/, '')), brotliDecompressSync(z)); }
