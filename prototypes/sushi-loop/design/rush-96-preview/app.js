// #96 kitchen rush: the approved #93 pier (../pipes-93-preview/app.js) around two real kitchens. Each kitchen is
// kitchen/index.html in a frame that stays loaded, so its line runs and its bar fills while you are on the pier.
// This page owns the clock, the cash and the pipes. Rules: rush.js, pipes.js; tests: tests/rush-96.test.js.
import { sceneTransition } from '../workshop-preview/transition.js';
import GRID_KIT from '../room-grid-88-preview/kit/kit.json';
import SHORE_KIT from '../dock-97-preview/kit/kit.json';
import * as E from './pipes.js';
import { BALANCE as B } from '../pipes-93-preview/balance.js';
import { RUSH } from './balance.js';

const KIT = { pxPerUnit: GRID_KIT.pxPerUnit, pieces: { ...GRID_KIT.pieces, ...SHORE_KIT.pieces } };
const kitFiles = import.meta.glob('../room-grid-88-preview/kit/*.png', { eager: true, query: '?url', import: 'default' });
const kitUrl = name => kitFiles[`../room-grid-88-preview/kit/${name}.png`];
const PX = KIT.pxPerUnit;                       // kit px per grid unit
const COLS = B.cols, ROWS = B.rows, PLOT = 3, STREET = 1;
const UNITS_W = COLS * PLOT + (COLS + 1) * STREET;   // 21
const UNITS_H = ROWS * PLOT + (ROWS + 1) * STREET;   // 17

const SHORE = {
  workshop: { x: 18.5, y: 0, name: 'Workshop', box: [-2.55, -.6, 4.2, 4.0] },
  sub: { x: 14.85, y: 2.75, name: 'Submarine', box: [-1.0, -1.55, 2.0, 1.85] },
};
const keyOf = E.key;
const isShore = key => key in SHORE;
const ART_FILES = import.meta.glob('../dock-97-preview/art/*.png', { eager: true, query: '?url', import: 'default' });
const ART = {
  // the Workshop at the plot scale (its deck is as wide as a plot); the submarine about two units wide
  'workshop-off': { px: 99, root: [287.5, 102.5] }, 'workshop-on': { px: 99, root: [287.5, 102.5] },
  sub: { px: 185, root: [256, 358] },
};
const WS_FX = {
  bulbs: [[189, 146], [220, 150], [251, 147], [275, 141], [327, 147], [354, 147], [380, 142]],
  lanterns: [[144, 326], [430, 326]],
  weld: [307, 207],      // under the hanging hull plate
  anvil: [200, 280],     // the anvil's face
};

const kitchen = { kind: 'kitchen' };
const guest = seats => ({ kind: 'guest', seats });
const BUSY = {
  // seats enough for the kitchens' ordinary pace, too few for a rush
  rooms: { '0,3': kitchen, '2,2': kitchen, '1,2': guest(8), '2,3': guest(5), '3,3': guest(5) },
  pipes: [['0,3', 0, '1,2'], ['2,2', 0, '2,3'], ['2,2', 1, '3,3']],
};
const SCENARIOS = {
  // `energy`: dishes already in each kitchen's bar; `inside`: the kitchen the page opens in
  filling: { energy: { '0,3': RUSH.dishes - 5, '2,2': 12 }, inside: '0,3' },
  ready: { energy: { '0,3': RUSH.dishes, '2,2': 24 } },
  empty: { energy: {}, inside: '0,3' },
};

const $ = (s, el = document) => el.querySelector(s);
const phone = $('#phone'), gridEl = $('#grid-view'), roomEl = $('#room-view');
const reducedQuery = matchMedia('(prefers-reduced-motion: reduce)');
const reduced = () => reducedQuery.matches || $('#reduced').checked;
let S, L, other = {}, selected = null, linking = null, inRoom = null, menuOpen = false, speed = 1;
let lastTap = { key: null, t: 0 }, laying = null, falls = [], told = new Set(), shownCash = 0;

const KIT_ART = import.meta.glob('../ui-kit/{bubbles,currency}/*.png', { eager: true, query: '?url', import: 'default' });
const HEADERS = import.meta.glob('../room-grid-88-preview/assets/ui/*.jpg', { eager: true, query: '?url', import: 'default' });
const SCENES = import.meta.glob('../pipes-93-preview/scenes/*.jpg', { eager: true, query: '?url', import: 'default' });
const glyph = name => `<span class="ui-glyph g-${name}" aria-hidden="true"></span>`;
const img = (src, alt = '') => `<img src="${src}" alt="${alt}">`;
const CASH = KIT_ART['../ui-kit/currency/cash.png'], SALVAGE = KIT_ART['../ui-kit/currency/salvage.png'];
const money = n => Math.round(n).toLocaleString('en-US');

// One icon for any dish, under a silver cover (user, 2026-12-26): several dishes may go through one hatch,
// so pipes and sheets never say which.
const DISH = new Image(); DISH.src = new URL('../pipes-93-preview/covered-dish.svg', import.meta.url).href;
const dishPic = `<img class="dish-pic" src="${DISH.src}" alt="">`;

// ---------------------------------------------------------------- layout
// The phone's safe area: the real inset on a device, else room for a status bar with a camera
// cutout (the review frames draw one). Never less than 44 px, so a punch-hole or notch is cleared.
const safeProbe = Object.assign(document.createElement('div'), { style: 'position:absolute;visibility:hidden;height:env(safe-area-inset-top)' });
document.body.append(safeProbe);
const safeTop = () => Math.max(44, safeProbe.offsetHeight) + 6;
function layout() {
  const W = phone.clientWidth, H = phone.clientHeight;
  const top = safeTop();                           // clear of the status bar and camera cutout
  const hudY = top;
  const k = (W - 16) / UNITS_W;                    // css px per grid unit
  const pierX = 8, pierY = hudY + 52 + 1.4 * k;    // room above the top street for roofs and rail posts
  const pierH = UNITS_H * k;
  return { W, H, k, hudY, pierX, pierY, pierW: UNITS_W * k, pierH, seaY: pierY + pierH };
}
const plotLeft = c => L.pierX + (STREET + c * (PLOT + STREET)) * L.k;
const plotTop = r => L.pierY + (STREET + r * (PLOT + STREET)) * L.k;
const shoreX = key => L.pierX + SHORE[key].x * L.k;
const shoreY = key => L.seaY + SHORE[key].y * L.k;
const shoreBox = key => { const [x, y, w, h] = SHORE[key].box; return { x: shoreX(key) + x * L.k, y: shoreY(key) + y * L.k, w: w * L.k, h: h * L.k }; };
// a shore piece's tap target: its box, grown to at least 48 px each way about the box's centre
const hitRect = key => { const b = shoreBox(key), w = Math.max(48, b.w), h = Math.max(48, b.h); return { x: b.x + b.w / 2 - w / 2, y: b.y + b.h / 2 - h / 2, w, h }; };
const centre = key => {
  if (isShore(key)) { const b = shoreBox(key); return { x: b.x + b.w / 2, y: b.y + b.h / 2 }; }
  const [c, r] = key.split(',').map(Number); return { x: plotLeft(c) + 1.5 * L.k, y: plotTop(r) + 1.5 * L.k };
};

function artImg(name, cx, cy, cls = '') {
  const a = ART[name], s = L.k / a.px;
  return `<img class="sprite art ${cls}" src="${ART_FILES[`../dock-97-preview/art/${name}.png`]}" alt="" style="left:${cx - a.root[0] * s}px;top:${cy - a.root[1] * s}px;width:${512 * s}px;height:${512 * s}px;--k:${L.k}px">`;
}
// the Workshop at work: bulbs and lanterns glow, welding sparks under the plate, a hammer on the anvil
function workshopFx(cx, cy, cls) {
  const a = ART['workshop-on'], s = L.k / a.px, at = ([x, y]) => `left:${cx + (x - a.root[0]) * s}px;top:${cy + (y - a.root[1]) * s}px`;
  let h = `<div class="ws-fx ${cls}" aria-hidden="true">`;
  WS_FX.bulbs.forEach((b, i) => { h += `<i class="glow bulb" style="${at(b)};--d:${i * .09}s;--r:${L.k * .5}px"></i>`; });
  WS_FX.lanterns.forEach((b, i) => { h += `<i class="glow lantern" style="${at(b)};--d:${.65 + i * .1}s;--r:${L.k * 1.1}px"></i>`; });
  h += `<span class="sparks weld" style="${at(WS_FX.weld)}">${'<i></i>'.repeat(7)}</span>`;
  h += `<span class="sparks anvil" style="${at(WS_FX.anvil)}">${'<i></i>'.repeat(5)}</span>`;
  return h + '</div>';
}
function spriteImg(name, cx, cy, cls = '', scale = 1) {
  const piece = KIT.pieces[name], s = L.k / PX * scale;
  const [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  return `<img class="sprite ${cls}" src="${kitUrl(name)}" alt="" style="left:${cx - rx * s}px;top:${cy - ry * s}px;width:${fw * s}px;height:${fh * s}px">`;
}
// roof line above the plot centre, in grid units (kit bounding boxes; the kitchen's excludes its steam)
const ROOF = { guest: 2.3, kitchen: 1.9, dock: 2.1, workshop: 2.0 };

// ---------------------------------------------------------------- pipes
// Every inlet and outlet has its own place along a plot's edge (inlets left, outlets right), and pipes that
// share a street run in lanes, so no two lie on top of each other.
const PIPE_W = .4, LANES = [0, -1, 1];
function portX(key, kind, i) {
  const sh = E.shape(key), n = sh.in + sh.out, at = kind === 'in' ? i : sh.in + i;
  return centre(key).x + (n > 1 ? -1.1 + 2.2 * at / (n - 1) : 0) * L.k;
}
function routePipe(p, taken) {
  const [sc, sr] = E.cr(p.from), [tc, tr] = E.cr(p.to), k = L.k;
  const sx = portX(p.from, 'out', p.outlet), tx = portX(p.to, 'in', p.inlet);
  const streetY = j => L.pierY + (j * (PLOT + STREET) + .5) * k, streetX = i => L.pierX + (i * (PLOT + STREET) + .5) * k;
  const top = r => plotTop(r) + .5 * k, bottom = r => plotTop(r) + (PLOT - .3) * k;
  // the first lane of a street no other pipe uses over this stretch
  const lane = (id, a, b) => {
    const [lo, hi] = a < b ? [a, b] : [b, a], pad = k * .5;
    const n = LANES.findIndex((_, l) => !taken.some(t => t.id === id && t.l === l && t.lo < hi + pad && t.hi > lo - pad)), l = n < 0 ? 0 : n;
    taken.push({ id, l, lo, hi });
    return LANES[l] * .3 * k;
  };
  if (sr === tr) { const y = streetY(sr + 1) + lane('h' + (sr + 1), sx, tx); return [[sx, bottom(sr)], [sx, y], [tx, y], [tx, bottom(tr)]]; }
  const down = tr > sr, j1 = down ? sr + 1 : sr, j2 = down ? tr : tr + 1, sy = down ? bottom(sr) : top(sr), ty = down ? top(tr) : bottom(tr);
  if (j1 === j2) { const y = streetY(j1) + lane('h' + j1, sx, tx); return [[sx, sy], [sx, y], [tx, y], [tx, ty]]; }
  const i = tc > sc ? tc : tc + 1, x = streetX(i) + lane('v' + i, streetY(j1), streetY(j2));
  const y1 = streetY(j1) + lane('h' + j1, sx, x), y2 = streetY(j2) + lane('h' + j2, x, tx);
  return [[sx, sy], [sx, y1], [x, y1], [x, y2], [tx, y2], [tx, ty]];
}
let ROUTES = [];
function routeAll() {
  const taken = [];
  ROUTES = Object.entries(S.rooms).flatMap(([from, r]) => r.outs.flatMap((o, outlet) => o.to ? [{ from, outlet, to: o.to, inlet: o.inlet }] : []));
  for (const p of ROUTES) {
    p.pts = routePipe(p, taken); p.lens = p.pts.slice(1).map((b, i) => Math.hypot(b[0] - p.pts[i][0], b[1] - p.pts[i][1])); p.len = p.lens.reduce((a, b) => a + b, 0);
  }
}
function along(p, f) {
  let d = p.len * f;
  for (let i = 0; i < p.lens.length; i++) { if (d <= p.lens[i] || i === p.lens.length - 1) { const q = p.lens[i] ? Math.min(1, d / p.lens[i]) : 0, [a, b] = [p.pts[i], p.pts[i + 1]]; return [a[0] + (b[0] - a[0]) * q, a[1] + (b[1] - a[1]) * q]; } d -= p.lens[i]; }
}
// a polyline with rounded corners
function pathOf(pts, r = L.k * .3) {
  let d = `M${pts[0].map(v => v.toFixed(1)).join(' ')}`;
  for (let i = 1; i < pts.length; i++) {
    const p = pts[i], n = pts[i + 1], q = pts[i - 1];
    if (!n) { d += ` L${p.map(v => v.toFixed(1)).join(' ')}`; continue; }
    const cut = (a) => { const l = Math.hypot(a[0] - p[0], a[1] - p[1]) || 1, c = Math.min(r, l / 2); return [p[0] + (a[0] - p[0]) / l * c, p[1] + (a[1] - p[1]) / l * c]; };
    const a = cut(q), b = cut(n);
    d += ` L${a.map(v => v.toFixed(1)).join(' ')} Q${p.map(v => v.toFixed(1)).join(' ')} ${b.map(v => v.toFixed(1)).join(' ')}`;
  }
  return d;
}
const isMine = p => selected && (p.from === selected || p.to === selected) && (!linking || (p.from === linking.from && p.outlet === linking.outlet));
function pipesSvg(list, cls) {
  const w = L.k * PIPE_W;
  let s = `<svg class="pipes ${cls}" width="${L.W}" height="${L.H}" aria-hidden="true">`;
  for (const p of list) {
    const d = pathOf(p.pts), dir = isMine(p) ? (p.from === selected ? ' goes' : ' comes') : '', lay = laying && laying.from === p.from && laying.outlet === p.outlet ? ' laying' : '';
    s += `<g class="pipe${dir}${lay}" data-pipe="${p.from}:${p.outlet}"><path class="edge" pathLength="1" d="${d}" stroke-width="${w + 4}"/><path class="glass" pathLength="1" d="${d}" stroke-width="${w}"/><path class="shine" pathLength="1" d="${d}" stroke-width="1.2" transform="translate(${-w * .2} ${-w * .2})"/></g>`;
  }
  return s + '</svg>';
}

// the plates in the pipes, and the plates a full room loses
const platesCv = $('#plates'), dropsCv = $('#drops');
function sizeCanvas() { const d = Math.min(3, devicePixelRatio || 1); for (const c of [platesCv, dropsCv]) { c.width = L.W * d; c.height = L.H * d; c.style.width = L.W + 'px'; c.style.height = L.H + 'px'; c.getContext('2d').setTransform(d, 0, 0, d, 0, 0); } }
function drawPlates() {
  const a = platesCv.getContext('2d'), b = dropsCv.getContext('2d'), size = L.k * .86;
  a.clearRect(0, 0, L.W, L.H); b.clearRect(0, 0, L.W, L.H);
  const by = new Map(ROUTES.map(p => [p.from + ':' + p.outlet, p]));
  for (const pl of S.riding) {
    const p = by.get(pl.from + ':' + pl.outlet); if (!p) continue;
    const [x, y] = along(p, Math.min(1, (S.t - pl.left) / (pl.due - pl.left))), c = isMine(p) ? b : a;
    c.globalAlpha = linking && !isMine(p) ? .35 : 1;
    c.drawImage(DISH, x - size / 2, y - size * .62, size, size);
  }
  a.globalAlpha = 1;
  // a lost plate hops out of the pipe's end, tips over and is gone
  const now = performance.now();
  falls = falls.filter(f => now - f.at < 900);
  for (const f of falls) {
    const q = (now - f.at) / 900, s = L.k * 1.5, x = f.x + f.dir * q * L.k * 1.5, y = f.y - Math.sin(Math.min(1, q * 1.25) * Math.PI) * L.k * 1.7 + q * L.k * 1.1;
    b.save(); b.globalAlpha = q < .7 ? 1 : 1 - (q - .7) / .3; b.translate(x, y); if (!reduced()) b.rotate(f.dir * q * 2.6);
    b.drawImage(DISH, -s / 2, -s / 2, s, s); b.restore();
  }
}
function fall(e) {
  const c = centre(e.at), p = ROUTES.find(r => r.from === e.from && r.outlet === e.outlet), end = p?.pts.at(-1);
  falls.push({ at: performance.now(), x: end ? end[0] : c.x, y: c.y + L.k * 1.1, dir: falls.length % 2 ? -1 : 1 });
}


// ---------------------------------------------------------------- the sea below the pier
// Depth bands, the pier's shadow and foam, caustics in the shallows, kelp below the surface,
// fish shadows, wave crests and glints, and Blender props bobbing on top (islet, buoy, crate, gull). No rowboat (user, 2026-12-13: it read as tappable beside the submarine).
function seaHtml() {
  const W = L.W, top = L.seaY - 4, H = L.H - top, k = L.k;
  const at = (fx, fy) => ({ x: W * fx, y: top + H * fy });
  const rnd = (i, n) => ((Math.sin(i * 12.9898 + n * 78.233) * 43758.5453) % 1 + 1) % 1;   // stable "random"
  let svg = `<defs>
      <radialGradient id="deep" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#0f4f8f" stop-opacity=".55"/><stop offset="1" stop-color="#0f4f8f" stop-opacity="0"/></radialGradient>
      <radialGradient id="shoal" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#5fd0e0" stop-opacity=".45"/><stop offset="1" stop-color="#5fd0e0" stop-opacity="0"/></radialGradient>
      <pattern id="caustic" width="64" height="40" patternUnits="userSpaceOnUse"><path d="M2 20c10-14 20 8 30-4s20 10 30-2M10 38c8-8 18 2 26-6M40 6c6 6 14-2 20 4" fill="none" stroke="#d8fbff" stroke-width="1.4" stroke-linecap="round"/></pattern>
      <linearGradient id="pier-shadow" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#062a4a" stop-opacity=".55"/><stop offset="1" stop-color="#062a4a" stop-opacity="0"/></linearGradient>
      <linearGradient id="caustic-fade" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
      <mask id="caustic-mask"><rect width="100%" height="${H * .5}" fill="url(#caustic-fade)"/></mask></defs>`;
  // depth: lighter shoals near the pier and the islet, darker deep water further out
  svg += `<ellipse cx="${W * .3}" cy="${H * .16}" rx="${W * .5}" ry="${H * .14}" fill="url(#shoal)"/>`;
  svg += `<ellipse cx="${W * .2}" cy="${H * .72}" rx="${W * .2}" ry="${H * .09}" fill="url(#shoal)"/>`;
  // caustics in the shallows, drifting
  svg += `<g mask="url(#caustic-mask)"><rect class="caustic" x="-64" y="0" width="${W + 128}" height="${H * .5}" fill="url(#caustic)"/></g>`;
  // the pier's shadow on the water
  svg += `<rect x="${L.pierX}" y="0" width="${L.pierW}" height="${k * 1.3}" fill="url(#pier-shadow)"/>`;
  // fish: a school, two loners and a big slow shadow
  const school = (cx, cy, n, dur, delay, dir = 1) => {
    let g = `<g class="fish" style="animation-duration:${dur}s;animation-delay:${delay}s;${dir < 0 ? 'animation-direction:reverse;' : ''}">`;
    for (let i = 0; i < n; i++) { const fx = cx + (i % 3) * 13 + rnd(i, cx) * 6, fy = cy + Math.floor(i / 3) * 8 + (i % 2) * 4;
      g += `<g transform="translate(${fx} ${fy})${dir < 0 ? ' scale(-1 1)' : ''}"><ellipse rx="6" ry="2.4"/><path d="M5 0l5-3v6z"/></g>`; }
    return g + '</g>';
  };
  svg += school(0, H * .3, 7, 18, -4) + school(0, H * .58, 1, 13, -9) + school(0, H * .86, 1, 16, -2, -1) + school(0, H * .48, 5, 22, -14, -1);
  svg += `<g class="fish big" style="animation-duration:34s;animation-delay:-20s"><g transform="translate(0 ${H * .7})"><path d="M-22 0c10-12 30-12 40 0-10 12-30 12-40 0z"/><path d="M16 0l14-9v18z"/></g></g>`;
  // wave crests and glints
  for (let i = 0; i < 26; i++) {
    const x = rnd(i, 1) * (W - 50) + 10, y = 22 + rnd(i, 2) * (H - 40), w = 10 + rnd(i, 3) * 10;
    svg += `<path class="wave" style="animation-delay:${-i * .37}s" d="M${x} ${y} q${w / 2} ${-w * .35} ${w} 0 t${w} 0"/>`;
    if (i % 3 === 0) svg += `<path class="wave thin" style="animation-delay:${-i * .5}s" d="M${x + 6} ${y + 6} q${w / 3} ${-w * .25} ${w * .66} 0"/>`;
  }
  for (let i = 0; i < 16; i++) svg += `<circle class="glint" style="animation-delay:${-rnd(i, 4) * 2.6}s" cx="${rnd(i, 5) * W}" cy="${10 + rnd(i, 6) * H * .9}" r="${1.2 + rnd(i, 7) * 1.4}"/>`;
  // foam: a broken line along the pier front and rings round every pile
  svg += `<path class="foam" d="M${L.pierX} ${k * .62} ${Array.from({ length: 22 }, (_, i) => `q${L.pierW / 44} ${i % 2 ? 3 : -3} ${L.pierW / 22} 0`).join(' ')}"/>`;
  for (let i = 0; i <= UNITS_W; i += 3) { const x = L.pierX + Math.min(i, UNITS_W - .3) * k + (i === 0 ? .3 * k : 0);
    svg += `<ellipse class="ring" style="animation-delay:${-i * .2}s" cx="${x}" cy="${k * .55}" rx="${k * .42}" ry="${k * .16}"/>`; }
  // ripples under floating things
  const ripples = (p, rx) => [0, 1].map(n => `<ellipse class="ripple" style="animation-delay:${-n * 1.2}s" cx="${p.x}" cy="${p.y - top}" rx="${rx}" ry="${rx * .38}"/>`).join('');
  const islet = at(.17, .7), buoy = at(.8, .52), crate = at(.58, .82);
  svg += ripples(buoy, k * .6) + ripples(crate, k * .55);
  svg += `<ellipse class="foam-ring" cx="${islet.x}" cy="${islet.y - top}" rx="${k * 1.6}" ry="${k * .7}"/><ellipse class="foam-ring" style="animation-delay:-1.3s" cx="${islet.x}" cy="${islet.y - top}" rx="${k * 1.85}" ry="${k * .82}"/>`;
  // a gull's shadow on the water, under the flying gull
  svg += `<g class="gull-flight" style="animation-duration:19s"><ellipse cx="0" cy="${H * .42}" rx="${k * .55}" ry="${k * .14}" fill="#062a4a" opacity=".22"/></g>`;

  let html = `<div class="sea" style="top:${top}px;height:${H}px"><svg aria-hidden="true">${svg}</svg></div>`;
  // kelp under the surface (faint, tinted by the water)
  for (const [fx, fy, s] of [[.06, .44, 1], [.9, .3, .8], [.42, .95, 1.1], [.95, .9, .9]]) html += spriteImg('kelp', W * fx, top + H * fy, 'underwater', s);
  html += spriteImg('islet', islet.x, islet.y + k * .1, '', 1.5);
  html += spriteImg('buoy', buoy.x, buoy.y, 'bob slow');
  html += spriteImg('crate-float', crate.x, crate.y, 'bob');
  // the flying gull crosses the sky over the sea, its shadow below it
  html += `<div class="gull-flight" style="top:${top + H * .2}px;animation-duration:19s">${spriteImg('gull', 0, 0, 'flap', .9)}</div>`;
  return html;
}

// ---------------------------------------------------------------- render: layers, each rebuilt only when it changes
const shown = {};
function layer(id, html) { if (shown[id] === html) return false; shown[id] = html; $('#l-' + id).innerHTML = html; return true; }
const kindOf = key => S.rooms[key]?.kind ?? null;
const spriteFor = key => kindOf(key) ?? other[key] ?? 'lot-locked';
const NAMES = { guest: 'Guest room', kitchen: 'Kitchen', empty: 'Empty plot' };
const plotLabel = key => { const [c, r] = E.cr(key); return `${NAMES[spriteFor(key)] ?? 'Closed plot'}, row ${r + 1}, column ${c + 1}`; };
const target = key => linking && E.canLink(S, linking.from, linking.outlet, key);

function backHtml() {
  const k = L.k;
  let h = `<div class="far-shore" style="height:${L.pierY}px"></div>` + seaHtml();
  h += `<div class="pier" style="left:${L.pierX}px;top:${L.pierY}px;width:${L.pierW}px;height:${L.pierH}px"><div class="deck" style="background-size:${k}px ${k}px"></div><div class="fascia" style="top:${L.pierH}px;height:${k * .32}px"></div></div>`;
  for (let i = 0; i <= UNITS_W; i += 3) h += spriteImg('pile', L.pierX + Math.min(i, UNITS_W - .3) * k + (i === 0 ? .3 * k : 0), L.seaY + .15 * k);
  const railY = L.pierY + .25 * k;
  h += `<div class="pier"><div class="rope" style="left:${L.pierX + .3 * k}px;top:${railY - .5 * k}px;width:${L.pierW - .6 * k}px"></div></div>`;
  for (let i = 0; i <= UNITS_W; i += 3) h += spriteImg('rail-post', L.pierX + Math.max(.3, Math.min(i, UNITS_W - .3)) * k, railY);
  return h;
}
function plotsHtml() {
  const k = L.k; let h = '';
  const ring = (key, cls) => { const [c, r] = E.cr(key); return `<div class="select-ring ${cls}" style="left:${plotLeft(c) - 3}px;top:${plotTop(r) - 3}px;width:${PLOT * k + 6}px;height:${PLOT * k + 6}px"></div>`; };
  const lampAt = (i, j) => { const x = L.pierX + (i * (PLOT + STREET) + .5) * k, y = L.pierY + (j * (PLOT + STREET) + .5) * k; return `<div class="lamp-glow" style="left:${x - k}px;top:${y - 2.1 * k}px;width:${2 * k}px;height:${2 * k}px"></div>` + spriteImg('lamp', x, y); };
  for (let r = 0; r < ROWS; r++) {
    for (let c = 0; c < COLS; c++) {
      const key = keyOf(c, r), { x, y } = centre(key), t = target(key);
      if (key === selected) h += ring(key, linking ? 'from' : '');
      if (t?.ok) h += ring(key, 'can');
      if (rushing(key)) h += heatHtml(x, y);
      const lit = !linking || key === selected || t.ok || t.reason === 'current';
      h += spriteImg(spriteFor(key), x, y, `plot-sprite${lit ? '' : ' dim'}`);
    }
    for (const i of [0, 2, 3, 5]) if ((i + r) % 2 === 0 || i === 0 || i === 5) h += lampAt(i, r + 1);
  }
  return h + spriteImg('life-ring', L.pierX + 7.5 * k, L.seaY - .1 * k) + spriteImg('life-ring', L.pierX + 19.5 * k, L.seaY - .1 * k);
}
function shoreHtml() {
  const wx = shoreX('workshop'), wy = shoreY('workshop');
  return `<div class="sub-water afloat" style="left:${shoreX('sub')}px;top:${shoreY('sub')}px;--k:${L.k}px"><i></i><i></i><i></i></div>` + artImg('sub', shoreX('sub'), shoreY('sub'), 'sub afloat') + artImg('workshop-on', wx, wy, 'workshop lit') + workshopFx(wx, wy, 'open');
}
// link mode: every guest room says what a pipe there costs, or why not
function linkHtml() {
  const mine = ROUTES.filter(isMine);
  let h = mine.length ? pipesSvg(mine, 'over') : '';
  if (!linking) return h;
  for (const key of Object.keys(S.rooms)) {
    const t = target(key), { x, y } = centre(key); let tag = '';
    if (t.ok) tag = `<span class="price-tag can">${t.cost ? img(CASH) + money(t.cost) : 'Free'}</span>`;
    else if (t.reason === 'cash') tag = `<span class="price-tag short">${img(CASH)}${money(t.cost)}</span>`;
    else if (t.reason === 'full') tag = '<span class="price-tag">Full</span>';
    else if (t.reason === 'current') tag = '<span class="price-tag now">Now</span>';
    if (tag) h += `<div class="tag-at" style="left:${x}px;top:${y + .95 * L.k}px">${tag}</div>`;
  }
  return h;
}
function linkLabel(key) {
  const t = target(key);
  if (t.ok) return `, pipe here ${t.cost ? 'for ' + t.cost : 'free'}`;
  return { cash: `, ${t.cost}, not enough cash`, full: ', no free inlet', current: ', piped here now' }[t.reason] ?? '';
}
const HEIGHTS = { guest: 2.3, kitchen: 2.9 };
function hitsHtml() {
  let h = '';
  for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) {
    const key = keyOf(c, r), lift = (HEIGHTS[kindOf(key)] ?? 1) * .7 * L.k;
    h += `<button class="plot-hit" data-plot="${key}" aria-label="${plotLabel(key)}${linking ? linkLabel(key) : ''}" aria-pressed="${selected === key}" style="left:${plotLeft(c)}px;top:${plotTop(r) - lift}px;width:${PLOT * L.k}px;height:${PLOT * L.k + lift}px"></button>`;
  }
  return h;
}
// ---------------------------------------------------------------- the kitchens and their rush
const FLAME = KIT_ART['../ui-kit/bubbles/flame.png'];
const K = {};                                    // plot -> the kitchen running in its frame
const isReady = key => !!K[key]?.ready(), rushing = key => !!K[key]?.running();
const rushState = key => rushing(key) ? 'on' : isReady(key) ? 'ready' : 'fill';
const heatHtml = (x, y) => `<div class="plot-heat" aria-hidden="true" style="left:${x}px;top:${y - L.k * .6}px;--k:${L.k}px">${'<i></i>'.repeat(6)}</div>`;
// in a kitchen's sheet: the same bar as inside, only to look at
const energyHtml = key => { const s = rushState(key); return `<div class="energy ${s}" role="img" aria-label="${{ on: 'Rush on', ready: 'Rush ready inside', fill: 'Rush charging' }[s]}">${img(FLAME)}<span>${{ on: 'Rush!', ready: 'Rush ready', fill: '' }[s]}</span><div class="ui-bar heat"><i id="energy"></i></div></div>`; };
const unpiped = key => kindOf(key) === 'kitchen' && !S.rooms[key].outs.some(o => o.to);
function bubblesHtml() {
  if (linking) return '';
  let h = '';
  for (const key of Object.keys(S.rooms)) {
    const { x, y } = centre(key), [c, r] = E.cr(key), under = S.rooms[keyOf(c, r - 1)] ? 26 : 0;   // sits lower under another room, clear of its middle
    const top = y - ROOF[kindOf(key)] * L.k - 47 + under, at = `left:${x - 22}px;top:${top}px`;
    if (kindOf(key) === 'kitchen' && !unpiped(key) && isReady(key)) h += `<button class="bubble ui-bubble hot" data-bubble="rush" data-plot="${key}" aria-label="Rush ready: go in" style="${at}"><span class="face">${img(FLAME)}</span></button>`;
    else if (E.dropping(S, key)) h += `<button class="bubble ui-bubble alert" data-bubble="drops" data-plot="${key}" aria-label="Plates dropped" style="${at}"><span class="face">${img(KIT_ART['../ui-kit/bubbles/warning.png'])}</span></button>`;
    else if (unpiped(key)) h += `<button class="bubble ui-bubble" data-bubble="pipe" data-plot="${key}" aria-label="No pipe yet: add one" style="${at}"><span class="face"><i class="plus"></i></span></button>`;
  }
  return h;
}
function hudHtml() {
  return `<div class="hud" style="top:${L.hudY}px">
    <div class="ui-hud cash" role="status">${img(CASH)}<span id="cash"></span></div><div class="ui-hud">${img(SALVAGE)}<span>86</span></div><span class="spacer"></span>
    <button class="ui-hud icon" data-hud="menu" aria-label="Menu">${glyph('menu')}</button></div>`
    + (innerWidth > 500 ? '<div class="status-bar" aria-hidden="true"><b>9:41</b><i class="camera"></i><span>▮▮▮ ▭</span></div>' : '');
}
const masteryPct = () => S.mastery % B.masteryStep / B.masteryStep * 100;
const menuHtml = () => !menuOpen ? '' : `<div class="shield menu-shield" data-act="menu-close"></div>
  <div class="menu ui-panel" id="menu" role="dialog" aria-label="Menu" style="--hud-top:${L.hudY}px"><div class="menu-head"><b>Menu</b><button class="ui-close" data-act="menu-close" aria-label="Close menu">✕</button></div>
  <div class="ui-catalog"><h3>Goals</h3><div class="menu-goal"><div class="row"><span>${glyph('knife')}Mastery</span></div><div class="ui-bar mas" role="img" aria-label="Mastery"><i id="mastery"></i></div>
  <p>Every dish a kitchen sends down a pipe raises it.</p></div></div></div>`;

// ---------------------------------------------------------------- sheet
function locator(from, to) {
  let s = '<span class="locator" aria-hidden="true">';
  for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) { const k = keyOf(c, r); s += `<i class="${k === from ? 'me' : k === to ? 'to' : ''}"></i>`; }
  return s + '</span>';
}
const btn = (cls, inner, act, more = '') => `<button class="ui-btn ${cls}" data-act="${act}" ${more}>${inner}</button>`;
function sheetHtml() {
  if (!selected) return '';
  const wrap = inner => `<div class="sheet ui-sheet" id="sheet" role="dialog" aria-label="${linking ? 'Choose a room' : plotLabel(selected)}"><span class="ui-grab"></span><div class="ui-catalog">${inner}</div></div>`;
  const r = S.rooms[selected];
  if (linking) {
    const any = Object.keys(S.rooms).some(k => target(k).ok);
    return wrap(`<div class="link-head"><span class="ui-port out"></span>${dishPic}<p>${any ? 'Tap a green room' : 'No room can take this pipe'}</p></div>
      <div class="row">${btn('secondary', 'Cancel', 'cancel')}${r.outs[linking.outlet].to ? btn('link', `${glyph('trash')}Remove pipe`, 'unlink') : ''}</div>`);
  }
  if (!r) return wrap(`<div class="head"><div class="ui-chips"><span class="ui-chip"><span class="ui-port in"></span>${E.shape(selected).in} in</span><span class="ui-chip"><span class="ui-port out"></span>${E.shape(selected).out} out</span></div></div>`);
  const ins = r.kind === 'guest' ? E.inbound(S, selected) : [], lost = E.dropping(S, selected);
  const inCells = ins.map(p => `<div class="pipe-row in${lost && r.dropFrom === p.inlet ? ' lost' : ''}" aria-label="Inlet ${p.inlet + 1}, from ${plotLabel(p.from)}"><span class="ui-port in"></span>${dishPic}${lost && r.dropFrom === p.inlet ? glyph('warning') : ''}${locator(selected, p.from)}</div>`).join('')
    || (r.kind === 'guest' ? `<div class="pipe-row in market">${dishPic}Market nigiri</div>` : '');
  const outRows = r.outs.map((o, i) => {
    const more = `data-outlet="${i}"`;
    return `<div class="pipe-row out${o.to ? '' : ' empty'}"><span class="ui-port out"></span><span>Out ${i + 1}</span>${dishPic}${o.to ? locator(selected, o.to) + btn('link', 'Change', 'link', `${more} aria-label="Change where outlet ${i + 1} goes, now ${plotLabel(o.to)}"`) : `<span class="grow"></span>${btn('link', '+ Pipe', 'link', `${more} aria-label="Add a pipe from outlet ${i + 1}"`)}`}</div>`;
  }).join('');
  const chips = r.kind === 'guest'
    ? `<span class="ui-chip">${img(CASH)}<span id="rate"></span>/min</span><span class="ui-chip">${glyph('stool')}${r.seats.length}</span>${lost ? `<span class="ui-chip short">${glyph('warning')}Dropping plates</span>` : ''}`
    : `<span class="ui-chip">${glyph('dish')}<span id="pace"></span>/min</span>${energyHtml(selected)}`;
  return wrap(`<div class="head"><div class="thumb pic" aria-hidden="true">${img(HEADERS[`../room-grid-88-preview/assets/ui/header-${r.kind}.jpg`])}</div><div class="ui-chips">${chips}</div></div>
    ${inCells ? `<div class="in-grid">${inCells}</div>` : ''}<div class="out-rows">${outRows}</div><div class="row">${btn('primary', 'Enter', 'enter')}</div>`);
}

let pressing = false, stale = false, sheetFor = null;
function render() {
  if (pressing) { stale = true; return; }          // never pull a button out from under a finger
  stale = false; routeAll();
  gridEl.classList.toggle('linking', !!linking);
  layer('pipes', pipesSvg(ROUTES.filter(p => !isMine(p)), ''));
  layer('plots', plotsHtml()); layer('link', linkHtml()); layer('hits', hitsHtml()); layer('bubbles', bubblesHtml()); layer('hud', hudHtml()); layer('menu', menuHtml());
  if (layer('sheet', sheetHtml()) && sheetFor !== selected) $('#sheet')?.classList.add('enter');
  sheetFor = selected; setPipes(); live();
}
function live() {
  const put = (id, v) => { const e = $('#' + id); if (e && e.textContent !== v) e.textContent = v; };
  put('cash', money(shownCash));
  if (S.rooms[selected]?.kind === 'guest') put('rate', String(E.perMinute(S, selected)));
  if (K[selected]) { put('pace', String(E.dishesAMinute(S, selected))); const e = $('#energy'); if (e) e.style.width = K[selected].level() * 100 + '%'; }
  const m = $('#mastery'); if (m) m.style.width = masteryPct() + '%';
  put('stats', `Dishes ${S.sent} · Dropped ${S.dropped}`);
  roomLive();
}
function build() { L = layout(); layer('back', backHtml()); layer('shore', shoreHtml()); sizeCanvas(); render(); }

// ---------------------------------------------------------------- feedback
let tipTimer = 0;
function tip(text, at, { warn = false, below = false } = {}) {
  const box = $('#l-tips'); clearTimeout(tipTimer); box.innerHTML = '';
  const el = document.createElement('div'); el.className = 'callout ui-tip' + (warn ? ' warn' : '') + (below ? ' below' : ''); el.textContent = text; box.append(el);
  const half = el.offsetWidth / 2, x = Math.max(half + 8, Math.min(L.W - half - 8, at.x));
  el.style.left = x + 'px'; el.style.top = (below ? at.y + 12 : at.y - 48) + 'px'; el.style.setProperty('--caret', Math.max(-half + 18, Math.min(half - 18, at.x - x)) + 'px');
  tipTimer = setTimeout(() => { box.innerHTML = ''; }, 3000);
}
const once = (id, ...args) => { if (!told.has(id)) { told.add(id); tip(...args); } };
const above = key => { const c = centre(key); return { x: c.x, y: c.y - L.k * 2 }; };

// ---------------------------------------------------------------- link mode
function startLink(from, outlet) { selected = from; linking = { from, outlet }; render(); }
function stopLink() { const o = linking?.outlet; linking = null; render(); if (o != null) $(`[data-act=link][data-outlet="${o}"]`)?.focus({ focusVisible: false }); }
function chooseRoom(key) {
  const { from, outlet } = linking;
  if (key === from) return tip('Pick another room', above(key));
  const r = E.link(S, from, outlet, key);
  if (!r.ok) return r.reason === 'current' ? stopLink() : tip({ full: 'No free inlet', cash: 'Not enough cash', not_guest_room: 'Pipes run into guest rooms' }[r.reason], above(key), { warn: true });
  laying = { from, outlet }; stopLink();
  setTimeout(() => { laying = null; render(); }, 750);
}

// ---------------------------------------------------------------- rooms: pictures of the real previews with live outlets
// Where each outlet's tag stands on the 390 x 844 picture: [x, y, side it hangs from]
const ROOM_ART = {
  'guest-2-1': [[36, 297, 'left']],
};
const sceneOf = () => 'guest-2-1';
function roomTags() {
  const key = inRoom, k = Math.max(L.W / 390, L.H / 844), dx = (L.W - 390 * k) / 2;
  return ROOM_ART[sceneOf(key)].map(([x, y, side], i) => {
    const to = S.rooms[key].outs[i]?.to;
    return `<button class="ui-btn secondary outlet-tag ${side}" data-outlet="${i}" aria-label="Outlet ${i + 1}: ${to ? 'goes to ' + plotLabel(to) + ', change' : 'add a pipe'}" style="left:${dx + x * k}px;top:${y * k}px"><span class="ui-port out"></span>${to ? locator(key, to) + glyph('edit') : '+ Pipe'}</button>`;
  }).join('');
}
function roomLive() { const e = inRoom && $('#room-cash'); if (e) e.textContent = money(shownCash); }
let linkAfter = null;
async function enter(key) {
  if (inRoom || !S.rooms[key]) return;
  if (K[key]) return enterKitchen(key);
  history.pushState({ room: key }, '');
  await sceneTransition(phone, { from: above(key), reduced: reduced(), loaderIcon: SALVAGE, swap: () => {
    inRoom = key; selected = key;
    roomEl.innerHTML = `<img class="room-shot" src="${SCENES[`../pipes-93-preview/scenes/${sceneOf(key)}.jpg`]}" alt="${NAMES[kindOf(key)]} (picture)"><div class="hud" style="top:${L.hudY}px"><button class="ui-hud" data-back aria-label="Back to the pier">${glyph('back')}Pier</button><div class="ui-hud cash">${img(CASH)}<span id="room-cash"></span></div></div>` + roomTags();
    roomEl.hidden = false; gridEl.hidden = true; roomLive();
  } });
  $('[data-back]', roomEl)?.focus({ focusVisible: false });
}
function showKitchen(key) {
  inRoom = selected = key; gridEl.hidden = true;
  K[key].frame.classList.add('open'); K[key].show(true);
}
async function enterKitchen(key) {
  history.pushState({ room: key }, '');
  await sceneTransition(phone, { from: above(key), reduced: reduced(), loaderIcon: SALVAGE, swap: () => showKitchen(key) });
  K[key].frame.focus();
}
async function leave() {
  if (!inRoom) return;
  const key = inRoom;
  await sceneTransition(phone, { reduced: reduced(), loaderIcon: SALVAGE, to: () => above(key), swap: () => {
    if (K[key]) { K[key].show(false); K[key].frame.classList.remove('open'); }
    inRoom = null; roomEl.hidden = true; roomEl.innerHTML = ''; gridEl.hidden = false;
    if (linkAfter != null) { startLink(key, linkAfter); linkAfter = null; } else render();
  } });
}
addEventListener('popstate', () => leave());
roomEl.addEventListener('click', e => {
  const t = e.target.closest('button'); if (!t) return;
  if (t.dataset.outlet) linkAfter = +t.dataset.outlet;
  history.back();
});

// ---------------------------------------------------------------- input
let down = null;
phone.addEventListener('pointerdown', e => { pressing = !!e.target.closest('button'); down = e.target.closest('button, .sheet, .hud, .menu, .shield') || inRoom ? null : { x: e.clientX, y: e.clientY }; });
const release = () => { if (pressing) setTimeout(() => { pressing = false; if (stale) render(); }, 0); };
addEventListener('pointerup', e => {
  if (down && Math.hypot(e.clientX - down.x, e.clientY - down.y) < 10) { if (linking) stopLink(); else if (selected) { selected = null; render(); } }
  down = null; release();
});
addEventListener('pointercancel', () => { down = null; release(); });
gridEl.addEventListener('click', e => {
  pressing = false;
  const close = e.target.closest('[data-act=menu-close]'), t = e.target.closest('button');
  if (close) { menuOpen = false; render(); return $('[data-hud=menu]').focus({ focusVisible: false }); }
  if (!t) return;
  if (t.dataset.hud) { menuOpen = true; render(); return $('#menu .ui-close').focus({ focusVisible: false }); }
  const key = t.dataset.plot;
  if (t.dataset.bubble === 'pipe') return startLink(key, 0);
  if (t.dataset.bubble === 'rush') return enter(key);     // a rush starts only inside
  if (t.dataset.bubble === 'drops') { selected = key; render(); return tip('Full: plates lost', above(key), { warn: true }); }
  if (key) {
    if (linking) { chooseRoom(key); return; }
    const now = performance.now(), double = lastTap.key === key && now - lastTap.t < 400; lastTap = { key, t: now };
    if (double && S.rooms[key]) return enter(key);
    if (selected !== key) { selected = key; render(); }
    return $(`.plot-hit[data-plot="${key}"]`).focus({ focusVisible: false });
  }
  switch (t.dataset.act) {
    case 'link': return startLink(selected, +t.dataset.outlet);
    case 'cancel': return stopLink();
    case 'unlink': E.unlink(S, linking.from, linking.outlet); return stopLink();
    case 'enter': return enter(selected);
  }
});
addEventListener('keydown', e => {
  if (e.target.closest?.('.review-bar')) return;
  if (e.key === 'Escape') { if (inRoom) history.back(); else if (menuOpen) { menuOpen = false; render(); } else if (linking) stopLink(); else { selected = null; render(); } return; }
  if (inRoom || menuOpen || !e.key.startsWith('Arrow')) return;
  const [c, r] = E.cr(document.activeElement?.dataset?.plot ?? selected ?? '2,3'), d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
  const n = keyOf(Math.max(0, Math.min(COLS - 1, c + d[0])), Math.max(0, Math.min(ROWS - 1, r + d[1])));
  e.preventDefault(); if (!linking) { selected = n; render(); } $(`.plot-hit[data-plot="${n}"]`).focus();
});

// ---------------------------------------------------------------- time
let last = 0, signature = '';
const STEP = 0.05;
let owed = 0;
function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.min(.2, (now - last) / 1000 || 0); last = now;
  owed += dt * speed; while (owed >= STEP) { syncCash(); for (const k of Object.values(K)) k.advance(STEP); E.step(S, STEP); syncCash(); owed -= STEP; }
  shownCash += (S.cash - shownCash) * Math.min(1, dt * 8); if (Math.abs(S.cash - shownCash) < .6) shownCash = S.cash;
  for (const ev of S.events.splice(0)) {
    if (inRoom) continue;
    if (ev.type === 'drop') { fall(ev); if (!linking && !menuOpen && !selected) once('drop', 'Full: plates lost', above(ev.at), { warn: true }); }
  }
  // what the layers show changes only with these
  const sig = Object.entries(S.rooms).map(([k, r]) => [E.dropping(S, k), r.dropFrom, K[k] && rushState(k)]).join('|') + (linking ? Object.keys(S.rooms).map(k => target(k).ok) : '');
  if (sig !== signature) { signature = sig; if (!inRoom) render(); }
  live(); if (!inRoom) drawPlates();
}

// ---------------------------------------------------------------- the frames
// The kitchens spend and the guest rooms earn from one purse: each kitchen's copy is squared with it every step.
function syncCash() {
  for (const k of Object.values(K)) { const st = k.state(); if (k.purse != null) S.cash += st.cash - k.purse; }
  for (const k of Object.values(K)) { const st = k.state(), was = st.cash; st.cash = k.purse = S.cash; if (was !== S.cash && k === K[inRoom]) k.roll(); }
}
const tagHtml = (key, i) => { const to = S.rooms[key].outs[i].to; return to ? locator(key, to) + glyph('edit') : '+ Pipe'; };
function setPipes() { for (const [key, k] of Object.entries(K)) { const outs = S.rooms[key].outs; k.setPiped(outs.map(o => !!o.to)); k.tags(outs.map((_, i) => tagHtml(key, i))); } }
// What a kitchen asks of the pier.
window.rushHost = {
  deliver: (key, outlet, plate) => E.send(S, key, outlet, plate),
  leave: () => history.back(),
  link: outlet => { linkAfter = outlet; history.back(); },
};
function loadKitchen(key, energy) {
  const frame = document.createElement('iframe'), sh = E.shape(key);
  frame.className = 'kitchen-frame'; frame.title = `Kitchen, ${plotLabel(key)}`; frame.dataset.kitchen = key;
  frame.src = `kitchen/index.html?${new URLSearchParams({ key, plot: `${sh.in}/${sh.out}`, energy })}`;
  $('#kitchens').append(frame);
  return new Promise(done => frame.addEventListener('load', () => { const k = frame.contentWindow.kitchen; k.frame = frame; done([key, k]); }, { once: true }));
}

// ---------------------------------------------------------------- review controls
function sizePhone() {
  const small = innerWidth <= 500, bar = $('.review-bar').offsetHeight, [w, h] = small ? [innerWidth, innerHeight - bar] : $('#size').value.split('x').map(Number);
  phone.style.width = w + 'px'; phone.style.height = h + 'px'; build();
}
const params = new URLSearchParams(location.search);
for (const [id, name] of [['scenario', 'state'], ['size', 'size']]) if (params.get(name)) $('#' + id).value = params.get(name);
$('#scenario').addEventListener('change', e => { params.set('state', e.target.value); params.set('size', $('#size').value); location.href = '?' + params; });
$('#rich').addEventListener('click', () => { S.cash += 1000; render(); });
$('#fill').addEventListener('click', () => { (K[inRoom] ?? K[selected] ?? K['0,3']).fill(); });
$('#fast').addEventListener('click', e => { speed = speed === 1 ? 3 : 1; e.currentTarget.setAttribute('aria-pressed', String(speed === 3)); });
$('#size').addEventListener('change', sizePhone);
const setCalm = () => { document.body.classList.toggle('reduced', reduced()); for (const k of Object.values(K)) k.calm(reduced()); };
$('#reduced').addEventListener('change', setCalm);
for (const [id, name] of [['by', 'speed'], ['long', 'seconds'], ['need', 'dishes']]) {
  $('#' + id).value = RUSH[name];
  $('#' + id).addEventListener('change', e => { for (const r of [RUSH, ...Object.values(K).map(k => k.RUSH)]) r[name] = +e.target.value; for (const k of Object.values(K)) k.rush().energy = Math.min(k.rush().energy, RUSH.dishes); });
}
addEventListener('resize', () => { if (innerWidth <= 500) sizePhone(); });

const scenario = SCENARIOS[$('#scenario').value] ?? SCENARIOS.filling;
other = { '3,2': 'empty', '2,1': 'lot-trash-3' }; told.add('mastery');
S = E.create({ cash: 1240, ...BUSY }); shownCash = S.cash;
await Promise.all([DISH.decode(), ...['0,3', '2,2'].map(key => loadKitchen(key, scenario.energy[key] ?? 0))]).then(([, ...ks]) => Object.assign(K, Object.fromEntries(ks)));
setPipes(); setCalm();
// a minute of ordinary service, so the pipes and seats are busy; the bars start where the scenario says
for (let i = 0; i < 1200; i++) { for (const k of Object.values(K)) k.advance(STEP); E.step(S, STEP); }
for (const [key, k] of Object.entries(K)) k.rush().energy = Math.min(RUSH.dishes, scenario.energy[key] ?? 0);
S.cash = shownCash = 1240; S.events = []; S.dropped = 0; for (const r of Object.values(S.rooms)) if (r.kind === 'guest') r.dropAt = null;
for (const k of Object.values(K)) { k.purse = S.cash; k.state().cash = S.cash; k.roll(); }
sizePhone();
if (scenario.inside) { history.pushState({ room: scenario.inside }, ''); showKitchen(scenario.inside); }
window.rush = { state: () => S, E, K, inside: () => inRoom, speed: v => { speed = v; } };
requestAnimationFrame(frame);
