// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the shared schematic for the screen: live flow, wiring playback and the safety view.
import { data, label, cableOf, num, xml, partName } from './core.js';
const t = (s, x, y, a, size, cls = '', w = 400) => `<text x="${x}" y="${y}" text-anchor="${a}" font-size="${size}" font-weight="${w}" class="${cls}">${xml(s)}</text>`;
const COLOUR = { positive: 'p', negative: 'n', line: 'l', neutral: 'u', earth: 'e' };

/** Signed power along a cable, in the order of its points. */
function power(w, f) {
  const sign = w.pole === 'negative' || w.pole === 'neutral' ? -1 : 1;
  if (w.circuit === 'pv' || w.circuit === 'controller') return f.pvWatts * sign;
  if (w.circuit === 'ac') return f.loadWatts * sign;
  if (w.circuit === 'battery') return (w.id === 'bat3p' || w.id === 'bat3n' ? f.loadWatts : -f.batteryWatts) * sign;
  return 0;
}
function part(n, d, r, f) {
  const { x, y, w, h } = n, cx = x + w / 2, cy = y + h / 2, box = (cls, rx = 6) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${rx}" class="${cls}"/>`, rect = (a, b, c, e, rx, cls) => `<rect x="${x + a}" y="${y + b}" width="${c}" height="${e}" rx="${rx}" class="${cls}"/>`;
  switch (n.kind) {
    case 'pv': {
      const glow = f ? Math.min(1, f.availableWatts / Math.max(1, r.arrayWatts)) * 0.35 : 0;
      return [0, 1, 2].flatMap(row => [0, 1, 2, 3].map(col => { const p = `M${x + 18 + col * 18 - row * 6} ${y + 4 + row * 21}h16l-5.5 19h-16z`; return `<path d="${p}" fill="url(#pvg)" stroke="#a9d8ee" stroke-width=".8"/><path d="${p}" class="glow" opacity="${num(glow, 2)}"/>`; })).join('');
    }
    case 'breaker': case 'switch': return box('metal') + rect(w / 2 - 7, h / 2 - 12, 14, 24, 2, 'dark') + rect(w / 2 - 5, h / 2 - 10, 10, 10, 1.5, 'fn');
    case 'fuse': return box('glass', 5) + `<path d="M${x + 4} ${cy}h${w - 8}" stroke="#c2572b" stroke-width="2"/>`;
    case 'resistor': return box('ceramic', 5) + ['#7a4a1e', '#111', '#c62828'].map((c, i) => `<rect x="${x + 8 + i * 7}" y="${y}" width="3" height="${h}" fill="${c}"/>`).join('');
    case 'spd': return box('metal') + `<path d="M${cx + 2} ${y + 5}L${cx - 4} ${cy + 1}h7L${cx - 2} ${y + h - 5}" fill="none" stroke="#8c4000" stroke-width="2"/>`;
    case 'mppt': return box('metal amber', 8) + rect(9, 9, w - 18, 28, 3, 'screen') + (f ? t(num(f.pvWatts, 0) + ' W', cx, y + 27, 'middle', 11, 'fok', 600) : `<path d="M${x + 15} ${y + 30}l11-8 10 4 14-12 15 6" fill="none" stroke="#5fe08d" stroke-width="1.6"/>`) + rect(18, 46, 10, 10, 5, 'fn') + rect(w - 28, 46, 10, 10, 5, 'fp');
    case 'battery': {
      const l = (h - 8) * (f ? f.soc : 0.85), lines = [...label('battery', d, r), ...(f ? [num(f.soc * 100, 0) + ' %'] : [])];
      return rect(13, -7, 10, 8, 2, 'fn') + rect(77, -7, 10, 8, 2, 'fp') + box('case') + `<rect x="${x + 4}" y="${num(y + h - 4 - l, 2)}" width="${w - 8}" height="${num(l, 2)}" rx="4" fill="url(#liq)"/>` + t('−', x + 18, y + 15, 'middle', 13, '', 700) + t('+', x + 82, y + 15, 'middle', 13, '', 700) + lines.map((s, i) => t(s, cx, y + 32 + i * 14, 'middle', i === 2 ? 12 : 10, '', i === 1 ? 400 : 600)).join('');
    }
    case 'bms': case 'rcd': return box('metal') + t(label(n.id, d, r)[0], cx, cy + 4, 'middle', 11, 'fdark', 700);
    case 'inverter': return box('metal') + rect(8, 14, w - 16, 36, 4, 'dark') + `<path d="M${x + 13} ${y + 32}q9-20 18 0t18 0" fill="none" stroke="#ffb454" stroke-width="1.8"/>` + t('Inverter', cx, y + 67, 'middle', 9.5, 'fdark', 700);
    case 'loads': return `<path d="M${x} ${y + 20}L${cx} ${y}L${x + w} ${y + 20}h-7v${h - 20}h${14 - w}v${20 - h}z" class="metal"/>` + t(f ? num(f.loadWatts, 0) + ' W' : 'Loads', cx, y + 36, 'middle', 10, 'fdark', 700);
    default: return box('earthbar', 4);
  }
}
/** f: power to animate. step: number of the wiring step to show, or -1 for all. tap: safety parts are buttons. */
export function circuit(d, r, { f = null, step = -1, tap = false } = {}) {
  const s = data.schematic, on = p => !p || d.fitted.includes(p), done = step < 0 ? null : s.steps.slice(0, step).flatMap(x => x.wires), now = step < 0 ? null : s.steps[step];
  const wires = s.wires.map(w => {
    let p = 'M'; for (let i = 0; i < w.points.length; i += 2) p += `${i ? 'L' : ''}${w.points[i]} ${w.points[i + 1]}`;
    const fresh = now?.wires.includes(w.id), hide = !on(w.part) || (now && !fresh && !done.includes(w.id)), width = w.circuit === 'battery' ? 3.2 : w.circuit === 'earth' || w.circuit === 'tap' ? 1.2 : 2.2;
    const watts = f ? power(w, f) : 0, speed = Math.abs(watts) > 1 ? 1 + Math.min(4, Math.floor(5 * Math.abs(watts) / Math.max(500, r.arrayWatts))) : 0;
    return `<path d="${p}" pathLength="1" stroke-width="${width}" class="w ${COLOUR[w.pole]}${hide ? ' hide' : ''}${fresh ? ' fresh' : ''}"/><path d="${p}" stroke-width="${width * 0.9}" class="flow ${speed && !hide ? `s${speed}` : 'hide'}${watts < 0 ? ' rev' : ''}"/>`;
  }).join('');
  let dots = ''; if (!now) for (let i = 0; i < s.dots.length; i += 2) dots += `<circle cx="${s.dots[i]}" cy="${s.dots[i + 1]}" r="2.4" class="ink${on(s.dotParts[i / 2]) ? '' : ' hide'}"/>`;
  const nodes = s.nodes.filter(n => n.part !== 'stringFuses' || r.stringsPerController >= 3).map(n => {
    const fit = on(n.part), { x, y, w, h } = n, cx = x + w / 2, cy = y + h / 2, inside = ['bms', 'rcd', 'battery'].includes(n.kind), names = inside && fit ? [] : label(n.id, d, r);
    let g = names.map((l, i) => t(l, n.lx, n.ly + i * 11, n.anchor, 9.5, fit ? '' : 'falert', 500)).join('');
    if (now?.nodes.includes(n.id)) g += `<rect x="${x - 4}" y="${y - 4}" width="${w + 8}" height="${h + 8}" rx="9" class="halo"/>`;
    g += fit ? part(n, d, r, f) : `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="6" class="gone"/>${inside ? '' : `<path d="M${cx - 4} ${cy - 4}l8 8m0-8l-8 8" class="gone"/>`}`;
    return tap && n.part ? `<g role="button" tabindex="0" data-act="part" data-id="${n.part}" aria-label="${partName(n.part)}: ${fit ? 'fitted' : 'missing'}">${g}<rect x="${Math.min(x, cx - 20)}" y="${Math.min(y, cy - 20)}" width="${Math.max(w, 40)}" height="${Math.max(h, 40)}" class="hit"/></g>` : `<g>${g}</g>`;
  }).join('');
  return `<svg class="circuit" viewBox="0 0 ${s.width} ${s.height}" role="${tap ? 'group' : 'img'}" aria-label="Circuit: ${d.panelCount} panels through an isolator to the charge controller, through a breaker to the ${d.systemVolts} volt battery, then through the main fuse and isolator to the inverter, AC breaker, RCD and loads.">
<defs><linearGradient id="pvg" x2="1" y2="1"><stop stop-color="#6fa9d6"/><stop offset="1" stop-color="#173a68"/></linearGradient><linearGradient id="met" x2="0" y2="1"><stop stop-color="#a9c0cf"/><stop offset="1" stop-color="#4d6a80"/></linearGradient><linearGradient id="liq" x2="1"><stop stop-color="#2a8585"/><stop offset="1" stop-color="#8c7838"/></linearGradient></defs>
<g>${wires}</g><g>${dots}</g><g>${nodes}</g><g>${s.cableLabels.map(l => t(cableOf(l.circuit, r).label, l.x, l.y, l.anchor, 9, 'soft')).join('')}</g></svg>`;
}
