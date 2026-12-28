// SPDX-License-Identifier: GPL-3.0-or-later
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import * as C from '../src/core.js';

const res = n => new URL(`../../Sources/SolarCore/Resources/${n}`, import.meta.url);
for (const k of ['climate', 'countries']) C.data[k] = new Uint8Array(readFileSync(res(k + '.bin')));
for (const k of ['regions', 'rules', 'schematic', 'guides']) C.data[k] = JSON.parse(readFileSync(res(k + '.json')));
const vectors = JSON.parse(readFileSync(new URL('vectors.json', import.meta.url)));

/** Same shape and text; numbers within one part in a million. Fields that Swift leaves out when empty may be missing. */
function same(a, b, path) {
  if (typeof b === 'number') assert.ok(Math.abs(a - b) <= 1e-6 * Math.max(1, Math.abs(b)), `${path}: ${a} is not ${b}`);
  else if (b && typeof b === 'object') { assert.ok(a, path); for (const k of Object.keys(b)) same(a[k], b[k], `${path}.${k}`); if (Array.isArray(b)) assert.equal(a.length, b.length, path); }
  else assert.equal(a, b, path);
}
const SOURCES = ['victron', 'tcp', 'rtu', 'sensors'];
vectors.forEach((v, i) => {
  const name = `${v.design.name} (${v.design.site.region})`;
  test(`${name}: calculations match SolarCore`, () => { same(C.evaluate(v.design), v.report, 'report'); same(C.simulateDay(v.design, i * 5 % 12), v.day, 'day'); });
  test(`${name}: exports match SolarCore`, () => { assert.equal(C.svg(v.design), v.svg); assert.equal(C.bomCSV(v.design), v.csv); assert.equal(C.homeAssistant(v.design, SOURCES[i % 4], 'gx.local'), v.yaml); });
  test(`${name}: place matches SolarCore`, () => { const s = v.design.site; same(C.bestTilts(C.climateAt(s.latitude, s.longitude).horizontal, s.latitude), v.tilts, 'tilts'); assert.equal(C.regionAt(s.latitude, s.longitude).iso, s.region); });
  test(`${name}: file opens`, () => assert.deepEqual(C.parseDesign(JSON.stringify(v.design)), v.design));
});
test('the example is the same design', () => { const a = C.example(), b = structuredClone(vectors[0].design); for (const l of [...a.loads, ...b.loads]) delete l.id; a.fitted.sort(); b.fitted.sort(); assert.deepEqual(a, b); });
test('recommended sizes match SolarCore', () => {
  for (const i of [1, 3, 4, 5]) {
    const v = vectors[i].design, d = structuredClone(vectors[0].design); d.name = v.name; d.chemistry = v.chemistry; d.darkestMonth = v.darkestMonth;
    if (d.chemistry !== 'lifepo4') d.battery = { volts: 12, ampHours: 200 };
    C.move(d, v.site.latitude, v.site.longitude); d.site.azimuth = v.site.azimuth; C.applyRecommendations(d);
    const plain = x => ({ ...x, fitted: [...x.fitted].sort(), loads: x.loads.map(l => ({ ...l, id: '' })) });
    assert.deepEqual(plain(d), plain(v), v.name);
  }
});
test('numbers round as in Swift', () => { for (const [x, d, s] of [[0.45, 1, '0.5'], [0.25, 1, '0.2'], [0.35, 1, '0.3'], [0.75, 1, '0.8'], [2.5, 0, '2'], [3.5, 0, '4'], [0.125, 2, '0.12'], [-0.25, 1, '-0.2'], [1e6, 0, '1000000'], [-0.04, 1, '0']]) assert.equal(C.num(x, d), s); });
test('Modbus RTU request', () => assert.equal(C.hex(C.rtuRead(1, 0, 10)), '01 03 00 00 00 0A C5 CD'));
test('bad files are refused', () => {
  const d = vectors[0].design; for (const t of ['', '{}', 'null', '[]', JSON.stringify({ ...d, systemVolts: 13 }), JSON.stringify({ ...d, loads: [{}] }), JSON.stringify({ ...d, fitted: ['x'] }), JSON.stringify({ ...d, format: 2 })]) assert.throws(() => C.parseDesign(t), /HeliosFlow/);
});
test('names are escaped in the diagram', () => assert.ok(!C.svg({ ...vectors[0].design, name: '<script>' }).includes('<script>')));
