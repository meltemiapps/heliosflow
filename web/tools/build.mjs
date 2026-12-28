// SPDX-License-Identifier: GPL-3.0-or-later
// Copies the app and the data it shares with SolarCore into dist/, and lists the files for offline use. No dependencies.
import { createHash } from 'node:crypto';
import { cpSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const at = p => fileURLToPath(new URL(p, import.meta.url)), dist = at('../dist/'), res = at('../../Sources/SolarCore/Resources/');
rmSync(dist, { recursive: true, force: true }); cpSync(at('../src/'), dist, { recursive: true, filter: f => !f.endsWith('.DS_Store') }); mkdirSync(dist + 'data');
for (const f of ['climate.bin', 'countries.bin']) cpSync(res + f, dist + 'data/' + f);
for (const f of ['regions', 'rules', 'schematic', 'guides', 'bms']) writeFileSync(`${dist}data/${f}.json`, JSON.stringify(JSON.parse(readFileSync(`${res}${f}.json`))));
cpSync(at('../../LICENSE'), dist + 'LICENSE.txt');
const files = readdirSync(dist, { recursive: true, withFileTypes: true }).filter(f => f.isFile() && f.name !== 'sw.js').map(f => (f.parentPath + '/' + f.name).replaceAll('//', '/').slice(dist.length)).sort(), hash = createHash('sha256');
for (const f of [...files, 'sw.js']) { const b = readFileSync(dist + f); hash.update(f).update(b); if (/\.(js|html|css)$/.test(f) && /https?:\/\/(?!www\.w3\.org\/2000\/svg|github\.com\/meltemiapps\/heliosflow)/.test(b)) throw new Error(`${f} refers to another site`); }
const version = hash.digest('hex').slice(0, 12), sw = readFileSync(dist + 'sw.js', 'utf8');
writeFileSync(dist + 'sw.js', sw.replace('__VERSION__', version).replace('__FILES__', JSON.stringify(['./', ...files])));
console.log(`Built dist/ with ${files.length + 1} files, version ${version}`);
