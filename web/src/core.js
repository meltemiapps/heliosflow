// SPDX-License-Identifier: GPL-3.0-or-later
// The rules of SolarCore in JavaScript. test/core.test.js holds both versions to the same answers (test/vectors.json).
const { sin, cos, tan, acos, asin, atan2, min, max, abs, floor, ceil, sqrt, PI } = Math;
const rad = PI / 180, sum = a => a.reduce((x, y) => x + y, 0), clamp = (x, lo, hi) => min(hi, max(lo, x));
const round = x => x < 0 ? -Math.round(-x) : Math.round(x);

export const data = { climate: null, countries: null, regions: [], rules: null, schematic: null, guides: [], bms: [] };

/** Short number: at most `digits` decimals, no trailing zeros. */
export function num(x, digits = 1) {
  if (!Number.isFinite(x)) return '0';
  let s = toFixed(x, digits);
  if (s.includes('.')) s = s.replace(/0+$/, '').replace(/\.$/, '');
  return s === '-0' ? '0' : s;
}
/** Like C's printf: rounds the exact binary value, and exact ties to even. toFixed rounds exact ties away from zero. */
function toFixed(x, d) {
  const exact = x.toFixed(40), cut = exact.length - 40 + d;
  if (!/^50*$/.test(exact.slice(cut))) return x.toFixed(d);
  const down = exact.slice(0, cut); return '02468'.includes(down.replace('.', '').at(-1)) ? down.replace(/\.$/, '') : x.toFixed(d);
}

// ---- Loads
export function loadSummary(loads, inverterEfficiency) {
  const running = l => max(0, l.watts) * max(0, l.quantity), wh = l => running(l) * clamp(l.hoursPerDay, 0, 24);
  const ac = loads.filter(l => !l.isDC && l.quantity > 0), dc = loads.filter(l => l.isDC && l.quantity > 0);
  const acWh = sum(ac.map(wh)), dcWh = sum(dc.map(wh)), acWatts = sum(ac.map(running));
  return { acWh, dcWh, batteryWh: acWh / clamp(inverterEfficiency, 0.5, 1) + dcWh, acWatts, dcWatts: sum(dc.map(running)), surgeWatts: acWatts + max(0, ...ac.map(l => max(0, l.watts) * max(0, l.surge - 1))) };
}

// ---- Batteries
export const CHEMISTRY = {
  lifepo4: { name: 'LiFePO4', dod: 0.8, efficiency: 0.95, nominal: 12.8, charge: 14.2, low: 12 },
  agm: { name: 'AGM / Gel', dod: 0.5, efficiency: 0.85, nominal: 12, charge: 14.4, low: 11 },
  flooded: { name: 'Flooded lead-acid', dod: 0.5, efficiency: 0.8, nominal: 12, charge: 14.4, low: 11 },
};
export const batterySeries = (unit, system) => unit.volts > 0 && system % unit.volts === 0 ? system / unit.volts : 0;
export const requiredWh = (dailyWh, days, chemistry) => dailyWh * max(0, days) / CHEMISTRY[chemistry].dod;
export function requiredParallel(dailyWh, days, chemistry, unit, system) {
  if (!(unit.ampHours > 0) || !batterySeries(unit, system)) return 0;
  return max(1, ceil(requiredWh(dailyWh, days, chemistry) / (CHEMISTRY[chemistry].nominal * system / 12) / unit.ampHours - 1e-9));
}
export function batteryBank(unit, parallel, system, chemistry) {
  const c = CHEMISTRY[chemistry], p = max(0, parallel), ampHours = p * max(0, unit.ampHours), nominalVolts = c.nominal * system / 12, totalWh = ampHours * nominalVolts;
  return { series: batterySeries(unit, system), parallel: p, ampHours, nominalVolts, totalWh, usableWh: totalWh * c.dod };
}
export const suggestedSystemVoltage = (peak, daily) => peak > 2400 || daily > 6000 ? 48 : peak > 1200 || daily > 2000 ? 24 : 12;

// ---- Panels
export const coldVoc = (p, minTemp) => p.voc * (1 + p.vocCoefficient / 100 * (min(25, minTemp) - 25));
export const hotVmp = (p, maxTemp) => p.vmp * (1 + p.powerCoefficient / 100 * (max(25, maxTemp + 35) - 25));
export function necTableFactor(t) {
  const table = [[25, 1], [20, 1.02], [15, 1.04], [10, 1.06], [5, 1.08], [0, 1.1], [-5, 1.12], [-10, 1.14], [-15, 1.16], [-20, 1.18], [-25, 1.2], [-30, 1.21], [-35, 1.23], [-40, 1.25]];
  return (table.find(r => t >= r[0]) ?? [0, 1.25])[1];
}
export function maxSeries(p, minTemp, volts) { const v = coldVoc(p, minTemp); return v > 0 ? max(0, floor(volts / v + 1e-9)) : 0; }
export function minSeries(p, maxTemp, chargeVolts) { const v = hotVmp(p, maxTemp); return v > 0 ? max(1, ceil((chargeVolts + 5) / v - 1e-9)) : 0; }
export const maxCurrent = (p, parallel) => p.isc * parallel * 1.25;

// ---- Pre-charge
const E12 = [1, 1.2, 1.5, 1.8, 2.2, 2.7, 3.3, 3.9, 4.7, 5.6, 6.8, 8.2], RATINGS = [5, 10, 25, 50, 100, 200, 300, 500, 1000];
export function nextE12(ohms) {
  if (!(ohms > 0) || !Number.isFinite(ohms)) return 0;
  const decade = 10 ** floor(Math.log10(ohms) + 1e-9), step = E12.find(e => e * decade >= ohms * (1 - 1e-9)) ?? 10;
  return round(step * decade * 1000) / 1000;
}
export function precharge(volts, microfarads, maxAmps, cableOhms = 0.02) {
  const farads = max(0, microfarads) * 1e-6, ohms = nextE12(volts / max(0.1, maxAmps)), peakAmps = ohms > 0 ? volts / ohms : 0, timeConstant = ohms * farads, seconds = 5 * timeConstant;
  const joules = 0.5 * farads * volts * volts, average = seconds > 0 ? joules / seconds : 0;
  return { ohms, peakAmps, timeConstant, seconds, joules, peakWatts: volts * peakAmps, resistorWatts: RATINGS.find(r => r >= 2 * average) ?? 2 * average, unprotectedAmps: volts / cableOhms };
}

// ---- Cables
const table = (rows, unit) => rows.map(([l, area, ampacity]) => ({ label: `${l} ${unit}`, area, ampacity }));
export const WIRES = {
  awg: table([['14', 2.08, 15], ['12', 3.31, 20], ['10', 5.26, 30], ['8', 8.37, 50], ['6', 13.3, 65], ['4', 21.2, 85], ['3', 26.7, 100], ['2', 33.6, 115], ['1', 42.4, 130], ['1/0', 53.5, 150], ['2/0', 67.4, 175], ['3/0', 85, 200], ['4/0', 107.2, 230]], 'AWG'),
  metric: table([['1.5', 1.5, 20], ['2.5', 2.5, 27], ['4', 4, 37], ['6', 6, 47], ['10', 10, 65], ['16', 16, 87], ['25', 25, 114], ['35', 35, 141], ['50', 50, 182], ['70', 70, 234], ['95', 95, 284], ['120', 120, 330]], 'mm²'),
};
const FUSES = {
  awg: [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100, 110, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500, 600],
  metric: [6, 10, 16, 20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630],
};
export const nextFuse = (amps, s) => FUSES[s].find(f => f >= amps - 1e-9) ?? ceil(amps / 100) * 100;
export const resistivity = t => 0.017241 * (1 + 0.00393 * (t - 20));
export const temperatureFactor = (ambient, s) => { const limit = s === 'awg' ? 75 : 70; return ambient <= 30 ? 1 : sqrt(max(0, (limit - ambient) / (limit - 30))); };
export const voltageDrop = (amps, metres, area) => area > 0 ? 2 * max(0, metres) * amps * resistivity(70) / area : 0;
export function sizeCable({ amps, dropAmps = amps, margin = 1.25, volts, metres, limit, ambient, system }) {
  const fuse = nextFuse(amps * margin, system), factor = temperatureFactor(ambient, system);
  const result = (w, runs, fits) => {
    const dropVolts = voltageDrop(dropAmps, metres, w.area * runs);
    return { label: runs > 1 ? `${runs} × ${w.label}` : w.label, runs, area: w.area, ampacity: w.ampacity * factor * runs, amps, fuse, dropVolts, dropPercent: volts > 0 ? dropVolts / volts * 100 : 0, fits };
  };
  for (let runs = 1; runs <= 4; runs++) for (const w of WIRES[system]) {
    if (runs > 1 && w.area < 50) continue;
    const r = result(w, runs, true);
    if (r.ampacity >= fuse - 1e-9 && r.dropPercent <= limit + 1e-9) return r;
  }
  return result(WIRES[system].at(-1), 4, false);
}

// ---- Sun
export const MEAN_DAY = [17, 47, 75, 105, 135, 162, 198, 228, 258, 288, 318, 344], MONTH_DAYS = [31, 28.25, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
export const declination = day => 23.45 * sin(rad * 360 * (284 + day) / 365);
export const sunsetAngle = (lat, day) => acos(clamp(-tan(rad * clamp(lat, -89.9, 89.9)) * tan(rad * declination(day)), -1, 1)) / rad;
export const dayLength = (lat, day) => sunsetAngle(lat, day) * 2 / 15;
export function sunPosition(lat, day, hour) {
  const phi = rad * lat, d = rad * declination(day), w = rad * 15 * (hour - 12);
  const s = sin(phi) * sin(d) + cos(phi) * cos(d) * cos(w), az = atan2(-cos(d) * sin(w), cos(phi) * sin(d) - sin(phi) * cos(d) * cos(w)) / rad;
  return { elevation: asin(clamp(s, -1, 1)) / rad, azimuth: (az + 360) % 360 };
}
export const bestAzimuth = lat => lat >= 0 ? 180 : 0;
export function halfHours(h, lat, day, tilt, azimuth) {
  const out = Array(48).fill(0), ws = sunsetAngle(lat, day), w = rad * ws, phi = rad * lat, d = rad * declination(day);
  const h0 = 24 / PI * 1.367 * (1 + 0.033 * cos(rad * 360 * day / 365)) * (cos(phi) * cos(d) * sin(w) + w * sin(phi) * sin(d));
  if (!(h > 0 && ws > 1 && h0 > 0.05)) return out;
  const kt = clamp(h / h0, 0.3, 0.8), k2 = kt * kt, k3 = k2 * kt;
  const share = clamp(ws <= 81.4 ? 1.391 - 3.560 * kt + 4.189 * k2 - 2.137 * k3 : 1.311 - 3.022 * kt + 3.427 * k2 - 1.821 * k3, 0, 1);
  const a = 0.409 + 0.5016 * sin(w - rad * 60), b = 0.6609 - 0.4767 * sin(w - rad * 60), total = Array(48).fill(0), diffuse = Array(48).fill(0);
  for (let i = 0; i < 48; i++) {
    const x = rad * 15 * ((i + 0.5) / 2 - 12);
    if (abs(x) >= w) continue;
    diffuse[i] = cos(x) - cos(w); total[i] = max(0, (a + b * cos(x)) * diffuse[i]);
  }
  const st = sum(total), sd = sum(diffuse), beta = rad * tilt;
  if (!(st > 0 && sd > 0)) return out;
  for (let i = 0; i < 48; i++) {
    if (!(total[i] > 0)) continue;
    const global = h * total[i] / st, scattered = min(global, h * share * diffuse[i] / sd), beam = global - scattered, p = sunPosition(lat, day, (i + 0.5) / 2), s = sin(rad * p.elevation);
    const incidence = s * cos(beta) + cos(rad * p.elevation) * sin(beta) * cos(rad * (p.azimuth - azimuth));
    out[i] = (s > 0.087 ? beam * max(0, incidence) / s : beam) + scattered * (1 + cos(beta)) / 2 + global * 0.2 * (1 - cos(beta)) / 2;
  }
  return out;
}
export const monthly = (horizontal, lat, tilt, azimuth) => horizontal.map((h, m) => sum(halfHours(h, lat, MEAN_DAY[m], tilt, azimuth)));
export const yearlyMean = m => sum(m.map((x, i) => x * MONTH_DAYS[i])) / sum(MONTH_DAYS);
export function bestTilts(horizontal, lat) {
  const az = bestAzimuth(lat), warm = lat >= 0 ? [3, 4, 5, 6, 7, 8] : [9, 10, 11, 0, 1, 2], best = { year: 0, darkest: 0, summer: 0, winter: 0 }, top = { year: -1, darkest: -1, summer: -1, winter: -1 };
  for (let t = 0; t <= 90; t++) {
    const p = monthly(horizontal, lat, t, az), e = p.map((x, i) => x * MONTH_DAYS[i]), year = sum(e), summer = sum(warm.map(i => e[i])), v = { year, darkest: min(...p), summer, winter: year - summer };
    for (const k in v) if (v[k] > top[k] + 1e-9) { top[k] = v[k]; best[k] = t; }
  }
  if (top.darkest < 0.05) best.darkest = best.winter;
  return best;
}

// ---- Places
const signed = b => b > 127 ? b - 256 : b;
export function climateAt(lat, lon) {
  const y = clamp(floor(lat + 90), 0, 179), x = ((floor(lon + 180) % 360) + 360) % 360, o = (y * 360 + x) * 14, d = data.climate;
  return { horizontal: Array.from({ length: 12 }, (_, i) => d[o + i] / 20), minTemp: signed(d[o + 12]), maxTemp: signed(d[o + 13]) };
}
export const region = iso => data.regions.find(r => r.iso === iso) ?? data.regions.at(-1);
export function regionAt(lat, lon) {
  const cy = clamp(floor((90 - lat) * 4), 0, 719), cx = floor((lon + 180) * 4), d = data.countries;
  for (let r = 0; r <= 3; r++) {
    let best = null;
    for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
      if (max(abs(dy), abs(dx)) !== r) continue;
      const y = cy + dy, x = ((cx + dx) % 1440 + 1440) % 1440;
      if (y < 0 || y > 719 || !d[y * 1440 + x]) continue;
      if (!best || dy * dy + dx * dx < best[0]) best = [dy * dy + dx * dx, d[y * 1440 + x]];
    }
    if (best) return data.regions[best[1] - 1];
  }
  return null;
}
export const wireSystem = r => r.family === 'NEC' ? 'awg' : 'metric';
export const supply = r => (r.highVolts ? `${r.volts}/${r.highVolts} V` : `${r.volts} V`) + ', ' + r.hz.join(' or ') + ' Hz';
export const frequency = (r, lon) => r.iso === 'JP' ? (lon >= 138 ? 50 : 60) : r.hz[0];

// ---- Design
export const PARTS = ['pvIsolator', 'stringFuses', 'pvSPD', 'controllerBreaker', 'batteryFuse', 'batteryIsolator', 'precharge', 'bms', 'acBreaker', 'rcd', 'acSPD', 'earthing'];
export const partName = id => data.rules.parts.find(p => p.id === id).name;
export const newId = () => globalThis.crypto?.randomUUID?.().toUpperCase() ?? '00000000-0000-4000-8000-' + Math.random().toString(16).slice(2, 14).padEnd(12, '0').toUpperCase();
export const load = (name, watts, hoursPerDay, o = {}) => ({ id: newId(), name, watts, quantity: 1, hoursPerDay, surge: 1, isDC: false, ...o });
export function example() {
  const d = {
    format: 1, name: 'Example house', loads: [load('Fridge freezer', 100, 10, { surge: 5 }), load('LED lights', 9, 5, { quantity: 10 }), load('Water pump', 750, 1, { surge: 3 }), load('Laptops', 60, 6, { quantity: 2 }), load('Washing machine', 500, 1, { surge: 3 }), load('Internet router', 12, 24, { isDC: true })],
    systemVolts: 48, chemistry: 'lifepo4', battery: { volts: 48, ampHours: 100 }, batteryStrings: 3, autonomyDays: 2,
    panel: { watts: 450, voc: 49.5, vmp: 41.5, isc: 11.6, imp: 10.85, vocCoefficient: -0.27, powerCoefficient: -0.35 }, panelCount: 8, panelsInSeries: 4,
    controller: { maxPVVolts: 250, maxPVAmps: 70, maxChargeAmps: 100, count: 1 }, inverter: { watts: 5000, surgeWatts: 9000, efficiency: 0.93, microfarads: 20000, splitPhase: false },
    site: { latitude: 37.98, longitude: 23.73, region: 'GR', tilt: 30, azimuth: 180, minTemp: -4, maxTemp: 43, cableTemp: 40 }, runs: { pv: 15, controller: 2, inverter: 1.5, ac: 10 },
    wires: 'metric', systemEfficiency: 0.77, darkestMonth: true, prechargeAmps: 5, fitted: [...PARTS],
  };
  move(d, 37.98, 23.73); return d;
}
export function setRegion(d, r) { d.site.region = r.iso; d.wires = wireSystem(r); d.inverter.splitPhase = r.family === 'NEC' && r.highVolts != null; }
export function move(d, latitude, longitude) {
  const lat = clamp(latitude, -90, 90), lon = clamp(longitude, -180, 180), c = climateAt(lat, lon), t = bestTilts(c.horizontal, lat);
  Object.assign(d.site, { latitude: lat, longitude: lon, minTemp: c.minTemp, maxTemp: c.maxTemp, azimuth: bestAzimuth(lat), tilt: d.darkestMonth ? t.darkest : t.year });
  setRegion(d, regionAt(lat, lon) ?? data.regions.at(-1));
}
export function applyRecommendations(d) {
  const peak = loadSummary(d.loads, d.inverter.efficiency), c = CHEMISTRY[d.chemistry];
  d.inverter.watts = [500, 1000, 1500, 2000, 3000, 4000, 5000, 6000, 8000, 10000, 12000, 15000, 20000].find(w => w >= peak.acWatts * 1.25 && w * 1.8 >= peak.surgeWatts) ?? ceil(peak.acWatts * 1.25 / 1000) * 1000;
  d.inverter.surgeWatts = max(d.inverter.watts * 1.8, peak.surgeWatts);
  d.systemVolts = suggestedSystemVoltage(d.inverter.watts, peak.batteryWh);
  if (!batterySeries(d.battery, d.systemVolts)) d.battery = { volts: d.chemistry === 'lifepo4' ? d.systemVolts : 12, ampHours: d.battery.ampHours };
  d.batteryStrings = max(1, requiredParallel(peak.batteryWh, d.autonomyDays, d.chemistry, d.battery, d.systemVolts));
  const low = minSeries(d.panel, d.site.maxTemp, c.charge * d.systemVolts / 12), most = v => maxSeries(d.panel, d.site.minTemp, v);
  let high = most(d.controller.maxPVVolts);
  if (high < low) { d.controller.maxPVVolts = [100, 150, 250, 450, 600].find(v => most(v) >= low) ?? 600; high = most(d.controller.maxPVVolts); }
  d.panelsInSeries = max(1, low, high);
  const needed = max(1, ceil(evaluate(d).requiredArrayWatts / max(1, d.panel.watts) - 1e-9));
  if (needed < d.panelsInSeries) d.panelsInSeries = max(low, needed);
  d.panelCount = ceil(needed / d.panelsInSeries) * d.panelsInSeries;
  const strings = d.panelCount / d.panelsInSeries, charge = d.panelCount * d.panel.watts / (c.nominal * d.systemVolts / 12), per = max(1, floor(d.controller.maxPVAmps / max(0.1, maxCurrent(d.panel, 1))));
  d.controller.count = max(1, ceil(charge / max(1, d.controller.maxChargeAmps) - 1e-9), ceil(strings / per));
}

export function evaluate(d) {
  const r = region(d.site.region), chem = CHEMISTRY[d.chemistry], load = loadSummary(d.loads, d.inverter.efficiency), bank = batteryBank(d.battery, d.batteryStrings, d.systemVolts, d.chemistry);
  const v = k => chem[k] * d.systemVolts / 12, nominal = v('nominal'), charge = v('charge'), climate = climateAt(d.site.latitude, d.site.longitude);
  const sunHours = monthly(climate.horizontal, d.site.latitude, d.site.tilt, d.site.azimuth), designSunHours = d.darkestMonth ? min(...sunHours) : yearlyMean(sunHours);
  const arrayWatts = d.panelCount * d.panel.watts, yields = d.systemEfficiency * chem.efficiency, y = designSunHours * d.systemEfficiency * chem.efficiency, requiredArrayWatts = y > 0 ? load.batteryWh / y : 0;
  const series = max(1, d.panelsInSeries), strings = floor(d.panelCount / series), controllers = max(1, d.controller.count), per = strings > 0 ? floor((strings + controllers - 1) / controllers) : 0;
  const cold = coldVoc(d.panel, d.site.minTemp) * series, hot = hotVmp(d.panel, d.site.maxTemp) * series, pvMaxAmps = maxCurrent(d.panel, per);
  const chargeAll = arrayWatts / nominal, chargeAmps = min(chargeAll / controllers, d.controller.maxChargeAmps), inverterAmps = d.inverter.watts / (v('low') * clamp(d.inverter.efficiency, 0.5, 1));
  const acVolts = d.inverter.splitPhase ? r.highVolts ?? r.volts : r.volts, acAmps = d.inverter.watts / acVolts;
  const cable = (amps, dropAmps, volts, metres, limit) => sizeCable({ amps, dropAmps, volts, metres, limit, ambient: d.site.cableTemp, system: d.wires });
  const pvCable = cable(pvMaxAmps, d.panel.imp * per, d.panel.vmp * series, d.runs.pv, 3), controllerCable = cable(chargeAmps, undefined, nominal, d.runs.controller, 2), inverterCable = cable(inverterAmps, undefined, nominal, d.runs.inverter, 2), acCable = cable(acAmps, undefined, acVolts, d.runs.ac, 3);
  const pre = precharge(charge, d.inverter.microfarads, d.prechargeAmps), most = maxSeries(d.panel, d.site.minTemp, d.controller.maxPVVolts), least = minSeries(d.panel, d.site.maxTemp, charge);
  const autonomyDays = load.batteryWh > 0 ? bank.usableWh / load.batteryWh : 0;

  const sizing = [], ref = t => data.rules.topics[t]?.[r.family] ?? '', check = (id, level, title, detail, topic) => sizing.push({ id, level, title, detail, reference: topic ? ref(topic) : '' });
  check('coldVoc', cold <= d.controller.maxPVVolts ? 'ok' : 'danger', 'Cold-weather panel voltage', `${series} in series reach ${num(cold)} V at ${num(d.site.minTemp)} °C. The controller limit is ${num(d.controller.maxPVVolts)} V, so at most ${most} in series.`, 'voc');
  check('hotVmp', series >= least ? 'ok' : 'warning', 'Hot-weather charging voltage', `The string gives ${num(hot)} V on the hottest day and needs ${num(charge + 5)} V, so at least ${least} in series.`);
  const even = d.panelCount % series === 0;
  check('strings', even && d.panelCount > 0 ? 'ok' : 'warning', 'Equal strings', even ? `${strings} string${strings === 1 ? '' : 's'} of ${series}.` : `${d.panelCount} panels do not divide into strings of ${series}. Parallel strings must have the same length.`);
  check('pvAmps', pvMaxAmps <= d.controller.maxPVAmps ? 'ok' : 'danger', 'Panel current into the controller', `${per} string${per === 1 ? '' : 's'} can push ${num(pvMaxAmps)} A into a controller rated ${num(d.controller.maxPVAmps)} A.`, 'pvCurrent');
  const limit = d.controller.maxChargeAmps * controllers, over = chargeAll > limit * 1.001;
  check('chargeAmps', over ? 'warning' : 'ok', 'Controller charge current', `The array can charge at ${num(chargeAll, 0)} A and the controllers pass ${num(limit, 0)} A.${over ? ' Energy above that is lost.' : ''}`);
  check('battery', bank.series > 0 && autonomyDays >= d.autonomyDays - 0.005 ? 'ok' : 'warning', 'Battery size', bank.series === 0 ? `A ${d.battery.volts} V battery cannot build a ${d.systemVolts} V bank.` : `${num(bank.totalWh / 1000)} kWh lasts ${num(autonomyDays)} days; you asked for ${num(d.autonomyDays)}.`);
  check('parallel', d.batteryStrings <= 4 ? 'ok' : 'warning', 'Parallel batteries', d.batteryStrings <= 4 ? `${d.batteryStrings} in parallel.` : `${d.batteryStrings} in parallel share current unevenly. Use larger batteries or a higher voltage.`);
  if (designSunHours < 0.05) check('array', 'warning', 'Array size', 'The sun does not rise high enough here in the darkest month, so no array can carry the load then. Plan a generator, wind or a shut-down, or size for the yearly average.');
  else check('array', arrayWatts >= requiredArrayWatts - 0.5 ? 'ok' : 'warning', 'Array size', `${num(arrayWatts / 1000, 2)} kWp fitted, ${num(requiredArrayWatts / 1000, 2)} kWp needed at ${num(designSunHours)} sun hours${d.darkestMonth ? ' in the darkest month' : ', the yearly average'}.`);
  check('inverter', d.inverter.watts >= load.acWatts * 1.25 - 0.5 ? 'ok' : 'warning', 'Inverter power', `${num(d.inverter.watts, 0)} W for ${num(load.acWatts, 0)} W of appliances plus 25%.`);
  check('surge', d.inverter.surgeWatts >= load.surgeWatts ? 'ok' : 'warning', 'Starting surge', `${num(d.inverter.surgeWatts, 0)} W available, ${num(load.surgeWatts, 0)} W needed.`);
  for (const [id, name, c, l] of [['pvCable', 'Panel cable', pvCable, 3], ['controllerCable', 'Controller to battery cable', controllerCable, 2], ['inverterCable', 'Battery to inverter cable', inverterCable, 2], ['acCable', 'AC cable', acCable, 3]])
    check(id, c.fits ? 'ok' : 'danger', name, c.fits ? `${c.label}, ${num(c.fuse, 0)} A fuse or breaker, ${num(c.dropPercent)} % voltage drop.` : `No standard cable carries ${num(c.amps, 0)} A within ${num(l, 0)} % voltage drop. Shorten the run or raise the voltage.`, 'cable');
  if (d.chemistry === 'lifepo4' && d.site.minTemp < 0) check('coldBattery', 'warning', 'Charging in frost', `It gets down to ${num(d.site.minTemp)} °C here. LiFePO4 cells are damaged by charging below 0 °C: keep them indoors or use a battery with a heater and low-temperature cut-off.`);

  const protection = data.rules.parts.flatMap(p => {
    const on = d.fitted.includes(p.id), needed = p.id === 'stringFuses' ? per >= 3 : p.id === 'bms' ? d.chemistry === 'lifepo4' : p.id === 'precharge' ? d.systemVolts >= 24 && d.inverter.watts >= 1000 : true;
    if (!needed && !on) return [];
    return [{ id: p.id, level: on ? 'ok' : p.level === 'danger' ? 'danger' : 'warning', title: p.name, detail: !on ? p.missing : needed ? 'Fitted.' : 'Fitted, though this design does not need it.', reference: ref(p.topic) }];
  });
  return { load, bank, requiredBatteryWh: requiredWh(load.batteryWh, d.autonomyDays, d.chemistry), requiredStrings: requiredParallel(load.batteryWh, d.autonomyDays, d.chemistry, d.battery, d.systemVolts), autonomyDays, sunHours, designSunHours, arrayWatts, requiredArrayWatts,
    requiredPanels: d.panel.watts > 0 ? ceil(requiredArrayWatts / d.panel.watts - 1e-9) : 0, productionWh: sunHours.map(s => arrayWatts * s * yields), designProductionWh: arrayWatts * designSunHours * yields, strings, stringsPerController: per, coldVoc: cold,
    necTableVoc: d.panel.voc * necTableFactor(d.site.minTemp) * series, hotVmp: hot, maxSeries: most, minSeries: least, pvMaxAmps, chargeAmps, inverterAmps, acVolts, acAmps, requiredInverterWatts: load.acWatts * 1.25,
    surgeMargin: load.surgeWatts > 0 ? d.inverter.surgeWatts / load.surgeWatts : 0, stringFuse: nextFuse(d.panel.isc * 1.25 * 1.25, d.wires), pvCable, controllerCable, inverterCable, acCable, precharge: pre, sizing, protection };
}
export const problems = r => [...r.sizing, ...r.protection].filter(f => f.level !== 'ok').length;

export function simulateDay(d, month) {
  const load = loadSummary(d.loads, d.inverter.efficiency), chem = CHEMISTRY[d.chemistry], half = halfHours(climateAt(d.site.latitude, d.site.longitude).horizontal[month], d.site.latitude, MEAN_DAY[month], d.site.tilt, d.site.azimuth);
  const array = d.panelCount * d.panel.watts * d.systemEfficiency, capacity = batteryBank(d.battery, d.batteryStrings, d.systemVolts, d.chemistry).totalWh, bottom = capacity * (1 - chem.dod);
  const shape = [2, 2, 2, 2, 2, 3, 4, 5, 5, 4, 4, 4, 5, 4, 4, 4, 4, 5, 7, 8, 7, 6, 4, 3], total = sum(shape);
  let stored = capacity, day = [];
  for (let n = 0; n < 7; n++) {
    day = [];
    for (let h = 0; h < 24; h++) {
      const sun = array * (half[2 * h] + half[2 * h + 1]), use = load.batteryWh * shape[h] / total, net = sun - use;
      let battery;
      if (net >= 0) { battery = min(net, max(0, capacity - stored) / chem.efficiency); stored += battery * chem.efficiency; } else { battery = -min(-net, max(0, stored - bottom)); stored += battery; }
      const used = net >= 0 ? use : sun - battery;
      day.push({ hour: h, pvWatts: used + battery, availableWatts: sun, loadWatts: used, batteryWatts: battery, soc: capacity > 0 ? stored / capacity : 0, shortWatts: max(0, use - used) });
    }
  }
  return day;
}

// ---- Schematic and exports
export function label(id, d, r) {
  const A = x => num(x, 0) + ' A', part = id === 'earth' ? 'earthing' : id;
  if (PARTS.includes(part) && !d.fitted.includes(part)) return [data.rules.parts.find(p => p.id === part).absent];
  return ({
    pv: [`${d.panelCount} × ${num(d.panel.watts, 0)} W`], pvIsolator: ['Isolator'], stringFuses: ['Fuses'], pvSPD: ['DC surge'], mppt: [d.controller.count > 1 ? `MPPT × ${d.controller.count}` : 'MPPT'], controllerBreaker: ['Breaker', A(r.controllerCable.fuse)],
    battery: [`${d.systemVolts} V ${{ lifepo4: 'LiFePO4', agm: 'AGM', flooded: 'Flooded' }[d.chemistry]}`, `${num(r.bank.totalWh / 1000)} kWh`], batteryFuse: [A(r.inverterCable.fuse)], batteryIsolator: ['Isolator'], precharge: ['Pre-charge'], bms: [d.chemistry === 'lifepo4' ? 'BMS' : 'Shunt'],
    inverter: [`${num(d.inverter.watts, 0)} W`], acBreaker: [`Breaker ${A(r.acCable.fuse)}`], rcd: ['RCD'], acSPD: ['AC surge'], loads: [`${num(r.acVolts, 0)} V AC`], earth: ['Earth bar'],
  })[id] ?? [];
}
export const cableOf = (circuit, r) => ({ pv: r.pvCable, controller: r.controllerCable, battery: r.inverterCable, ac: r.acCable })[circuit];
export function fill(text, d, r) {
  const v = { batteryFuse: num(r.inverterCable.fuse, 0), nominal: num(r.bank.nominalVolts), inverterCable: r.inverterCable.label, prechargeOhms: num(r.precharge.ohms, 2), prechargeWatts: num(r.precharge.resistorWatts, 0), prechargeSeconds: num(max(1, ceil(r.precharge.seconds)), 0),
    controllerCable: r.controllerCable.label, controllerFuse: num(r.controllerCable.fuse, 0), charge: num(CHEMISTRY[d.chemistry].charge * d.systemVolts / 12), acCable: r.acCable.label, acFuse: num(r.acCable.fuse, 0), acVolts: num(r.acVolts, 0), chemistry: CHEMISTRY[d.chemistry].name,
    series: d.panelsInSeries, strings: r.strings, pvCable: r.pvCable.label, coldVoc: num(r.coldVoc, 0), maxPV: num(d.controller.maxPVVolts, 0) };
  return text.replace(/\{(\w+)\}/g, (m, k) => v[k] ?? m);
}
export function bom(d, r) {
  const A = x => num(x, 0) + ' A', m = (c, len, sets = 1) => `${num(len * 2 * (c.runs * sets), 0)} m`, n = d.controller.count, g = region(d.site.region), chem = CHEMISTRY[d.chemistry];
  const b = [
    ['Solar panel', `${num(d.panel.watts, 0)} W, Voc ${num(d.panel.voc)} V, Isc ${num(d.panel.isc, 2)} A`, `${d.panelCount}`],
    ['Panel mounting', `Tilt ${num(d.site.tilt, 0)}°, facing ${num(d.site.azimuth, 0)}° true, rated for local wind and snow`, `${d.panelCount} panels`],
    ['MPPT charge controller', `${num(d.controller.maxPVVolts, 0)} V PV, ${A(d.controller.maxChargeAmps)}, ${d.systemVolts} V`, `${n}`],
    ['Battery', `${d.battery.volts} V class, ${num(d.battery.ampHours, 0)} Ah, ${chem.name}`, `${r.bank.series * r.bank.parallel}`],
    ['Inverter', `${num(d.inverter.watts, 0)} W pure sine, ${num(d.inverter.surgeWatts, 0)} W surge, ${d.systemVolts} V to ${num(r.acVolts, 0)} V ${frequency(g, d.site.longitude)} Hz`, '1'],
    ['Panel cable, two-core total', `${r.pvCable.label} UV-resistant PV cable`, m(r.pvCable, d.runs.pv, n)], ['Controller to battery cable', r.controllerCable.label, m(r.controllerCable, d.runs.controller, n)],
    ['Battery to inverter cable', r.inverterCable.label, m(r.inverterCable, d.runs.inverter)], ['AC cable', `${r.acCable.label}, line, neutral and earth`, `${num(d.runs.ac, 0)} m`],
  ];
  const part = (id, spec, q) => { if (d.fitted.includes(id)) b.push([partName(id), spec, q]); }, volts = num(chem.charge * d.systemVolts / 12, 0);
  part('pvIsolator', `DC, at least ${num(r.coldVoc, 0)} V and ${A(r.pvCable.fuse)}`, `${n}`);
  if (r.stringsPerController >= 3) part('stringFuses', `${A(r.stringFuse)} gPV, at least ${num(r.coldVoc, 0)} V DC`, `${r.strings * 2}`);
  part('pvSPD', `Type 2 DC, above ${num(r.coldVoc, 0)} V`, `${n}`);
  part('controllerBreaker', `${A(r.controllerCable.fuse)} DC, above ${volts} V`, `${n}`);
  part('batteryFuse', `${A(r.inverterCable.fuse)} Class T or NH, above ${volts} V DC, 20 kA breaking capacity or more`, '1');
  part('batteryIsolator', `DC, ${A(r.inverterCable.fuse)} or more`, '1');
  part('precharge', `${num(r.precharge.ohms, 2)} Ω, ${num(r.precharge.resistorWatts, 0)} W wire-wound, with push button`, '1');
  if (d.chemistry === 'lifepo4') part('bms', `${chargeSettings(d.chemistry, d.systemVolts).cells} cells, ${A(r.inverterCable.fuse)} or more in total`, `${d.batteryStrings}`);
  part('acBreaker', `${A(r.acCable.fuse)}, ${num(r.acVolts, 0)} V AC`, '1'); part('rcd', '30 mA, Type A or better', '1'); part('acSPD', `Type 2, ${num(r.acVolts, 0)} V AC`, '1');
  part('earthing', `Earth bar, electrode, bonding cable and clamps to ${g.standard}`, '1 set');
  return b;
}
export const bomCSV = d => [['Item', 'Specification', 'Quantity'].join(','), ...bom(d, evaluate(d)).map(row => row.map(c => `"${c.replaceAll('"', '""')}"`).join(','))].join('\r\n') + '\r\n';
export const xml = s => String(s).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
export const shown = (d, r, part) => !part || (d.fitted.includes(part === 'earthing' ? 'earthing' : part) && (part !== 'stringFuses' || r.stringsPerController >= 3));
export function svg(d) {
  const s = data.schematic, r = evaluate(d), colour = { positive: '#c62828', negative: '#1f2a37', line: '#7a4a1e', neutral: '#2b6cb0', earth: '#2e8b3d' }, g = region(d.site.region);
  let o = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -44 ${num(s.width)} ${num(s.height + 74)}" font-family="Helvetica, Arial, sans-serif" font-size="9">\n<!-- SPDX-License-Identifier: GPL-3.0-or-later. Made with HeliosFlow. -->\n<rect x="0" y="-44" width="${num(s.width)}" height="${num(s.height + 74)}" fill="#fff"/>\n`;
  o += `<text x="12" y="-26" font-size="13" font-weight="bold">${xml(d.name)}</text><text x="12" y="-13" fill="#555">${num(r.arrayWatts / 1000, 2)} kWp, ${num(r.bank.totalWh / 1000)} kWh, ${xml(g.standard)}</text>\n`;
  for (const w of s.wires) if (shown(d, r, w.part)) {
    const p = []; for (let i = 0; i < w.points.length; i += 2) p.push(`${num(w.points[i])},${num(w.points[i + 1])}`);
    o += `<polyline points="${p.join(' ')}" fill="none" stroke="${colour[w.pole]}" stroke-width="${w.circuit === 'battery' ? 3 : w.circuit === 'earth' || w.circuit === 'tap' ? 1 : 2}"/>\n`;
  }
  for (let i = 0; i < s.dots.length; i += 2) if (!s.dotParts[i / 2] || d.fitted.includes(s.dotParts[i / 2])) o += `<circle cx="${num(s.dots[i])}" cy="${num(s.dots[i + 1])}" r="2.5"/>\n`;
  o += '<rect x="43" y="233" width="10" height="8" fill="#1f2a37"/><rect x="107" y="233" width="10" height="8" fill="#c62828"/>\n';
  for (const n of s.nodes) {
    const on = shown(d, r, n.part);
    if (n.part === 'stringFuses' && !on) continue;
    o += `<rect x="${num(n.x)}" y="${num(n.y)}" width="${num(n.w)}" height="${num(n.h)}" rx="4" fill="${on ? '#eaf2f8' : '#fff'}" stroke="${on ? '#24506e' : '#c62828'}"${on ? '' : ' stroke-dasharray="4 3"'}/>\n`;
    label(n.id, d, r).forEach((t, i) => { o += `<text x="${num(n.lx)}" y="${num(n.ly + i * 11)}" text-anchor="${n.anchor}">${xml(t)}</text>\n`; });
    const inside = { pv: 'Panels', mppt: 'Controller', inverter: 'Inverter', loads: 'Loads' }[n.id];
    if (inside) o += `<text x="${num(n.x + n.w / 2)}" y="${num(n.y + n.h / 2 + 3)}" text-anchor="middle" font-weight="bold">${inside}</text>\n`;
  }
  for (const l of s.cableLabels) o += `<text x="${num(l.x)}" y="${num(l.y)}" text-anchor="${l.anchor}" fill="#24506e" font-style="italic">${xml(cableOf(l.circuit, r).label)}</text>\n`;
  return o + `<text x="12" y="${num(s.height + 20)}" fill="#555" font-size="7.5">Planning drawing. Have a qualified electrician check it against ${xml(g.family === 'IEC' ? 'your national rules' : g.standard)} before you build.</text>\n</svg>\n`;
}
/** Reads a design file and refuses values that would break the calculators. */
export function parseDesign(text) {
  let d; try { d = JSON.parse(text); } catch { throw new Error('This file is not a HeliosFlow design.'); }
  if (d?.format > 1) throw new Error('This design was made with a newer version of HeliosFlow.');
  const same = (a, b) => typeof a === typeof b && Array.isArray(a) === Array.isArray(b) && (a === null || typeof a !== 'object' || Array.isArray(a) || Object.keys(b).every(k => a[k] != null && same(a[k], b[k]))) && (typeof a !== 'number' || Number.isFinite(a));
  const int = (x, a, b) => Number.isInteger(x) && x >= a && x <= b;
  const ok = d && same(d, example()) && [12, 24, 48].includes(d.systemVolts) && CHEMISTRY[d.chemistry] && WIRES[d.wires] && int(d.battery.volts, 1, 1000) && int(d.panelCount, 0, 10000) && int(d.panelsInSeries, 1, 100) && int(d.batteryStrings, 0, 1000) && int(d.controller.count, 1, 100)
    && [d.battery.ampHours, d.panel.watts, d.panel.voc, d.panel.vmp, d.panel.isc, d.panel.imp, d.controller.maxPVVolts, d.controller.maxPVAmps, d.controller.maxChargeAmps, d.inverter.watts, d.inverter.efficiency, d.systemEfficiency, d.prechargeAmps].every(x => x > 0 && x < 1e7)
    && abs(d.site.latitude) <= 90 && abs(d.site.longitude) <= 180 && d.fitted.every(p => PARTS.includes(p)) && d.loads.length <= 500 && d.loads.every(l => same(l, load('', 1, 1)) && l.watts >= 0 && l.watts < 1e7 && int(l.quantity, 0, 10000));
  if (!ok) throw new Error('This file is not a HeliosFlow design.');
  return d;
}

// ---- Smart home
export function chargeSettings(chemistry, system) {
  const li = chemistry === 'lifepo4', cells = li ? system / 3 : system / 2, v = x => round(x * cells * 10) / 10;
  return { cells, absorb: v(li ? 3.5 : chemistry === 'agm' ? 2.4 : 2.45), float: v(li ? 3.375 : 2.25), inverterCutoff: v(li ? 3 : 1.9), bmsHigh: li ? 3.65 : 0, bmsLow: li ? 2.5 : 0 };
}
export function rtuRead(unit, address, count) {
  const b = [unit, 3, address >> 8, address & 255, count >> 8, count & 255];
  let c = 0xffff; for (const x of b) { c ^= x; for (let i = 0; i < 8; i++) c = c & 1 ? (c >> 1) ^ 0xa001 : c >> 1; }
  return [...b, c & 255, c >> 8];
}
export const hex = b => b.map(x => x.toString(16).toUpperCase().padStart(2, '0')).join(' ');
export const SOURCES = { victron: 'Victron GX (Modbus TCP)', tcp: 'Other inverter (Modbus TCP)', rtu: 'Serial inverter (Modbus RTU)', sensors: 'Sensors I already have' };
const REGISTERS = [[840, 'battery_voltage', 'Battery voltage', 'V', 'uint16', 10, 'voltage'], [841, 'battery_current', 'Battery current', 'A', 'int16', 10, 'current'], [842, 'battery_power', 'Battery power', 'W', 'int16', 1, 'power'],
  [843, 'battery_soc', 'Battery charge', '%', 'uint16', 1, 'battery'], [850, 'pv_power', 'Solar power', 'W', 'uint16', 1, 'power'], [817, 'load_power', 'House power', 'W', 'uint16', 1, 'power']];
export function homeAssistant(d, source, host) {
  const r = evaluate(d), h = String(host).replace(/[^\p{L}\p{M}\p{N}.\-_:/]/gu, '') || '192.168.1.50', p = 'heliosflow', chem = CHEMISTRY[d.chemistry], s = k => `sensor.${p}_${k}`;
  let y = `# HeliosFlow package for Home Assistant.\n# Save as config/packages/heliosflow.yaml, and in configuration.yaml add:\n#   homeassistant:\n#     packages: !include_dir_named packages\n# Designed: ${num(r.arrayWatts / 1000, 2)} kWp, ${num(r.bank.totalWh / 1000)} kWh ${chem.name}, ${d.systemVolts} V\n`;
  const modbus = (connection, unit, regs) => {
    y += `\nmodbus:\n  - name: ${p}\n${connection}    sensors:\n`;
    for (const [a, key, name, u, type, div, cls] of regs) y += `      - name: HeliosFlow ${name}\n        unique_id: ${p}_${key}\n        device_address: ${unit}\n        address: ${a}\n        input_type: holding\n        data_type: ${type}\n        scale: ${num(1 / div, 3)}\n        precision: ${div > 1 ? 1 : 0}\n        scan_interval: 10\n        unit_of_measurement: "${u}"\n        device_class: ${cls}\n        state_class: measurement\n`;
  };
  const tcp = `    type: tcp\n    host: ${h}\n    port: 502\n`;
  if (source === 'victron') modbus(tcp, 100, REGISTERS);
  else if (source === 'sensors') y += '\n# Uses your own sensors. Rename them, or change the entity IDs below: solar, house and battery power in W, battery charge in %.\n';
  else {
    y += "\n# Example register addresses 0 to 5: replace address, data_type and scale with the values in your inverter's Modbus table.\n";
    modbus(source === 'tcp' ? tcp : '    type: serial\n    method: rtu\n    port: /dev/ttyUSB0\n    baudrate: 9600\n    bytesize: 8\n    parity: N\n    stopbits: 1\n', 1, REGISTERS.map((x, i) => [i, ...x.slice(1)]));
  }
  const power = (id, name, expr) => `      - name: HeliosFlow ${name}\n        unique_id: ${p}_${id}\n        unit_of_measurement: "W"\n        device_class: power\n        state_class: measurement\n        state: "{{ [${expr}, 0] | max }}"\n`, state = k => `states('${s(k)}')`;
  y += '\ntemplate:\n  - sensor:\n' + power('battery_charging', 'Battery charging', `${state('battery_power')} | float(0)`) + power('battery_discharging', 'Battery discharging', `0 - ${state('battery_power')} | float(0)`);
  y += `  - binary_sensor:\n      - name: HeliosFlow Battery low\n        unique_id: ${p}_battery_low\n        device_class: occupancy\n        availability: "{{ has_value('${s('battery_charge')}') }}"\n        state: "{{ ${state('battery_charge')} | float(100) < ${num((1 - chem.dod) * 100 + 10, 0)} }}"\n`;
  y += `      - name: HeliosFlow Spare solar\n        unique_id: ${p}_spare_solar\n        device_class: occupancy\n        availability: "{{ has_value('${s('battery_charge')}') and has_value('${s('solar_power')}') }}"\n        state: "{{ ${state('battery_charge')} | float(0) >= 95 and ${state('solar_power')} | float(0) > ${num(max(100, r.arrayWatts * 0.1), 0)} }}"\n`;
  y += '\n# Riemann sums turn power (W) into energy (kWh) for the Energy dashboard.\nsensor:\n';
  const sums = [['solar_power', 'Solar energy', 'solar_energy'], ['house_power', 'House energy', 'house_energy'], ['battery_charging', 'Battery energy in', 'battery_energy_in'], ['battery_discharging', 'Battery energy out', 'battery_energy_out']];
  for (const [from, name, id] of sums) y += `  - platform: integration\n    source: ${s(from)}\n    name: HeliosFlow ${name}\n    unique_id: ${p}_${id}\n    unit_prefix: k\n    unit_time: h\n    round: 2\n    method: left\n    max_sub_interval:\n      minutes: 5\n`;
  y += '\nutility_meter:\n';
  for (const [, , id] of sums.slice(0, 2)) y += `  ${p}_${id}_daily:\n    source: ${s(id)}\n    name: HeliosFlow ${id === 'solar_energy' ? 'Solar' : 'House'} energy today\n    cycle: daily\n`;
  return y + `\n# Shares the two switches above with Apple Home as occupancy sensors, so Apple Home automations can react to them.\n# Pair with the code Home Assistant shows under Notifications.\nhomekit:\n  - name: HeliosFlow Bridge\n    port: 21065\n    filter:\n      include_entities:\n        - binary_sensor.${p}_battery_low\n        - binary_sensor.${p}_spare_solar\n`;
}
