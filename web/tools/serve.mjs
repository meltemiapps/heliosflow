// SPDX-License-Identifier: GPL-3.0-or-later
// Serves dist/ on this computer only, for trying the app out.
import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
const dist = fileURLToPath(new URL('../dist/', import.meta.url)), port = +(process.env.PORT ?? 8737);
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.png': 'image/png', '.jpg': 'image/jpeg', '.txt': 'text/plain; charset=utf-8' };
createServer((q, r) => {
  let f = join(dist, normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname))); if (f.endsWith('/')) f += 'index.html';
  if (!f.startsWith(dist) || !existsSync(f) || !statSync(f).isFile()) return r.writeHead(404).end('Not found');
  r.writeHead(200, { 'Content-Type': TYPES[extname(f)] ?? 'application/octet-stream' }); createReadStream(f).pipe(r);
}).listen(port, '127.0.0.1', () => console.log(`HeliosFlow on http://localhost:${port}`));
