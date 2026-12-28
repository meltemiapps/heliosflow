// SPDX-License-Identifier: GPL-3.0-or-later
import * as C from './core.js';
import { circuit } from './circuit.js';
import * as store from './store.js';
const { num, data, xml: esc } = C, $ = id => document.getElementById(id);

const ICON = {
  flow: '<circle cx="5" cy="5" r="2.5"/><circle cx="19" cy="19" r="2.5"/><path d="M8 5h5a4 4 0 0 1 0 8h-2a3 3 0 0 0 0 6h5"/>', calc: '<rect x="5" y="2.5" width="14" height="19" rx="2.5"/><path d="M8.5 7h7M8.5 12h.01M12 12h.01M15.5 12h.01M8.5 16.5h.01M12 16.5h.01M15.5 16.5h.01"/>',
  nav: '<path d="M21 3 3 10.5l7.5 3L13.5 21z"/>', home: '<path d="m3 11 9-8 9 8M5.5 9.5V20h13V9.5M12 13v3"/>', book: '<path d="M12 6c-2-2-5-2-9-2v14c4 0 7 0 9 2 2-2 5-2 9-2V4c-4 0-7 0-9 2zM12 6v14"/>',
  bolt: '<path d="M13 2 5 13.5h6L10 22l9-12h-6.5z"/>', sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M5 19l2-2M17 7l2-2"/>', ok: '<circle cx="12" cy="12" r="9"/><path d="m8 12.5 3 3 5-6"/>', bad: '<path d="M12 3 2 20h20zM12 10v4M12 17h.01"/>',
  off: '<path d="M3 3l18 18M8 13a7 7 0 0 1 3-1.5M5 10a11 11 0 0 1 3-2M12 6c3 0 5.5 1.5 7.5 4M12 18h.01"/>', no: '<circle cx="12" cy="12" r="9"/><path d="m6 6 12 12"/>', go: '<path d="m9 5 7 7-7 7"/>', back: '<path d="m15 5-7 7 7 7"/>', list: '<path d="M9 6h12M9 12h12M9 18h12M4 6h.01M4 12h.01M4 18h.01"/>',
  battery: '<rect x="2" y="7" width="17" height="10" rx="2"/><path d="M22 10v4M6 10v4M10 10v4"/>', panel: '<rect x="3" y="4" width="18" height="16" rx="1.5"/><path d="M3 12h18M9 4v16M15 4v16"/>', cable: '<path d="M4 4v5a4 4 0 0 0 4 4h8a4 4 0 0 1 4 4v3M2 4h4M18 20h4"/>', cold: '<path d="M12 2v20M4 7l16 10M20 7 4 17"/>', play: '<path d="M7 4v16l13-8z"/>', pause: '<path d="M8 5v14M16 5v14"/>', image: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="m3 17 6-5 4 3 3-3 5 4"/>', wave: '<path d="M2 12q5-14 10 0t10 0"/>',
};
$('icons').innerHTML = Object.entries(ICON).map(([k, v]) => `<symbol id="i-${k}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${v}</symbol>`).join('');
const icon = n => `<svg aria-hidden="true"><use href="#i-${n}"/></svg>`;
const TABS = [['studio', 'flow', 'Studio', 'Circuit studio'], ['calculator', 'calc', 'Calculator', 'Calculator'], ['sun', 'nav', 'Sun', 'GPS and sun'], ['home', 'home', 'Home', 'Smart home'], ['guides', 'book', 'Guides', 'Build guides']];
const MONTHS = Array.from({ length: 12 }, (_, m) => new Date(2025, m, 15).toLocaleString('en', { month: 'long' }));
const WALLS = { aegean: 'Aegean Sky', light: 'Light', dark: 'Dark' };
const PRESETS = [['Fridge freezer', 100, 10, { surge: 5 }], ['LED light', 9, 5], ['Laptop', 60, 6], ['Phone charger', 15, 2], ['Television', 80, 4], ['Internet router', 12, 24, { isDC: true }], ['Starlink dish', 75, 12], ['Water pump', 750, 1, { surge: 3 }], ['Washing machine', 500, 1, { surge: 3 }], ['Microwave oven', 1200, 0.3, { surge: 1.5 }], ['Induction hob', 1800, 1], ['Kettle', 2000, 0.2], ['Ceiling fan', 45, 8, { surge: 1.5 }], ['Air conditioner', 900, 5, { surge: 4 }], ['DC fridge', 50, 9, { surge: 3, isDC: true }], ['Inverter idle use', 25, 24]];

let design, report, row, tilts, day, saved = [];
const ui = { mode: 'flow', hour: 13, month: new Date().getMonth(), step: 0, checked: [], playing: false, source: 'victron', host: '', bms: 'jk', unit: 1, address: 0, count: 2, guide: null, dialog: null, wall: 'aegean', copied: null };

// ---- Pieces
const kWh = wh => num(wh / 1000) + ' kWh', W = x => num(x, 0) + ' W';
const place = s => `${Math.abs(s.latitude).toFixed(4)}° ${s.latitude < 0 ? 'S' : 'N'}, ${Math.abs(s.longitude).toFixed(4)}° ${s.longitude < 0 ? 'W' : 'E'}`;
const facing = a => `True ${['north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west'][Math.round(a / 45) % 8]} (${num(a, 0)}°)`;
const card = (ic, title, body, cls = '') => `<section class="card ${cls}"><h2>${icon(ic)}${title}</h2>${body}</section>`;
const rows = a => `<dl>${a.map(([k, v]) => `<div><dt>${k}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>`;
const note = t => `<p class="note">${t}</p>`;
const btn = (act, text, { id = '', ic = '', cls = '', off = false, aria = '' } = {}) => `<button type="button" class="btn ${cls}" data-act="${act}" data-id="${esc(id)}"${off ? ' disabled' : ''}${aria ? ` aria-label="${esc(aria)}"` : ''}>${ic ? icon(ic) : ''}${text}</button>`;
/** Number box bound to a path in the design, or in `ui` when the path starts with "ui.". */
const field = (path, text, unit, lo, hi, { step = 'any', scale = 1, int = false } = {}) => `<label>${text}${unit ? ` (${unit})` : ''}<input id="${path}" data-k="${path}" type="number" inputmode="decimal" min="${lo}" max="${hi}" step="${int ? 1 : step}" data-scale="${scale}"${int ? ' data-int="1"' : ''} value="${num(get(path) * scale, 4)}"></label>`;
const select = (path, text, options) => `<label>${text}<select id="${path}" data-k="${path}">${options.map(([v, n]) => `<option value="${esc(v)}"${String(get(path)) === String(v) ? ' selected' : ''}>${esc(n)}</option>`).join('')}</select></label>`;
const check = (path, text) => `<label class="tick"><input type="checkbox" id="${path}" data-k="${path}"${get(path) ? ' checked' : ''}>${text}</label>`;
const slider = (path, text, lo, hi, step, shown) => `<label>${text}<span class="slide"><input type="range" id="${path}" data-k="${path}" min="${lo}" max="${hi}" step="${step}" value="${get(path)}" aria-valuetext="${esc(shown)}"><output>${esc(shown)}</output></span></label>`;
const segmented = (path, options) => `<div class="seg" role="group">${options.map(([v, n]) => `<button type="button" data-act="set" data-id="${path}=${v}" aria-pressed="${String(get(path)) === String(v)}">${n}</button>`).join('')}</div>`;
const f = (...a) => `<div class="f">${a.join('')}</div>`;
const code = (name, text) => `<pre tabindex="0" aria-label="${name}">${esc(text)}</pre><div class="row">${btn('copy', ui.copied === name ? 'Copied' : 'Copy', { id: name })}${btn('save', 'Download', { id: name })}</div>`;
const get = path => { const [o, keys] = path.startsWith('ui.') ? [ui, path.slice(3)] : [design, path]; return keys.split('.').reduce((x, k) => x[k], o); };
function set(path, value) { const [o, p] = path.startsWith('ui.') ? [ui, path.slice(3)] : [design, path], keys = p.split('.'), last = keys.pop(); keys.reduce((x, k) => x[k], o)[last] = value; }

const finding = x => `<li><b class="${x.level === 'ok' ? 'ok' : x.level === 'danger' ? 'bad' : 'warn'}">${icon(x.level === 'ok' ? 'ok' : 'bad')}</b><div>${esc(x.title)}: ${x.level === 'ok' ? 'passes' : 'needs work'}<span>${esc(x.detail)}</span>${x.reference ? `<span class="ref">${esc(x.reference)}</span>` : ''}</div></li>`;
function findings(list) {
  const bad = list.filter(x => x.level !== 'ok').sort((a, b) => (b.level === 'danger') - (a.level === 'danger')), good = list.filter(x => x.level === 'ok');
  return `<ul class="checks">${bad.map(finding).join('')}</ul>${good.length ? `<details><summary class="ok">${good.length} checks pass</summary><ul class="checks">${good.map(finding).join('')}</ul></details>` : ''}`;
}
function verdict() { const n = C.problems(report), danger = [...report.sizing, ...report.protection].some(x => x.level === 'danger'); return `<p class="verdict ${n ? danger ? 'bad' : 'warn' : 'ok'}" role="status">${icon(n ? 'bad' : 'ok')}${n ? `${n} check${n === 1 ? '' : 's'} need${n === 1 ? 's' : ''} work` : 'All sizing and protection checks pass'}</p>`; }
const budget = link => card('sun', 'Energy budget', `<div class="sum"><svg class="ring" viewBox="0 0 110 110" role="img" aria-label="${num(report.autonomyDays)} days stored"><defs><linearGradient id="rg" y2="1"><stop stop-color="#ffb454"/><stop offset="1" stop-color="#5fe08d"/></linearGradient></defs><circle cx="55" cy="55" r="45" fill="none" stroke="#5b7a92" stroke-width="9"/><circle cx="55" cy="55" r="45" fill="none" stroke="url(#rg)" stroke-width="9" stroke-linecap="round" stroke-dasharray="${num(Math.min(1, report.autonomyDays / Math.max(0.1, design.autonomyDays)) * 283, 0)} 283" transform="rotate(-90 55 55)"/><text x="55" y="60" font-size="26" font-weight="700">${num(report.autonomyDays)}</text><text x="55" y="76" font-size="11">days stored</text></svg>${rows([[design.darkestMonth ? 'Darkest month' : 'Average day', kWh(report.designProductionWh)], ['Daily use', kWh(report.load.batteryWh)], ['Surge margin', num(report.surgeMargin * 100, 0) + ' %']])}</div>${link ? `<div class="row">${btn('go', 'Open calculator', { id: 'calculator', ic: 'calc' })}</div>` : ''}`);

// ---- Screens
const months = MONTHS.map((m, i) => [i, m]);
const SCREENS = {
  studio() {
    let panel;
    if (ui.mode === 'flow') {
      const s = day[ui.hour];
      panel = circuit(design, report, { f: s }) + f(slider('ui.hour', 'Solar time', 0, 23, 1, String(ui.hour).padStart(2, '0') + ':00'), select('ui.month', 'Month', months)) + rows([['Panels', W(s.pvWatts)], [s.batteryWatts >= 0 ? 'Battery charging' : 'Battery giving', W(Math.abs(s.batteryWatts))], ['Loads, with inverter loss', W(s.loadWatts)]])
        + (s.shortWatts > 1 ? `<p class="bad">The battery is empty: ${W(s.shortWatts)} cannot be supplied.</p>` : '') + note('Simulated from average sunshine for an average day.');
    } else if (ui.mode === 'wiring') {
      const steps = data.schematic.steps, s = steps[ui.step], fill = t => esc(C.fill(t, design, report));
      panel = `<div class="stepper" aria-live="polite"><p class="soft">Step ${ui.step + 1} of ${steps.length}</p><h3>${esc(s.title)}</h3><p>${fill(s.text)}</p><label class="tick"><input type="checkbox" data-act="done" data-id="${ui.step}"${ui.checked.includes(ui.step) ? ' checked' : ''}><span class="${ui.checked.includes(ui.step) ? 'ok' : ''}">${fill(s.check)}</span></label></div>
<div class="row between">${btn('step', icon('back'), { id: -1, cls: 'x', off: ui.step === 0, aria: 'Previous step' })}${btn('play', ui.playing ? 'Pause' : 'Play', { ic: ui.playing ? 'pause' : 'play', cls: 'main' })}${btn('step', icon('go'), { id: 1, cls: 'x', off: ui.step === steps.length - 1, aria: 'Next step' })}</div>` + circuit(design, report, { step: ui.step }) + note('Practise the order here first. Work on the real system with every isolator off, and leave mains wiring to a qualified person.');
    } else {
      const g = C.region(design.site.region);
      panel = circuit(design, report, { tap: true }) + note('Select a safety part to remove it or put it back, and see what goes wrong without it.') + verdict() + findings(report.protection)
        + `<details><summary>Parts fitted</summary>${C.PARTS.map(p => `<label class="tick"><input type="checkbox" data-act="part" data-id="${p}"${design.fitted.includes(p) ? ' checked' : ''}>${esc(C.partName(p))}</label>`).join('')}</details>` + note(`Passing these checks does not certify the installation. References are to the rules for ${esc(g.name)}: ${esc(g.standard)}.`);
    }
    return [card('bolt', 'Circuit and power flow', segmented('ui.mode', [['flow', 'Live flow'], ['wiring', 'Wiring'], ['safety', 'Safety']]) + panel),
      card('list', esc(design.name || 'Untitled'), `<div class="row first">${btn('dialog', 'Designs', { id: 'designs' })}${btn('dialog', 'Export', { id: 'export' })}</div>`) + budget(true)
      + card('nav', 'Solar tilt and location', rows([['Location', place(design.site)], ['Panels face', facing(design.site.azimuth)], ['Tilt', num(design.site.tilt, 0) + '°'], ['Local supply', C.supply(C.region(design.site.region))]]) + `<div class="row">${btn('go', 'Change location', { id: 'sun', ic: 'nav' })}</div>`)
      + (ui.mode === 'safety' ? '' : card('ok', 'Design checks', verdict() + findings([...report.sizing, ...report.protection])))];
  },
  calculator() {
    const r = report, d = design, g = C.region(d.site.region), cable = (n, c) => [n, c.fits ? c.label : 'None fits'], lost = (n, c) => `<p class="small ${c.fits ? 'soft' : 'bad'}">${n}: ${num(c.amps)} A, ${num(c.fuse, 0)} A fuse, ${num(c.dropVolts, 2)} V (${num(c.dropPercent)} %) lost</p>`;
    const loads = d.loads.map((l, i) => { const p = `loads.${i}.`, n = esc(l.name); return `<li class="load"><label>Appliance<input id="${p}name" data-k="${p}name" type="text" maxlength="80" value="${n}"></label>${btn('drop', '×', { id: l.id, cls: 'x', aria: `Delete ${l.name}` })}<div class="f">${field(p + 'watts', 'Watts', '', 0, 100000)}${field(p + 'quantity', 'Number', '', 1, 1000, { int: true })}${field(p + 'hoursPerDay', 'Hours', '', 0, 24)}${field(p + 'surge', 'Surge ×', '', 1, 10)}</div>${check(p + 'isDC', `Runs on battery DC. Uses ${kWh(l.watts * l.quantity * l.hoursPerDay)} a day`)}</li>`; }).join('');
    return [budget() + card('list', 'What you want to run', `<ul>${loads || '<li class="soft">Add your appliances to start.</li>'}</ul><label class="add">Add appliance<select id="add" data-act="add"><option value="">Choose</option><option value="-1">Something else</option>${PRESETS.map((p, i) => `<option value="${i}">${p[0]}</option>`).join('')}</select></label>` + note('Motors and compressors need 3 to 7 times their power to start. Electronics and heaters need 1.'))
      + card('battery', 'Battery bank', f(select('chemistry', 'Chemistry', Object.entries(C.CHEMISTRY).map(([k, v]) => [k, v.name])), select('systemVolts', 'System voltage', [12, 24, 48].map(v => [v, v + ' V'])), select('battery.volts', 'One battery', [2, 6, 12, 24, 48].filter(v => d.systemVolts % v === 0).map(v => [v, v + ' V'])), field('battery.ampHours', 'Capacity of one', 'Ah', 1, 5000), field('batteryStrings', 'In parallel', '', 0, 50, { int: true }), field('autonomyDays', 'Days without sun', '', 0.5, 30))
        + rows([['Bank', `${r.bank.series} in series × ${r.bank.parallel} in parallel`], ['Stored', `${num(r.bank.ampHours, 0)} Ah, ${kWh(r.bank.totalWh)}`], [`Usable at ${num(C.CHEMISTRY[d.chemistry].dod * 100, 0)} %`, kWh(r.bank.usableWh)], ['Needed', `${kWh(r.requiredBatteryWh)}, ${r.requiredStrings} in parallel`]]))
      + card('wave', 'Inverter', f(field('inverter.watts', 'Continuous', 'W', 50, 100000), field('inverter.surgeWatts', 'Surge', 'W', 50, 300000), field('inverter.efficiency', 'Efficiency', '%', 50, 99, { scale: 100 }), field('inverter.microfarads', 'Input capacitors', 'µF', 0, 1000000)) + (g.highVolts ? check('inverter.splitPhase', `Two-line output (${g.volts}/${g.highVolts} V)`) : '') + rows([['Everything on', W(r.load.acWatts)], ['Recommended', W(r.requiredInverterWatts) + ' or more'], ['Largest start', W(r.load.surgeWatts)]])),
    card('bolt', 'Size it for me', `<p class="soft">Choose panels, batteries, inverter and controllers that carry your loads at your location. This replaces the current sizes.</p><div class="row">${btn('recommend', 'Use recommended sizes', { cls: 'main', off: !d.loads.length })}</div>`)
      + card('panel', 'Solar panels', f(field('panel.watts', 'Power', 'W', 1, 1000), field('panel.voc', 'Open-circuit Voc', 'V', 1, 200), field('panel.vmp', 'Working Vmp', 'V', 1, 200), field('panel.isc', 'Short-circuit Isc', 'A', 0.1, 40), field('panel.imp', 'Working Imp', 'A', 0.1, 40), field('panel.vocCoefficient', 'Voc per °C', '%', -1, 0), field('panel.powerCoefficient', 'Power per °C', '%', -1, 0), field('panelCount', 'Panels', '', 0, 1000, { int: true }), field('panelsInSeries', 'In series', '', 1, 40, { int: true }), field('systemEfficiency', 'Yield after losses', '%', 30, 95, { scale: 100 }))
        + check('darkestMonth', 'Size for the darkest month') + rows([['Array', num(r.arrayWatts / 1000, 2) + ' kWp'], ['Needed', `${num(r.requiredArrayWatts / 1000, 2)} kWp, ${r.requiredPanels} panels`], ['Sun hours used', num(r.designSunHours, 2)]]))
      + card('cold', 'MPPT and cold voltage', f(field('controller.maxPVVolts', 'Controller limit', 'V', 10, 1500), field('controller.maxPVAmps', 'Largest PV current', 'A', 1, 500), field('controller.maxChargeAmps', 'Charge current', 'A', 1, 500), field('controller.count', 'Controllers', '', 1, 20, { int: true }), field('site.minTemp', 'Coldest', '°C', -80, 25), field('site.maxTemp', 'Hottest', '°C', 0, 60))
        + rows([['String voltage in the cold', num(r.coldVoc) + ' V'], ['By NEC table 690.7(A)', num(r.necTableVoc) + ' V'], ['Panels in series', `${r.minSeries} to ${r.maxSeries}`]]) + findings(r.sizing.filter(x => ['coldVoc', 'hotVmp', 'strings', 'pvAmps', 'chargeAmps'].includes(x.id))))
      + card('cable', 'Cables and fuses', segmented('wires', [['awg', 'AWG'], ['metric', 'mm²']]) + f(field('runs.pv', 'Panels to controller', 'm', 0.1, 500), field('runs.controller', 'Controller to battery', 'm', 0.1, 100), field('runs.inverter', 'Battery to inverter', 'm', 0.1, 50), field('runs.ac', 'Inverter to loads', 'm', 0.1, 500), field('site.cableTemp', 'Air around cables', '°C', -20, 60))
        + rows([cable('Panels', r.pvCable), cable('Controller', r.controllerCable), cable('Battery and inverter', r.inverterCable), cable('AC', r.acCable)]) + lost('Panels', r.pvCable) + lost('Controller', r.controllerCable) + lost('Battery', r.inverterCable) + lost('AC', r.acCable) + note('One-way lengths, copper. Fuses have a 25 % margin, and every cable can carry its fuse rating at this temperature.'))
      + card('bolt', 'Capacitor pre-charge', f(field('prechargeAmps', 'Highest current', 'A', 0.5, 100)) + rows([['Resistor', `${num(r.precharge.ohms, 2)} Ω, ${num(r.precharge.resistorWatts, 0)} W`], ['Hold for', num(r.precharge.seconds, 2) + ' s'], ['Energy absorbed', num(r.precharge.joules) + ' J'], ['Surge without it', `about ${num(Math.round(r.precharge.unprotectedAmps / 100) * 100, 0)} A`]]) + note('The surge assumes 20 mΩ of cable and battery resistance. Ask the inverter maker for the capacitor value if the data sheet leaves it out.'))];
  },
  sun() {
    const s = design.site, g = C.region(s.region), c = C.climateAt(s.latitude, s.longitude), h = report.sunHours, top = Math.max(1, ...h), low = Math.min(...h), n = C.MEAN_DAY[ui.month];
    const bars = `<svg class="chart" viewBox="0 0 320 170" role="img" aria-label="Sun hours by month: ${h.map((x, i) => `${MONTHS[i]} ${num(x)}`).join(', ')}">${h.map((x, i) => `<rect x="${8 + i * 26}" y="${num(140 - x / top * 118)}" width="19" height="${num(x / top * 118)}" rx="3" class="${x === low ? 'fp' : 'fn'}"/><text x="${17.5 + i * 26}" y="${num(134 - x / top * 118)}" font-size="9">${num(x)}</text><text x="${17.5 + i * 26}" y="157" font-size="11" class="soft">${MONTHS[i][0]}</text>`).join('')}</svg>`;
    const at = hour => `${num(320 * hour / 24)} ${num(130 - Math.max(0, C.sunPosition(s.latitude, n, hour).elevation) * 1.3)}`, noon = Math.max(0, C.sunPosition(s.latitude, n, 12).elevation);
    const path = `<svg class="chart" viewBox="0 0 320 152" role="img" aria-label="The sun reaches ${num(noon, 0)} degrees at noon"><path d="M0 130L${Array.from({ length: 97 }, (_, i) => at(i / 4)).join('L')}L320 130z" class="arc"/><path d="M0 130H320" stroke="#bfd3e2"/><circle cx="160" cy="${num(130 - noon * 1.3)}" r="8" class="fp"/>${[6, 12, 18].map(x => `<text x="${320 * x / 24}" y="147" font-size="11" class="soft">${x}:00</text>`).join('')}</svg>`;
    const tilt = (name, v) => `<div class="pick"><span>${name}</span>${btn('tilt', v + '°', { id: v, aria: `Use ${v} degrees, ${name}` })}</div>`;
    return [card('nav', 'Location', `<div class="row first">${btn('locate', ui.locating ? 'Finding you' : 'Use my location', { ic: 'nav', cls: 'main', off: ui.locating })}</div>${ui.locationProblem ? `<p class="bad" role="alert">${esc(ui.locationProblem)}</p>` : ''}` + f(field('site.latitude', 'Latitude, south negative', '°', -90, 90), field('site.longitude', 'Longitude, west negative', '°', -180, 180)) + note('Your position stays on this device.'))
      + card('bolt', 'Local supply and rules', select('site.region', 'Country', data.regions.map(r => [r.iso, r.name])) + rows([['Voltage and frequency', g.iso === 'JP' ? `${g.volts}/${g.highVolts ?? 200} V, ${C.frequency(g, s.longitude)} Hz here` : C.supply(g)], ...(g.plugs ? [['Plug types', [...g.plugs].join(', ')]] : []), ['Wiring rules', g.standard]]) + note('The country is guessed from a small offline map, so check it near a border. Voltages can differ within a country.'))
      + card('sun', 'Sun hours by month', bars + rows([['Darkest month', num(low, 2) + ' h a day'], ['Yearly average', num(C.yearlyMean(h), 2) + ' h a day']]) + note('Hours of full sun (1,000 W/m²) on your tilted panels, from NASA POWER averages for 2001 to 2025. Local shade and hills are not included.')),
    card('panel', 'Panel tilt and direction', rows([['Face', facing(C.bestAzimuth(s.latitude))]]) + tilt('Best over the year', tilts.year) + tilt('Best for the darkest month', tilts.darkest) + tilt('Summer half-year', tilts.summer) + tilt('Winter half-year', tilts.winter) + slider('site.tilt', 'Tilt', 0, 90, 1, num(s.tilt, 0) + '°') + slider('site.azimuth', 'Direction', 0, 355, 5, num(s.azimuth, 0) + '°') + rows([['Panels face', facing(s.azimuth)], ['Yearly average', num(C.yearlyMean(h), 2) + ' sun hours']]) + note('Directions are from true north, not magnetic north.'))
      + card('sun', 'Sun path', select('ui.month', 'Month', months) + path + rows([['Height at noon', num(noon, 0) + '°'], ['Daylight', num(C.dayLength(s.latitude, n)) + ' hours']]))
      + card('cold', 'Design temperatures', rows([['Coldest hour', num(c.minTemp, 0) + ' °C'], ['Hottest hour', num(c.maxTemp, 0) + ' °C']]) + note('Extremes for 2001 to 2025 in an area of about 100 km. Mountain sites can be colder: change the temperatures in the calculator.'))];
  },
  home() {
    const b = data.bms.find(x => x.id === ui.bms), c = C.chargeSettings(design.chemistry, design.systemVolts), li = t => `<li>${t}</li>`;
    return [card('home', 'Home Assistant', `<p class="soft">A ready package with sensors, energy totals (Riemann sums), daily meters and a bridge to Apple Home.</p>` + select('ui.source', 'Data from', Object.entries(C.SOURCES)) + `<label>Address of the GX device or inverter<input id="ui.host" data-k="ui.host" type="text" autocomplete="off" autocapitalize="none" spellcheck="false" placeholder="192.168.1.50" value="${esc(ui.host)}"></label>` + code('heliosflow.yaml', C.homeAssistant(design, ui.source, ui.host)) + note('Save it as config/packages/heliosflow.yaml, check the configuration, then restart Home Assistant.'))
      + card('home', 'Apple Home and Matter', `<p class="soft">Apple Home has no solar or battery-bank accessory, so HeliosFlow reaches it through Home Assistant.</p><ul class="bullets">${li('The package above shares two sensors: Battery low and Spare solar. They appear in Apple Home as occupancy sensors.')}${li('In the Home app, add an accessory and enter the code that Home Assistant shows under Notifications.')}${li('Use them in automations, such as starting a water heater when Spare solar is detected.')}${li('Matter smart plugs can be added to Home Assistant and to Apple Home at the same time, and work without the internet.')}</ul>` + note('HeliosFlow itself does not connect to Apple Home.'))
      + card('bolt', 'Victron GX, live', `<p class="tag">Not connected</p><p class="soft">Web browsers cannot speak Modbus TCP, so live readings need the iPhone, iPad or Mac app. The Home Assistant package above works with every version.</p>`),
    card('battery', 'Battery management', select('ui.bms', 'BMS', data.bms.map(x => [x.id, x.name])) + rows([['Port', b.port], ['Protocol', b.protocolName]]) + `<p class="mono">Request: ${b.request}</p>` + code('battery-bms.yaml', b.esphome) + '<h3>Charge settings to start from</h3>' + rows([['Cells in series', c.cells], ['Absorption', num(c.absorb) + ' V'], ['Float', num(c.float) + ' V'], ['Inverter cut-off', num(c.inverterCutoff) + ' V'], ...(c.bmsHigh ? [['BMS limits for one cell', `${num(c.bmsLow, 2)} to ${num(c.bmsHigh, 2)} V`]] : [])]) + note("The battery maker's own values come first."))
      + card('cable', 'Modbus RTU request', f(field('ui.unit', 'Unit', '', 1, 247, { int: true }), field('ui.address', 'First register', '', 0, 65535, { int: true }), field('ui.count', 'Registers', '', 1, 125, { int: true })) + `<p class="mono">${C.hex(C.rtuRead(ui.unit, ui.address, ui.count))}</p>` + note('Function 3, read holding registers, with the CRC at the end. Use it to test an inverter over RS485.'))
      + card('no', 'Where your data goes', '<p class="soft">Nowhere. There is no account, analytics or advertising. Your designs stay in this browser, and this page contacts no server except the one that delivered it.</p>')];
  },
  guides() {
    const g = data.guides.find(x => x.id === ui.guide);
    if (g) return [`<div class="row first">${btn('guide', 'All guides', { ic: 'back' })}</div>` + card('book', esc(g.title), `<h3>${esc(g.summary)}</h3>${g.text.map(t => `<p class="para">${esc(t)}</p>`).join('')}`), card('ok', 'Remember', `<ul class="bullets">${g.points.map(p => `<li>${esc(p)}</li>`).join('')}</ul>`)];
    return [card('book', 'Learn', `<ul class="guides">${data.guides.map(x => `<li><button type="button" data-act="guide" data-id="${x.id}"><span><b>${esc(x.title)}</b><span class="soft">${esc(x.summary)}</span></span>${icon('go')}</button></li>`).join('')}</ul>`),
      card('image', 'Wallpaper', `<div class="walls">${Object.entries(WALLS).map(([k, n]) => `<button type="button" data-act="wall" data-id="${k}" aria-pressed="${ui.wall === k}"><img src="img/wall-${k}-tall.jpg" alt="" loading="lazy">${n}</button>`).join('')}</div><p class="note"><a download="heliosflow-${ui.wall}-tall.jpg" href="img/wall-${ui.wall}-tall.jpg">Download for a phone</a>, <a download="heliosflow-${ui.wall}-wide.jpg" href="img/wall-${ui.wall}-wide.jpg">for a computer</a></p>`)
      + card('book', 'About HeliosFlow', rows([['Version', '1.0.0'], ['Licence', 'GNU GPL, version 3 or later']]) + '<p class="soft para">Free and open source. No advertising, no tracking and no data collection. Your designs stay on this device.</p><p class="para"><a href="LICENSE.txt">Read the licence</a>, <a href="https://github.com/meltemiapps/heliosflow" rel="noreferrer">source code</a></p>' + note('This program comes with no warranty. Sunshine and temperature data: NASA POWER. Country outlines: Natural Earth. Voltages and plugs: IEC World Plugs, through Wikipedia (CC BY-SA 4.0).'))];
  },
};
function dialog() {
  if (ui.dialog === 'export') return `<h2>Export</h2><p class="soft">Files are made on this device. They contain the location in your design.</p><div class="stack">${btn('print', 'Full report (print or save as PDF)')}${btn('save', 'Wiring diagram (SVG)', { id: 'svg' })}${btn('save', 'Parts list (CSV)', { id: 'csv' })}${btn('save', 'Design file (JSON)', { id: 'json' })}</div><div class="row">${btn('close', 'Done', { cls: 'main' })}</div>`;
  return `<h2>Designs</h2><label>Name of the open design<input id="name" data-k="name" type="text" maxlength="80" value="${esc(design.name)}"></label><ul class="saved">${saved.map(s => `<li>${btn('open', `${esc(s.name || 'Untitled')}<span class="soft">${new Date(s.updated).toLocaleString([], { dateStyle: 'medium', timeStyle: 'short' })}</span>`, { id: s.id, cls: s.id === row.id ? 'current' : '' })}${ui.deleting === s.id ? btn('delete', 'Delete for good', { id: s.id, cls: 'danger' }) : btn('ask', '×', { id: s.id, cls: 'x', aria: `Delete ${s.name}` })}</li>`).join('')}</ul><div class="stack">${btn('new', 'New design')}${btn('duplicate', 'Duplicate this design')}${btn('example', 'Example house')}${btn('import', 'Import a design file')}</div><div class="row">${btn('close', 'Done', { cls: 'main' })}</div>`;
}
function printout() {
  const d = design, r = report, g = C.region(d.site.region), all = [...r.sizing, ...r.protection], fill = t => esc(C.fill(t, d, r)), c = (n, x) => [n, `${x.label}, ${num(x.fuse, 0)} A, ${num(x.dropPercent)} % drop`];
  return `<h1>${esc(d.name)}</h1><p>HeliosFlow off-grid solar report. Planning estimates: have a qualified electrician check the design against ${esc(g.standard)} before you build.</p>${rows([['Location', place(d.site)], ['Panels', `${d.panelCount} × ${num(d.panel.watts, 0)} W, ${num(d.site.tilt, 0)}° tilt, ${facing(d.site.azimuth)}`], ['Battery', `${kWh(r.bank.totalWh)} ${C.CHEMISTRY[d.chemistry].name}, ${num(r.autonomyDays)} days`], ['Cold string voltage', `${num(r.coldVoc)} V, controller limit ${num(d.controller.maxPVVolts, 0)} V`], c('Panel cable', r.pvCable), c('Controller cable', r.controllerCable), c('Battery cable', r.inverterCable), c('AC cable', r.acCable), ['Pre-charge', `${num(r.precharge.ohms, 2)} Ω, ${num(r.precharge.resistorWatts, 0)} W, ${num(r.precharge.seconds, 2)} s`]])}
<h2>Loads</h2>${rows(d.loads.map(l => [esc(`${l.quantity} × ${l.name}`), `${num(l.watts)} W, ${num(l.hoursPerDay)} h`]))}<div class="page">${C.svg(d)}</div><div class="page"><h2>Checks</h2><ul>${all.map(x => `<li><b>${x.level === 'ok' ? 'OK' : 'CHECK'}: ${esc(x.title)}.</b> ${esc(x.detail)} ${esc(x.reference)}</li>`).join('')}</ul></div><div class="page"><h2>Parts list</h2><table>${C.bom(d, r).map(b => `<tr>${b.map(x => `<td>${esc(x)}</td>`).join('')}</tr>`).join('')}</table></div><div class="page"><h2>Wiring order</h2><ol>${data.schematic.steps.map(s => `<li><b>${esc(s.title)}</b><br>${fill(s.text)}<br>☐ ${fill(s.check)}</li>`).join('')}</ol></div>`;
}

// ---- Drawing: the page is described as HTML and only what changed is touched, so focus, sliders and animations carry on.
function morph(a, b) {
  if (a.nodeType !== b.nodeType || a.nodeName !== b.nodeName) return a.replaceWith(b.cloneNode(true));
  if (a.nodeType !== 1) { if (a.nodeValue !== b.nodeValue) a.nodeValue = b.nodeValue; return; }
  for (const { name } of [...a.attributes]) if (!b.hasAttribute(name) && !(a.nodeName === 'DETAILS' && name === 'open')) a.removeAttribute(name);
  for (const { name, value } of b.attributes) if (a.getAttribute(name) !== value) a.setAttribute(name, value);
  const from = [...a.childNodes], to = [...b.childNodes];
  to.forEach((n, i) => from[i] ? morph(from[i], n) : a.append(n.cloneNode(true))); from.slice(to.length).forEach(n => n.remove());
  if (a.nodeName === 'INPUT') { if (a.type === 'checkbox') a.checked = b.hasAttribute('checked'); else if (a.type !== 'file' && a.value !== b.getAttribute('value') && !(a === document.activeElement && a.type !== 'range')) a.value = b.getAttribute('value'); }
  if (a.nodeName === 'SELECT') a.value = b.value;
}
function draw(host, html) { const t = document.createElement(host.nodeName); t.innerHTML = html; const a = [...host.childNodes], b = [...t.childNodes]; b.forEach((n, i) => a[i] ? morph(a[i], n) : host.append(n.cloneNode(true))); a.slice(b.length).forEach(n => n.remove()); }
const tab = () => TABS.some(t => t[0] === location.hash.slice(1)) ? location.hash.slice(1) : 'studio';
function render() {
  const now = tab(), [left, right] = SCREENS[now]();
  document.title = `${TABS.find(t => t[0] === now)[3]}, HeliosFlow`;
  draw($('nav'), TABS.map(([k, ic, short, long]) => `<a href="#${k}"${k === now ? ' aria-current="page"' : ''} aria-label="${long}">${icon(ic)}<span class="short">${short}</span><span class="long">${long}</span></a>`).join(''));
  if ($('view').dataset.tab !== now + (ui.guide ?? '')) { $('view').dataset.tab = now + (ui.guide ?? ''); $('view').replaceChildren(); }
  draw($('view'), `<div class="grid"><div>${left}</div><div>${right}</div></div>`);
  const dlg = $('dialog');
  if (ui.dialog) { draw(dlg, dialog()); if (!dlg.open) dlg.showModal(); } else if (dlg.open) dlg.close();
  document.body.dataset.wall = ui.wall;
}

// ---- Changes
const problem = t => { $('problem').hidden = !t; $('problem').textContent = t ?? ''; };
let writing;
function changed() {
  report = C.evaluate(design); day = C.simulateDay(design, ui.month); tilts = C.bestTilts(C.climateAt(design.site.latitude, design.site.longitude).horizontal, design.site.latitude);
  row = { id: row.id, name: design.name, updated: Date.now(), json: JSON.stringify(design) };
  clearTimeout(writing); writing = setTimeout(save, 300); render();
}
async function save() { clearTimeout(writing); try { await store.put(row); saved = await store.all(); problem(); } catch { problem('Changes could not be saved in this browser. Export the design file to keep your work.'); } }
async function use(d, id = C.newId()) { await save(); design = d; row = { id }; ui.dialog = null; changed(); await save(); render(); }
function bind(el) {
  const path = el.dataset.k; let v = el.value;
  if (el.type === 'checkbox') v = el.checked;
  else if (el.type === 'number' || el.type === 'range') {
    v = parseFloat(v); if (!Number.isFinite(v)) { el.value = num(get(path) * (+el.dataset.scale || 1), 4); return; }
    v = Math.min(+el.max, Math.max(+el.min, v)); if (el.dataset.int) v = Math.round(v); if (el.type === 'number') el.value = num(v, 4); v = v / (+el.dataset.scale || 1);
  } else if (['systemVolts', 'battery.volts', 'ui.month'].includes(path)) v = +v;
  if (get(path) === v) return;
  if (path === 'site.latitude') C.move(design, v, design.site.longitude);
  else if (path === 'site.longitude') C.move(design, design.site.latitude, v);
  else if (path === 'site.region') C.setRegion(design, C.region(v));
  else {
    set(path, v);
    if (path === 'systemVolts' && (v % design.battery.volts !== 0 || design.battery.volts >= 24)) design.battery.volts = design.chemistry === 'lifepo4' ? v : 12;
    if (path === 'chemistry' && v === 'lifepo4') { if (design.battery.volts < 12) design.battery.volts = 12; if (!design.fitted.includes('bms')) design.fitted.push('bms'); }
  }
  if (path === 'ui.month') day = C.simulateDay(design, v);
  path.startsWith('ui.') ? render() : changed();
}
const fileName = () => design.name.replace(/[^\p{L}\p{N} _-]/gu, '').trim() || 'HeliosFlow';
function download(name, text, type) { const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([text], { type })); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 10000); }
const textOf = id => id === 'heliosflow.yaml' ? C.homeAssistant(design, ui.source, ui.host) : data.bms.find(b => b.id === ui.bms).esphome;
const toggle = (list, x) => list.includes(x) ? list.filter(y => y !== x) : [...list, x];
let timer;
function play(on) { ui.playing = on; clearInterval(timer); if (on) timer = setInterval(() => { if (ui.step < data.schematic.steps.length - 1 && tab() === 'studio' && ui.mode === 'wiring') ui.step++; else play(false); render(); }, 5000); }

const ACTIONS = {
  go: id => { location.hash = id; }, set: id => { const [k, v] = id.split('='); set(k, v); k.startsWith('ui.') ? render() : changed(); },
  part: id => { design.fitted = toggle(design.fitted, id); changed(); }, done: id => { ui.checked = toggle(ui.checked, +id); render(); },
  step: id => { play(false); ui.step = Math.min(data.schematic.steps.length - 1, Math.max(0, ui.step + +id)); render(); }, play: () => { if (!ui.playing && ui.step === data.schematic.steps.length - 1) ui.step = 0; play(!ui.playing); render(); },
  drop: id => { design.loads = design.loads.filter(l => l.id !== id); changed(); }, recommend: () => { C.applyRecommendations(design); changed(); },
  tilt: id => { design.site.tilt = +id; design.site.azimuth = C.bestAzimuth(design.site.latitude); changed(); },
  guide: id => { ui.guide = id || null; render(); scrollTo(0, 0); }, wall: id => { ui.wall = id; try { localStorage.setItem('wall', id); } catch { /* private window */ } render(); },
  locate: () => {
    if (!navigator.geolocation) { ui.locationProblem = 'This browser cannot give a location. Type the coordinates instead.'; return render(); }
    ui.locating = true; ui.locationProblem = null; render();
    navigator.geolocation.getCurrentPosition(p => { ui.locating = false; C.move(design, Math.round(p.coords.latitude * 1e4) / 1e4, Math.round(p.coords.longitude * 1e4) / 1e4); changed(); }, e => { ui.locating = false; ui.locationProblem = e.code === 1 ? 'Location access is off for this page. Allow it in the browser, or type the coordinates.' : 'Your location could not be found. Type the coordinates instead.'; render(); }, { timeout: 15000, maximumAge: 600000 });
  },
  copy: async id => { try { await navigator.clipboard.writeText(textOf(id)); ui.copied = id; render(); setTimeout(() => { ui.copied = null; render(); }, 2000); } catch { problem('The browser did not allow copying. Use Download instead.'); } },
  save: id => id === 'svg' ? download(fileName() + '.svg', C.svg(design), 'image/svg+xml') : id === 'csv' ? download(fileName() + '-parts.csv', C.bomCSV(design), 'text/csv') : id === 'json' ? download(fileName() + '.json', JSON.stringify(design, null, 2), 'application/json') : download(id, textOf(id), 'text/yaml'),
  print: () => { ui.dialog = null; render(); $('report').innerHTML = printout(); print(); },
  dialog: async id => { await save(); ui.deleting = null; ui.dialog = id; render(); }, close: () => { ui.dialog = null; render(); },
  open: async id => { const s = saved.find(x => x.id === id); try { const d = C.parseDesign(s.json); await use(d, id); } catch (e) { problem(e.message); } },
  ask: id => { ui.deleting = id; render(); },
  delete: async id => { clearTimeout(writing); await store.remove(id); saved = await store.all(); if (id === row.id) { const next = saved.map(s => { try { return [C.parseDesign(s.json), s.id]; } catch { return null; } }).find(Boolean); design = next?.[0] ?? C.example(); row = { id: next?.[1] ?? C.newId() }; changed(); await save(); } render(); },
  new: () => use({ ...structuredClone(design), name: 'New design', loads: [] }), duplicate: () => use({ ...structuredClone(design), name: design.name + ' copy' }), example: () => use(C.example()), import: () => $('file').click(),
};
addEventListener('click', e => { if (!report) return; const el = e.target.closest('[data-act]'); if (el && el.nodeName !== 'INPUT' && el.nodeName !== 'SELECT') ACTIONS[el.dataset.act](el.dataset.id); });
addEventListener('keydown', e => { if ((e.key === 'Enter' || e.key === ' ') && e.target.closest?.('g[data-act]')) { e.preventDefault(); ACTIONS.part(e.target.closest('g').dataset.id); } });
addEventListener('input', e => { if (e.target.type === 'range') bind(e.target); });
addEventListener('change', e => {
  const el = e.target;
  if (el.id === 'file') { const x = el.files[0]; el.value = ''; if (x) x.text().then(t => use(C.parseDesign(t))).catch(err => { ui.dialog = null; render(); problem(err.message); }); }
  else if (el.id === 'add') { const i = +el.value; if (el.value !== '') { design.loads.push(i < 0 ? C.load('Appliance', 100, 1) : C.load(...PRESETS[i])); el.value = ''; changed(); } }
  else if (el.dataset.act) ACTIONS[el.dataset.act](el.dataset.id); else if (el.dataset.k) bind(el);
});
addEventListener('hashchange', () => { if (!report) return; ui.guide = null; if (ui.playing) play(false); render(); scrollTo(0, 0); });
addEventListener('pagehide', () => { if (row?.json) store.put(row).catch(() => {}); });
$('dialog').addEventListener('close', () => { ui.dialog = null; });

// ---- Start
try {
  const file = async n => { const r = await fetch('data/' + n); if (!r.ok) throw new Error(n); return r; };
  await Promise.all([...['climate', 'countries'].map(async k => { data[k] = new Uint8Array(await (await file(k + '.bin')).arrayBuffer()); }), ...['regions', 'rules', 'schematic', 'guides', 'bms'].map(async k => { data[k] = await (await file(k + '.json')).json(); })]);
  try { const w = localStorage.getItem('wall'); if (WALLS[w]) ui.wall = w; } catch { /* private window */ }
  try { await store.openStore(); saved = await store.all(); } catch { problem('This browser does not allow saving. Export the design file to keep your work.'); }
  for (const s of saved) { try { design = C.parseDesign(s.json); row = { id: s.id }; break; } catch { /* try the next one */ } }
  design ??= C.example(); row ??= { id: C.newId() }; changed();
  if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost')) navigator.serviceWorker.register('sw.js').catch(() => {});
} catch (e) { console.error(e); $('view').textContent = 'HeliosFlow could not load its files. Connect once to the internet and reload the page.'; }
