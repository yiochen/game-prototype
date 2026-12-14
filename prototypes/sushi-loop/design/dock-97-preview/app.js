// #97 the Workshop on the shore: the #88 grid home with the dock gone from the plot grid. An
// open-air Workshop stands in the sea under the rightmost column, stairs down to the submarine
// floating beside it (ImageGen art in art/, from the Blender block-out blender/shore_kit.py).
// One unlock opens both: the lights come on and the submarine surfaces. All 20 plots are
// buildable. The quick trip (grid) and the dive (iris) share one submarine charge.
// Rules here are a stand-in: the game's are scripts/grid/grid.gd and the expedition book.
import { sceneTransition } from '../workshop-preview/transition.js';

import GRID_KIT from '../room-grid-88-preview/kit/kit.json';
import SHORE_KIT from './kit/kit.json';
const KIT = { pxPerUnit: GRID_KIT.pxPerUnit, pieces: { ...GRID_KIT.pieces, ...SHORE_KIT.pieces } };
const kitFiles = { ...import.meta.glob('../room-grid-88-preview/kit/*.png', { eager: true, query: '?url', import: 'default' }),
  ...import.meta.glob('./kit/*.png', { eager: true, query: '?url', import: 'default' }) };
const kitUrl = name => kitFiles[`./kit/${name}.png`] ?? kitFiles[`../room-grid-88-preview/kit/${name}.png`];
const WS = import.meta.glob('../workshop-preview/assets/{dive,workshop-room}.webp', { eager: true, query: '?url', import: 'default' });
const DIVE_SHOT = WS['../workshop-preview/assets/dive.webp'], WORKSHOP_SHOT = WS['../workshop-preview/assets/workshop-room.webp'];
const PX = KIT.pxPerUnit;                       // kit px per grid unit
const COLS = 5, ROWS = 4, PLOT = 3, STREET = 1;
const UNITS_W = COLS * PLOT + (COLS + 1) * STREET;   // 21
const UNITS_H = ROWS * PLOT + (ROWS + 1) * STREET;   // 17
// content/grid.json: [inlets, outlets] by row then column; open prices; variety gate
const SHAPES = [[[2,1],[3,1],[1,2],[4,1],[2,2]],[[3,2],[1,1],[3,3],[2,1],[3,1]],[[2,2],[4,1],[3,2],[1,2],[2,1]],[[3,1],[2,1],[2,1],[2,1],[4,2]]];
const OPEN_PRICES = [120, 220, 380, 600, 900, 1300];
const VARIETY = [0, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7];
const BUILD = { guest: 150, kitchen: 250 };
const PIPE_PER_PLOT = 60;
// The shore: the Workshop and the submarine, in the sea in front of the pier, off the plot grid.
// x is the piece's centre in grid units from the pier's left edge; w its width; h how far it reaches out.
// x: the piece's root in grid units from the pier's left edge (the Workshop under column 5's
// centre, its back edge on the pier front); y: below the pier front; box: its tap area in units.
const SHORE = {
  workshop: { x: 18.5, y: 0, name: 'Workshop', box: [-2.55, -.6, 4.2, 4.0] },
  sub: { x: 14.85, y: 2.75, name: 'Submarine', box: [-1.0, -1.55, 2.0, 1.85] },
};
const isShore = key => key in SHORE;
// ImageGen art (512 px): px per grid unit and the root (Workshop: middle of the deck's back edge;
// submarine: its waterline centre). Feature points are in art px, for the working animation.
const ART_FILES = import.meta.glob('./art/*.png', { eager: true, query: '?url', import: 'default' });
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
const UNLOCK_PRICE = 100;
// One submarine charge, shared by the quick trip and the dive. Preview recharge time (seconds).
const CHARGE_SECONDS = 20;
const TRIP_SALVAGE = 12, DIVE = { cash: 180, salvage: 34 };

const SCENARIOS = {
  mid: () => ({
    cash: 12400, salvage: 86, variety: 3, opened: 4, claims: 2, rep: .52, mastery: .64, charge: 0, upgrades: 2, workshop: 'open',
    plots: {
      '2,3': { state: 'room', kind: 'guest', notes: 24, piles: 4, rate: 18 },
      '1,3': { state: 'room', kind: 'kitchen', rush: true, rate: 12 },
      '1,2': { state: 'room', kind: 'guest', drops: true, rate: 9, piles: 1, notes: 0 },
      '2,2': { state: 'room', kind: 'kitchen', rate: 10 },
      '3,2': { state: 'empty' },
      '2,1': { state: 'trash', pieces: [35, 40, 45] },
    },
    pipes: [['1,3', '1,2'], ['2,2', '2,3'], ['1,2', '2,3']],
  }),
  new: () => ({
    cash: 120, salvage: 0, variety: 0, opened: 0, claims: 0, rep: .04, mastery: 0, charge: 0, upgrades: 0, workshop: 'locked',
    plots: {
      '2,3': { state: 'room', kind: 'guest', notes: 6, piles: 1, rate: 4 },
    },
    pipes: [],
  }),
};

const $ = (s, el = document) => el.querySelector(s);
const phone = $('#phone'), gridEl = $('#grid-view'), roomEl = $('#room-view');
const reducedQuery = matchMedia('(prefers-reduced-motion: reduce)');
const reduced = () => reducedQuery.matches || $('#reduced').checked;
let S, L, menuOpen = false, selected = null, inRoom = null, lastTap = { key: null, t: 0 };

// ---------------------------------------------------------------- icons: the shared UI kit (../ui-kit)
// Glyphs are flat single-colour masks that take the text colour; bubble and currency art are images.
const KIT_ART = import.meta.glob('../ui-kit/{bubbles,currency}/*.png', { eager: true, query: '?url', import: 'default' });
const UI = import.meta.glob('./assets/ui/*.{png,jpg}', { eager: true, query: '?url', import: 'default' });
const glyph = name => `<span class="ui-glyph g-${name}" aria-hidden="true"></span>`;
const art = path => `<img src="${KIT_ART[`../ui-kit/${path}.png`]}" alt="">`;
const ICON = {
  anchor: glyph('anchor'), flame: glyph('flame'), warn: glyph('warning'), trophy: glyph('trophy'), book: glyph('book'),
  menu: glyph('menu'), dish: glyph('dish'), star: glyph('star'), knife: glyph('knife'), gear: glyph('gear'), sound: glyph('sound'), help: glyph('help'),
  trash: glyph('trash'), seat: glyph('stool'), upgrade: glyph('upgrade'), more: glyph('more'),
};
const BUBBLE = { notes: art('bubbles/cash'), trip: art('bubbles/anchor'), rush: art('bubbles/flame'), drops: art('bubbles/warning') };
const img = (src, alt = '') => `<img src="${src}" alt="${alt}">`;
const CASH = KIT_ART['../ui-kit/currency/cash.png'], SALVAGE = KIT_ART['../ui-kit/currency/salvage.png'];
const ROOM_SHOT = new URL('./assets/01-room.png', import.meta.url).href;
const money = n => n.toLocaleString('en-US');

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
const charged = () => S.charge <= 0;
const unlocked = () => S.workshop === 'open';
// art drawn at its root; returns the image and the art-px -> screen mapping
function artImg(name, cx, cy, cls = '', extra = '') {
  const a = ART[name], s = L.k / a.px;
  return `<img class="sprite art ${cls}" src="${ART_FILES[`./art/${name}.png`]}" alt="" style="left:${cx - a.root[0] * s}px;top:${cy - a.root[1] * s}px;width:${512 * s}px;height:${512 * s}px;${extra}">`;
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
const chargeText = () => { const s = Math.ceil(S.charge); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };
const keyOf = (c, r) => `${c},${r}`;
const cr = key => key.split(',').map(Number);
const shape = key => { const [c, r] = cr(key); const [i, o] = SHAPES[r][c]; return { in: i, out: o }; };

function spriteFor(p) {
  if (!p || p.state === 'locked') return 'lot-locked';                 // ImageGen lots, stretched onto the plot square
  if (p.state === 'trash') return 'lot-trash-' + Math.max(1, Math.min(5, p.pieces.length));
  if (p.state === 'empty') return 'empty';
  return p.kind;
}
function spriteImg(name, cx, cy, cls = '', scale = 1) {
  const piece = KIT.pieces[name], s = L.k / PX * scale;
  const [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  return `<img class="sprite ${cls}" src="${kitUrl(name)}" alt="" style="left:${cx - rx * s}px;top:${cy - ry * s}px;width:${fw * s}px;height:${fh * s}px">`;
}
const plotOf = key => isShore(key) ? { state: 'shore', kind: key } : S.plots[key] ?? { state: 'locked' };
const isOpen = key => plotOf(key).state !== 'locked';
const neighbours = key => { const [c, r] = cr(key); return [[c+1,r],[c-1,r],[c,r+1],[c,r-1]].filter(([a,b]) => a>=0&&b>=0&&a<COLS&&b<ROWS).map(([a,b]) => keyOf(a,b)); };

// building heights (kit units) for the tap target and the bubble anchor
const HEIGHT = { guest: 2.3, kitchen: 2.9, locked: 1.1, empty: .6, trash: .8 };
// roof line above the plot centre, in grid units (kit bounding boxes; the kitchen's excludes its steam)
const ROOF = { guest: 2.3, kitchen: 1.9, dock: 2.1, workshop: 2.0 };

// ---------------------------------------------------------------- pipes, routed along the street centrelines
function pipeRoute(from, to) {
  const [sc, sr] = cr(from), [tc, tr] = cr(to);
  const u = v => v * L.k;
  const px = c => L.pierX + u(STREET + c * (PLOT + STREET) + PLOT / 2);
  const streetY = j => L.pierY + u(j * (PLOT + STREET) + STREET / 2);   // street j sits above plot row j
  const streetX = i => L.pierX + u(i * (PLOT + STREET) + STREET / 2);
  const top = r => plotTop(r) + u(.3), bottom = r => plotTop(r) + u(PLOT - .3);
  const sx = px(sc), tx = px(tc);
  if (sr === tr) {   // same row: across the street between them
    const y = plotTop(sr) + u(PLOT * .62), dir = tc > sc ? 1 : -1;
    return [[sx + dir * u(1.2), y], [tx - dir * u(1.2), y]];
  }
  const down = tr > sr;
  const sy = down ? bottom(sr) : top(sr), ty = down ? top(tr) : bottom(tr);
  const s1 = streetY(down ? sr + 1 : sr), t1 = streetY(down ? tr : tr + 1);
  if (s1 === t1) return [[sx, sy], [sx, s1], [tx, s1], [tx, ty]];
  const col = streetX(tc > sc ? tc : tc + 1);
  return [[sx, sy], [sx, s1], [col, s1], [col, t1], [tx, t1], [tx, ty]];
}
function pipesSvg() {
  const w = L.k * .62;
  let s = `<svg class="pipes" width="${L.W}" height="${L.H}" aria-hidden="true">`;
  S.pipes.forEach(([a, b], i) => {
    const pts = pipeRoute(a, b), d = 'M' + pts.map(p => p.join(' ')).join(' L');
    s += `<path class="edge" d="${d}" stroke-width="${w + 3}"/><path class="glass" d="${d}" stroke-width="${w}"/><path class="shine" d="${d}" stroke-width="1.4" transform="translate(${-w * .22} ${-w * .22})"/>`;
    if (!reduced()) for (let n = 0; n < 3; n++) {
      s += `<g><ellipse rx="${w * .42}" ry="${w * .3}" fill="#fff" stroke="#c7a27a" stroke-width="1"/><ellipse cy="${-w * .08}" rx="${w * .26}" ry="${w * .14}" fill="#f08a5d"/>
        <animateMotion dur="2.6s" begin="${-n * .87 - i * .3}s" repeatCount="indefinite" path="${d}"/></g>`;
    }
  });
  return s + '</svg>';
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

// ---------------------------------------------------------------- render
function bubblesFor(key) {
  const p = plotOf(key), out = [];
  if (key === 'sub' && unlocked() && charged()) out.push({ id: 'trip', html: BUBBLE.trip, label: 'Quick trip ready' });
  if (p.state !== 'room') return out;
  if (p.kind === 'guest' && p.notes > 0) out.push({ id: 'notes', html: BUBBLE.notes, label: `Collect $${p.notes} in notes` });
  if (p.kind === 'kitchen' && p.rush) out.push({ id: 'rush', html: BUBBLE.rush, label: 'Rush ready' });
  if (p.drops) out.push({ id: 'drops', html: BUBBLE.drops, label: 'Plates dropped', warn: true });
  return out;
}

function render() {
  L = layout();
  const k = L.k;
  let h = `<div class="far-shore" style="height:${L.pierY}px"></div>`;
  h += seaHtml();

  // pier deck
  h += `<div class="pier" style="left:${L.pierX}px;top:${L.pierY}px;width:${L.pierW}px;height:${L.pierH}px">
    <div class="deck" style="background-size:${k}px ${k}px"></div>
    <div class="fascia" style="top:${L.pierH}px;height:${k * .32}px"></div></div>`;
  // front piles and back rail
  for (let i = 0; i <= UNITS_W; i += 3) h += spriteImg('pile', L.pierX + Math.min(i, UNITS_W - .3) * k + (i === 0 ? .3 * k : 0), L.seaY + .15 * k);
  const railY = L.pierY + .25 * k;
  h += `<div class="pier"><div class="rope" style="left:${L.pierX + .3 * k}px;top:${railY - .5 * k}px;width:${L.pierW - .6 * k}px"></div></div>`;
  for (let i = 0; i <= UNITS_W; i += 3) h += spriteImg('rail-post', L.pierX + Math.max(.3, Math.min(i, UNITS_W - .3)) * k, railY);
  h += pipesSvg();

  // plots, drawn back to front; lamps at street crossings between rows
  const lampAt = (i, j) => { const x = L.pierX + (i * (PLOT + STREET) + .5) * k, y = L.pierY + (j * (PLOT + STREET) + .5) * k; return `<div class="lamp-glow" style="left:${x - k}px;top:${y - 2.1 * k}px;width:${2 * k}px;height:${2 * k}px"></div>` + spriteImg('lamp', x, y); };
  for (let r = 0; r < ROWS; r++) {
    for (let c = 0; c < COLS; c++) {
      const key = keyOf(c, r), { x, y } = centre(key);
      // the selection ring lies on the ground: drawn before the plot, so the building stands in front of it
      if (key === selected) h += `<div class="select-ring" style="left:${plotLeft(c) - 3}px;top:${plotTop(r) - 3}px;width:${PLOT * k + 6}px;height:${PLOT * k + 6}px"></div>`;
      h += spriteImg(spriteFor(plotOf(key)), x, y, `plot-sprite${justBuilt === key ? ' pop' : ''}`);
    }
    for (const i of [0, 2, 3, 5]) if ((i + r) % 2 === 0 || i === 0 || i === 5) h += lampAt(i, r + 1);
  }
  h += spriteImg('life-ring', L.pierX + 7.5 * k, L.seaY - .1 * k) + spriteImg('life-ring', L.pierX + 19.5 * k, L.seaY - .1 * k);
  // the shore: the Workshop on piles under column 5, the submarine floating by its stairs
  for (const key in SHORE) if (key === selected) { const b = shoreBox(key); h += `<div class="select-ring shore" style="left:${b.x - 3}px;top:${b.y - 3}px;width:${b.w + 6}px;height:${b.h + 6}px"></div>`; }
  const wx = shoreX('workshop'), wy = shoreY('workshop'), phase = S.workshop;   // locked | opening | open
  const subState = phase === 'locked' ? 'submerged' : phase === 'opening' ? 'emerging' : 'afloat';
  h += `<div class="sub-water ${subState}" style="left:${shoreX('sub')}px;top:${shoreY('sub')}px;--k:${k}px"><i></i><i></i><i></i></div>`;
  h += artImg('sub', shoreX('sub'), shoreY('sub'), `sub ${subState}`, `--k:${k}px`);
  h += artImg('workshop-off', wx, wy, 'workshop');
  if (phase !== 'locked') h += artImg('workshop-on', wx, wy, `workshop lit${phase === 'opening' ? ' switching' : ''}`) + workshopFx(wx, wy, phase);
  if (unlocked() && !charged()) h += `<div class="charge-tag" role="status" aria-label="Submarine charging, ${chargeText()} left" style="left:${shoreX('sub')}px;top:${shoreY('sub') + .55 * k}px">${ICON.anchor}<span id="charge">${chargeText()}</span></div>`;

  // tap targets: the plot plus its building above it
  for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) {
    const key = keyOf(c, r), p = plotOf(key);
    const lift = (HEIGHT[p.state === 'room' ? p.kind : p.state] ?? 1) * .7 * k;
    h += `<button class="plot-hit" data-plot="${key}" aria-label="${plotLabel(key)}" aria-pressed="${selected === key}" style="left:${plotLeft(c)}px;top:${plotTop(r) - lift}px;width:${PLOT * k}px;height:${PLOT * k + lift}px"></button>`;
  }
  for (const key in SHORE) {
    if (key === 'sub' && !unlocked()) continue;          // a submerged submarine can't be tapped
    const b = hitRect(key);
    h += `<button class="plot-hit" data-plot="${key}" aria-label="${plotLabel(key)}" aria-pressed="${selected === key}" style="left:${b.x}px;top:${b.y}px;width:${b.w}px;height:${b.h}px"></button>`;
  }
  // bubbles: each its own 44 px target above the building
  for (const key of [...Object.keys(S.plots), 'sub']) {
    const list = bubblesFor(key); if (!list.length) continue;
    const p = plotOf(key), { x, y } = centre(key);
    const roof = isShore(key) ? Math.min(shoreY(key) - 1.66 * k, hitRect(key).y) : y - (ROOF[p.kind] ?? 2) * k;   // top of the building; over the submarine, its periscope, clear of its target
    const top = roof - 47;                               // the caret's tip lands on the roof (face 6–38 px + 12 px caret)
    list.forEach((b, i) => {
      const bx = x - 22 + (i - (list.length - 1) / 2) * 40;
      h += `<button class="bubble ui-bubble${b.warn ? ' alert' : ''}" data-bubble="${b.id}" data-plot="${key}" aria-label="${b.label}" style="left:${bx}px;top:${top}px"><span class="face">${b.html}</span></button>`;
    });
  }
  // HUD (the goals live in the ☰ menu)
  const need = VARIETY[Math.min(S.opened, VARIETY.length - 1)];
  h += `<div class="hud" style="top:${L.hudY}px">
      <div class="ui-hud cash" role="status" aria-label="Cash ${money(S.cash)}">${img(CASH)}<span id="cash">${money(S.cash)}</span></div>
      <div class="ui-hud" role="status" aria-label="Salvage ${S.salvage}">${img(SALVAGE)}<span id="salvage">${S.salvage}</span></div>
      <span class="spacer"></span>
      <button class="ui-hud icon" data-hud="trophy" aria-label="Achievements${S.claims ? `, ${S.claims} rewards ready` : ''}">${ICON.trophy}${S.claims ? `<span class="ui-count">${S.claims}</span>` : ''}</button>
      <button class="ui-hud icon" data-hud="book" aria-label="Recipe log">${ICON.book}</button>
      <button class="ui-hud icon" data-hud="menu" aria-label="Menu">${ICON.menu}</button></div>`;
  if (!safeProbe.offsetHeight && matchMedia('(pointer: fine)').matches) h += STATUS_BAR;   // desktop review only; a phone draws its own
  if (menuOpen) h += menuHtml(need);
  h += `<div class="sheet ui-sheet${selected ? '' : ' hidden'}" id="sheet" role="dialog" ${selected && isShore(selected) ? 'aria-labelledby="sheet-title"' : 'aria-label="Plot"'} aria-hidden="${!selected}"><span class="ui-grab"></span><div class="ui-catalog">${selected ? sheetHtml(selected, need) : ''}</div></div>`;
  gridEl.style.setProperty('--hud-top', L.hudY + 'px');
  gridEl.innerHTML = h;
  justBuilt = null;
}
let justBuilt = null;

// a mock status bar with a camera cutout, drawn in the review frames (a real phone has its own)
const STATUS_BAR = `<div class="status-bar" aria-hidden="true"><b>9:41</b><i class="camera"></i><span>▮▮▮ ▭</span></div>`;

// ☰ opens the menu: the goals with words, then the usual entries
function menuHtml(need) {
  const pct = v => Math.round(v * 100);
  const next = S.variety < need ? `The next plot needs ${need}.` : 'Enough for the next plot.';
  return `<div class="shield menu-shield" data-act="menu-close"></div>
    <div class="menu ui-panel" id="menu" role="dialog" aria-label="Menu">
      <div class="menu-head"><b>Menu</b><button class="ui-close" data-act="menu-close" aria-label="Close menu">✕</button></div>
      <div class="ui-catalog"><h3>Goals</h3>
      <div class="menu-goal"><div class="row"><span>${ICON.dish}Variety</span><b>${S.variety} kind${S.variety === 1 ? '' : 's'} of dish</b></div>
        <p>Every different dish your kitchens make. ${next}</p></div>
      <div class="menu-goal"><div class="row"><span>${ICON.star}Reputation</span></div><div class="ui-bar rep" role="img" aria-label="Reputation ${pct(S.rep)} percent"><i style="width:${pct(S.rep)}%"></i></div>
        <p>How well known the restaurant is. Happy guests raise it.</p></div>
      <div class="menu-goal"><div class="row"><span>${ICON.knife}Mastery</span></div><div class="ui-bar mas" role="img" aria-label="Mastery ${pct(S.mastery)} percent"><i style="width:${pct(S.mastery)}%"></i></div>
        <p>How skilled your chefs are. Cooking raises it.</p></div>
      </div><div class="menu-items"><button class="ui-btn secondary menu-item" data-act="menu-item">${ICON.gear}Settings</button><button class="ui-btn secondary menu-item" data-act="menu-item">${ICON.sound}Sound</button><button class="ui-btn secondary menu-item" data-act="menu-item">${ICON.help}Help</button></div>
    </div>`;
}

function plotLabel(key) {
  if (isShore(key)) return SHORE[key].name + ', on the shore';
  const p = plotOf(key), [c, r] = cr(key), where = `row ${r + 1}, column ${c + 1}`;
  if (p.state === 'room') return `${{ guest: 'Guest room', kitchen: 'Kitchen' }[p.kind]}, ${where}`;
  return `${{ locked: 'Locked plot', trash: 'Plot under trash', empty: 'Empty plot' }[p.state]}, ${where}`;
}

// ---------------------------------------------------------------- sheets
function locator(from, to) {
  let s = '<span class="locator" aria-hidden="true">';
  for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) { const k = keyOf(c, r); s += `<i class="${k === from ? 'me' : k === to ? 'to' : ''}"></i>`; }
  return s + '</span>';
}
function flowThumb(key) {
  const sh = shape(key), p = plotOf(key);
  let s = `<div class="flow" aria-label="${sh.in} in, ${sh.out} out"><div class="lot">${img(kitUrl(spriteFor(p)))}</div>`;
  for (let i = 0; i < sh.in; i++) { const x = 88 * (i + 1) / (sh.in + 1); s += `<span class="pin" style="left:${x}px"></span><span class="dish in" style="left:${x}px;animation-delay:${i * .25}s"></span>`; }
  for (let i = 0; i < sh.out; i++) { const x = 88 * (i + 1) / (sh.out + 1); s += `<span class="pout" style="left:${x}px"></span><span class="dish out" style="left:${x}px;animation-delay:${.5 + i * .25}s"></span>`; }
  return s + '</div>';
}
// ImageGen header pictures of each building (imagegen/header-*.png)
const thumb = name => `<div class="thumb pic" aria-hidden="true"><img src="${UI[`./assets/ui/header-${name}.jpg`]}" alt=""></div>`;
function gbtn(cls, inner, act, o = {}) {
  return `<button class="ui-btn ${cls}" data-act="${act}"${o.disabled ? ' aria-disabled="true"' : ''}${o.label ? ` aria-label="${o.label}"` : ''}>${inner}</button>`;
}
const shoreThumb = name => `<div class="thumb pic shore ${name}" aria-hidden="true"><img src="${ART_FILES[`./art/${name}.png`]}" alt=""></div>`;
// the shore sheets carry a title (user, 2026-12-13): the Workshop, and the submarine's Expedition
const SHEET_TITLE = { workshop: 'Workshop', sub: 'Expedition' };
const sheetTitle = key => `<h2 class="sheet-title" id="sheet-title">${SHEET_TITLE[key]}</h2>`;
function shoreSheet(key) {
  if (key === 'workshop' && !unlocked()) {
    return `${sheetTitle(key)}<div class="head">${shoreThumb('workshop-off')}<div class="ui-chips">
        <span class="ui-chip">${ICON.anchor}Submarine below</span></div></div>
      <p class="sheet-note">Fix up the Workshop to light it and raise the submarine.</p>
      <div class="row">${gbtn('primary', `Unlock · ${img(CASH)}${UNLOCK_PRICE}`, 'unlock', { disabled: S.cash < UNLOCK_PRICE || S.workshop !== 'locked' })}</div>`;
  }
  if (key === 'workshop') {
    return `${sheetTitle(key)}<div class="head">${shoreThumb('workshop-on')}<div class="ui-chips">
        <span class="ui-chip">${img(SALVAGE)}${S.salvage}</span>
        ${S.upgrades ? `<span class="ui-chip ok">${ICON.upgrade}${S.upgrades} ready</span>` : ''}</div></div>
      <p class="sheet-note">Spend salvage on the submarine's equipment and power-ups.</p>
      <div class="row">${gbtn('primary', 'Enter', 'enter')}</div>`;
  }
  // no Charged chip (user, 2026-12-13): live buttons mean it is charged. While charging a progress bar takes the
  // buttons' place in the same grid cell, so the sheet keeps its height when the charge completes.
  const ready = charged();
  return `${sheetTitle(key)}<div class="head">${shoreThumb('sub')}</div>
    <p class="sheet-note">Either one uses the submarine's charge.</p>
    <div class="row act-swap${ready ? '' : ' charging'}">
      <div class="acts"${ready ? '' : ' aria-hidden="true"'}>${gbtn('primary', 'Dive', 'enter', { disabled: !ready, label: 'Dive' })}${gbtn('secondary', `Quick trip · ${img(SALVAGE)}${TRIP_SALVAGE}`, 'trip', { disabled: !ready, label: `Quick trip for ${TRIP_SALVAGE} salvage` })}</div>
      ${ready ? '' : `<div class="charge-meter" role="progressbar" aria-label="Submarine charging" aria-valuemin="0" aria-valuemax="${CHARGE_SECONDS}" aria-valuenow="${CHARGE_SECONDS - Math.ceil(S.charge)}" aria-valuetext="${chargeText()} left">
        <div class="charge-label">${ICON.anchor}Charging<span class="charge-left">${chargeText()}</span></div>
        <div class="ui-bar charge"><i class="charge-fill" style="width:${chargePct()}%"></i></div></div>`}
    </div>`;
}
const chargePct = () => (1 - S.charge / CHARGE_SECONDS) * 100;
function sheetHtml(key, need) {
  if (isShore(key)) return shoreSheet(key);
  const p = plotOf(key), sh = shape(key);
  if (p.state === 'locked') {
    const beside = neighbours(key).some(isOpen), price = OPEN_PRICES[Math.min(S.opened, OPEN_PRICES.length - 1)];
    const short = S.variety < need, trash = 3 + ((cr(key)[0] * 7 + cr(key)[1] * 3) % 3);
    return `<div class="head">${flowThumb(key)}<div class="ui-chips">
        <span class="ui-chip"><span class="ui-port in"></span>${sh.in} in</span><span class="ui-chip"><span class="ui-port out"></span>${sh.out} out</span>
        <span class="ui-chip" aria-label="${trash} pieces of trash">${ICON.trash}${trash}</span>
        <span class="ui-chip ${short ? 'short' : 'ok'}" aria-label="Variety ${S.variety} of ${need} needed">${ICON.dish}${S.variety} / ${need}</span></div></div>
      <div class="row">${gbtn('primary', `Open · ${img(CASH)}${money(price)}`, 'open', { disabled: !beside || short || S.cash < price })}</div>`;
  }
  if (p.state === 'trash') {
    return `<div class="head">${flowThumb(key)}<div class="ui-chips">
        <span class="ui-chip"><span class="ui-port in"></span>${sh.in} in</span><span class="ui-chip"><span class="ui-port out"></span>${sh.out} out</span>
        <span class="ui-chip">${ICON.trash}${p.pieces.length}</span></div></div>
      <div class="row">${gbtn('maple', `Clear one · ${img(CASH)}${p.pieces[0]}`, 'clear', { disabled: S.cash < p.pieces[0] })}</div>`;
  }
  if (p.state === 'empty') {
    return `<div class="head">${flowThumb(key)}<div class="ui-chips">
        <span class="ui-chip"><span class="ui-port in"></span>${sh.in} in</span><span class="ui-chip"><span class="ui-port out"></span>${sh.out} out</span></div></div>
      <div class="row">${gbtn('maple build', `Guest room<small>${img(CASH)}${BUILD.guest}</small>`, 'build-guest', { disabled: S.cash < BUILD.guest })}
        ${gbtn('maple build', `Kitchen<small>${img(CASH)}${BUILD.kitchen}</small>`, 'build-kitchen', { disabled: S.cash < BUILD.kitchen })}</div>`;
  }
  const ins = S.pipes.filter(([, b]) => b === key), outs = S.pipes.filter(([a]) => a === key);
  const pipeRows = () => {
    let s = '';
    for (let i = 0; i < sh.in; i++) s += ins[i] ? `<div class="pipe-row"><span class="ui-port in"></span>In ${i + 1}${locator(key, ins[i][0])}</div>` : '';
    for (let i = 0; i < sh.out; i++) s += outs[i]
      ? `<div class="pipe-row"><span class="ui-port out"></span>Out ${i + 1}${locator(key, outs[i][1])}</div>`
      : `<div class="pipe-row empty"><span class="ui-port out"></span>Out ${i + 1}<span style="margin-left:auto">${gbtn('link', '+ Pipe', 'link')}</span></div>`;
    return s;
  };
  if (p.kind === 'guest') {
    return `<div class="head">${thumb('guest')}<div class="ui-chips">
        <span class="ui-chip">${img(CASH)}${p.rate}/min</span><span class="ui-chip">${ICON.seat}6</span>
        ${p.drops ? `<span class="ui-chip short">${ICON.warn}Plates dropped</span>` : ''}</div>
        <button class="more" data-act="more" aria-label="More: demolish">${ICON.more}</button></div>
      <div class="row">${pipeRows()}</div>
      <div class="row">${gbtn('primary', 'Enter', 'enter')}${p.notes ? gbtn('secondary', `Collect ${img(CASH)}${p.notes}`, 'collect') : ''}${gbtn('maple', `${ICON.upgrade}${ICON.star}2`, 'upgrade', { disabled: true, label: 'Upgrade: needs reputation 2' })}</div>`;
  }
  if (p.kind === 'kitchen') {
    return `<div class="head">${thumb('kitchen')}<div class="ui-chips">
        <span class="ui-chip">${ICON.dish}${p.rate}/min</span>${p.rush ? `<span class="ui-chip">${ICON.flame}Ready</span>` : ''}</div>
        <button class="more" data-act="more" aria-label="More: demolish">${ICON.more}</button></div>
      <div class="row">${pipeRows()}</div>
      <div class="row">${gbtn('primary', 'Enter', 'enter')}${gbtn('maple', `${ICON.upgrade}${img(CASH)}1,000`, 'upgrade', { label: 'Upgrade for 1,000' })}</div>`;
  }
}

// ---------------------------------------------------------------- feedback
function callout(text, at, { warn = false, below = false } = {}) {
  gridEl.querySelectorAll('.callout').forEach(e => e.remove());
  const el = document.createElement('div');
  el.className = 'callout ui-tip' + (warn ? ' warn' : '') + (below ? ' below' : '');
  el.textContent = text;
  el.style.left = Math.max(110, Math.min(L.W - 110, at.x)) + 'px';
  el.style.top = (below ? at.y + 12 : at.y - 48) + 'px';
  gridEl.append(el); setTimeout(() => el.remove(), 3000);
}
function fly(src, from, toSel, done) {
  const target = $(toSel, gridEl);
  if (reduced() || !target) return done();
  const to = target.getBoundingClientRect(), base = phone.getBoundingClientRect();
  const el = document.createElement('img'); el.src = src; el.className = 'fly';
  el.style.left = from.x - 15 + 'px'; el.style.top = from.y - 15 + 'px'; gridEl.append(el);
  el.animate([{ transform: 'translate(0,0) scale(1)' }, { transform: `translate(${to.left - base.left - from.x + 15}px,${to.top - base.top - from.y + 10}px) scale(.8)` }],
    { duration: 650, easing: 'cubic-bezier(.4,0,.2,1)' }).finished.then(() => { el.remove(); done(); });
}
function roll(id, from, to) {
  const el = $('#' + id, gridEl); if (!el) return;
  if (reduced()) { el.textContent = money(to); return; }
  const t0 = performance.now();
  const step = t => { const q = Math.min(1, (t - t0) / 500); el.textContent = money(Math.round(from + (to - from) * q)); if (q < 1) requestAnimationFrame(step); };
  requestAnimationFrame(step);
}

// ---------------------------------------------------------------- actions
function select(key) {
  selected = key; render();
  $('#sheet .gbtn, #sheet .more', gridEl)?.blur();
}
function collect(key) {
  const p = plotOf(key); if (!p.notes) return;
  const amount = p.notes, before = S.cash; p.notes = 0; p.piles = 0; S.cash += amount;
  const c = centre(key); render();
  fly(CASH, { x: c.x, y: c.y - L.k * 2 }, '.ui-hud.cash', () => roll('cash', before, S.cash));
}
// One unlock opens the Workshop and the submarine: the lights come on bulb by bulb, then the
// submarine surfaces beside the stairs. The work loop runs from then on.
const UNLOCK_MS = { lights: 1100, emerge: 1500 };
function unlock() {
  if (S.workshop !== 'locked' || S.cash < UNLOCK_PRICE) return;
  const before = S.cash; S.cash -= UNLOCK_PRICE; roll('cash', before, S.cash);
  selected = null;                      // close the sheet so the lights and the submarine are in view
  if (reduced()) { S.workshop = 'open'; return render(); }
  S.workshop = 'opening'; render();
  setTimeout(() => { S.workshop = 'open'; if (!inRoom) render(); }, UNLOCK_MS.lights + UNLOCK_MS.emerge);
}

// The quick trip: reduced salvage only, no cash and no catches, on the shared charge.
function trip() {
  if (!charged()) return;
  S.charge = CHARGE_SECONDS; const before = S.salvage; S.salvage += TRIP_SALVAGE;
  const c = centre('sub'); render();
  fly(SALVAGE, { x: c.x, y: c.y - L.k }, '.hud .ui-hud:nth-child(2)', () => roll('salvage', before, S.salvage));
}
async function enter(key) {
  if (inRoom) return;
  const p = plotOf(key); if (p.state !== 'room' && !isShore(key)) return;
  if (isShore(key) && !unlocked()) return;
  if (key === 'sub' && !charged()) { const c = centre(key); return callout('The submarine is charging', { x: c.x, y: c.y - L.k * 1.4 }); }
  const c = isShore(key) ? { ...centre(key), y: centre(key).y + L.k } : centre(key);
  history.pushState({ room: key }, '');
  await sceneTransition(phone, {
    from: { x: c.x, y: c.y - L.k }, reduced: reduced(), loaderIcon: SALVAGE,
    swap: () => {
      inRoom = key; selected = key;
      roomEl.innerHTML = `<button class="back" style="top:${L.hudY}px" aria-label="Back to the pier">‹ Pier</button>` + roomHtml(key, p);
      roomEl.hidden = false; gridEl.hidden = true;
      $('.back', roomEl).addEventListener('click', () => history.back());
      $('[data-dive=start]', roomEl)?.addEventListener('click', startDive);
    },
  });
  $('.back', roomEl)?.focus({ focusVisible: false });
}
// Stand-ins for the scenes behind the iris: the native guest room capture, the native dive
// (#22-#76) and the native Workshop (#28), which this ticket only re-homes.
function roomHtml(key, p) {
  if (key === 'workshop') return `<img class="room-shot" src="${WORKSHOP_SHOT}" alt="Workshop (#28)"><div class="scene-tag">The Workshop (#28) opens here.</div>`;
  if (key === 'sub') return `<img class="room-shot" src="${DIVE_SHOT}" alt="Dive preparation">
    <div class="dive-card ui-sheet" id="dive-card"><div class="ui-catalog"><b>Dive preparation</b><p>Starting the dive uses the submarine's charge.</p>
      <div class="row">${gbtn('primary', 'Start dive', 'start-dive').replace('data-act="start-dive"', 'data-dive="start"')}</div></div></div>`;
  if (p.kind === 'guest') return `<img class="room-shot" src="${ROOM_SHOT}" alt="Guest room (native #89 capture)">`;
  return `<div class="standin">${img(kitUrl(p.kind))}The kitchen line opens here.</div>`;
}
// Start spends the charge at once (as the game's Start does); the run's results pay in full.
let diveReward = null;
function startDive() {
  if (!charged()) return;
  S.charge = CHARGE_SECONDS; diveReward = { ...DIVE };
  $('#dive-card', roomEl).innerHTML = `<div class="ui-catalog"><b>Dive complete</b>
    <div class="ui-chips"><span class="ui-chip">${img(CASH)}+${DIVE.cash}</span><span class="ui-chip">${img(SALVAGE)}+${DIVE.salvage}</span><span class="ui-chip ok">New catch</span></div>
    <div class="row"><button class="ui-btn primary" data-dive="home">Back to the pier</button></div></div>`;
  $('[data-dive=home]', roomEl).addEventListener('click', () => history.back());
  $('[data-dive=home]', roomEl).focus({ focusVisible: false });
}
async function leave() {
  if (!inRoom) return;
  const key = inRoom;
  await sceneTransition(phone, {
    reduced: reduced(), loaderIcon: SALVAGE,
    swap: () => { inRoom = null; roomEl.hidden = true; roomEl.innerHTML = ''; gridEl.hidden = false; selected = key; render(); },
    to: () => { const c = centre(key); return isShore(key) ? c : { x: c.x, y: c.y - L.k }; },
  });
  if (diveReward) {   // the dive's rewards land on the HUD once the pier is back
    const r = diveReward, cash = S.cash, salvage = S.salvage; diveReward = null;
    S.cash += r.cash; S.salvage += r.salvage; roll('cash', cash, S.cash); roll('salvage', salvage, S.salvage);
  }
  $(`.plot-hit[data-plot="${key}"]`, gridEl)?.focus({ focusVisible: false });
}
addEventListener('popstate', () => { if (inRoom) leave(); });

function act(name, btn) {
  const key = selected, p = plotOf(key), at = (() => { const r = btn.getBoundingClientRect(), b = phone.getBoundingClientRect(); return { x: r.left - b.left + r.width / 2, y: r.top - b.top }; })();
  if (btn.getAttribute('aria-disabled') === 'true') {
    const need = VARIETY[Math.min(S.opened, VARIETY.length - 1)];
    if (name === 'open') {
      if (!neighbours(key).some(isOpen)) return callout('Open a plot next to the pier first', at, { warn: true });
      if (S.variety < need) { const n = need - S.variety; return callout(`Make ${n} more kind${n > 1 ? 's' : ''} of dish`, at, { warn: true }); }
    }
    if (name === 'upgrade') return callout('Needs ★2 reputation', at, { warn: true });
    if (name === 'trip' || (name === 'enter' && key === 'sub')) return callout('The submarine is charging', at);
    return callout('Not enough cash', at, { warn: true });
  }
  switch (name) {
    case 'open': {
      const price = OPEN_PRICES[Math.min(S.opened, OPEN_PRICES.length - 1)];
      S.cash -= price; S.opened++; S.plots[key] = { state: 'trash', pieces: [35, 40, 45, 50].slice(0, 3 + (S.opened % 2)) }; justBuilt = key; return select(key);
    }
    case 'clear': {
      S.cash -= p.pieces.shift();
      if (!p.pieces.length) S.plots[key] = { state: 'empty' };
      justBuilt = key; return select(key);
    }
    case 'build-guest': case 'build-kitchen': {
      const kind = name.slice(6); S.cash -= BUILD[kind];
      S.plots[key] = { state: 'room', kind, rate: 0, notes: 0, piles: 0 }; justBuilt = key; return select(key);
    }
    case 'enter': return enter(key);
    case 'collect': return collect(key);
    case 'trip': return trip();
    case 'unlock': return unlock();
    case 'link': return callout('Link mode: tap a lit guest room', at);
    case 'upgrade': return callout('Upgrades come with the kitchen line', at);
    case 'more': return callout('Demolish · refunds half', at);
  }
}

// ---------------------------------------------------------------- input
// tapping sea or street (anything that isn't a control or the sheet) closes the sheet
let down = null;
gridEl.addEventListener('pointerdown', e => { down = e.target.closest('button, .sheet, .hud, .menu, .shield') ? null : { x: e.clientX, y: e.clientY }; });
gridEl.addEventListener('pointerup', e => {
  if (down && Math.hypot(e.clientX - down.x, e.clientY - down.y) < 10 && selected) { selected = null; render(); }
  down = null;
});
gridEl.addEventListener('click', e => {
  if (e.target.closest('[data-act=menu-close]')) { menuOpen = false; render(); return $('[data-hud=menu]', gridEl)?.focus({ focusVisible: false }); }
  const t = e.target.closest('button');
  if (!t) return;
  if (t.dataset.hud === 'menu') { menuOpen = !menuOpen; render(); return menuOpen && $('#menu .ui-close', gridEl)?.focus({ focusVisible: false }); }
  if (t.dataset.act === 'menu-item') { const r = t.getBoundingClientRect(), b = phone.getBoundingClientRect(); return callout('Not in this preview', { x: r.left - b.left + r.width / 2, y: r.top - b.top - 6 }); }
  if (t.dataset.bubble) {
    const key = t.dataset.plot;
    if (t.dataset.bubble === 'notes') return collect(key);
    if (t.dataset.bubble === 'trip') return trip();
    if (t.dataset.bubble === 'rush') return enter(key);           // rush starts inside the kitchen
    if (t.dataset.bubble === 'drops') { select(key); const c = centre(key); return callout('Full: plates lost', { x: c.x, y: c.y - L.k * 2.2 }, { warn: true }); }
  }
  if (t.dataset.plot) {
    const key = t.dataset.plot, now = performance.now();
    const double = lastTap.key === key && now - lastTap.t < 400;
    lastTap = { key, t: now };
    if (double && (plotOf(key).state === 'room' || (isShore(key) && unlocked()))) return enter(key);
    if (selected === key && !double) return;          // a second tap keeps the sheet open
    select(key);
    $(`.plot-hit[data-plot="${key}"]`, gridEl)?.focus({ focusVisible: false });
    return;
  }
  if (t.dataset.act) return act(t.dataset.act, t);
  if (t.dataset.hud) { const r = t.getBoundingClientRect(), b = phone.getBoundingClientRect(); return callout({ trophy: 'Achievements', book: 'Recipe log', menu: 'Menu' }[t.dataset.hud], { x: r.left - b.left + r.width / 2, y: r.bottom - b.top }, { below: true }); }
});
// keyboard: arrows move the selection, Enter opens the sheet / enters, Escape closes or goes back
addEventListener('keydown', e => {
  if (e.target.tagName === 'SELECT') return;
  if (e.key === 'Escape' || (e.key === 'Backspace' && !e.target.matches('input'))) {
    if (menuOpen && !inRoom) { menuOpen = false; render(); $('[data-hud=menu]', gridEl)?.focus(); }
    else if (inRoom) { e.preventDefault(); history.back(); }
    else if (selected) { const key = selected; selected = null; render(); $(`.plot-hit[data-plot="${key}"]`, gridEl)?.focus(); }
    return;
  }
  if (inRoom || !e.key.startsWith('Arrow')) return;
  const from = selected ?? document.activeElement?.dataset?.plot ?? '2,3';
  let n;
  if (isShore(from)) n = { ArrowUp: from === 'sub' ? '3,3' : '4,3', ArrowLeft: unlocked() ? 'sub' : from, ArrowRight: 'workshop', ArrowDown: from }[e.key];
  else {
    const [c, r] = cr(from), d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
    n = r === ROWS - 1 && d[1] > 0 ? (c >= 4 || !unlocked() ? 'workshop' : 'sub')   // down from the shore row reaches the water
      : keyOf(Math.max(0, Math.min(COLS - 1, c + d[0])), Math.max(0, Math.min(ROWS - 1, r + d[1])));
  }
  e.preventDefault(); select(n); $(`.plot-hit[data-plot="${n}"]`, gridEl)?.focus();
});

// ---------------------------------------------------------------- the submarine recharges
setInterval(() => {
  if (!S || charged()) return;
  S.charge = Math.max(0, S.charge - 1);
  if (charged()) { if (!inRoom) render(); return; }
  for (const el of gridEl.querySelectorAll('#charge, .charge-left')) el.textContent = chargeText();
  for (const el of gridEl.querySelectorAll('.charge-fill')) el.style.width = chargePct() + '%';
  for (const el of gridEl.querySelectorAll('.charge-meter')) { el.setAttribute('aria-valuenow', CHARGE_SECONDS - Math.ceil(S.charge)); el.setAttribute('aria-valuetext', chargeText() + ' left'); }
}, 1000);

// ---------------------------------------------------------------- review controls
function sizePhone() {
  const v = $('#size').value, fill = v === 'fill' || innerWidth <= 500;
  document.body.classList.toggle('fill', fill);
  if (fill) { phone.style.width = innerWidth + 'px'; phone.style.height = (innerWidth <= 500 ? innerHeight : innerHeight - $('.review-bar').offsetHeight) + 'px'; }
  else { const [w, h] = v.split('x').map(Number); phone.style.width = w + 'px'; phone.style.height = h + 'px'; }
  render();
}
function load(name) { S = SCENARIOS[name](); selected = null; render(); }
$('#scenario').addEventListener('change', e => load(e.target.value));
$('#size').addEventListener('change', sizePhone);
$('#reduced').addEventListener('change', e => { document.body.classList.toggle('reduced', e.target.checked); render(); });
addEventListener('resize', sizePhone);
const params = new URLSearchParams(location.search);
if (params.get('state')) $('#scenario').value = params.get('state');
// ?charge=N starts the preview with the submarine N seconds from charged
if (params.get('size')) $('#size').value = params.get('size');
S = SCENARIOS[$('#scenario').value]();
if (params.get('charge')) S.charge = +params.get('charge');
window.__charge = n => { S.charge = n; render(); };   // tests: set the charge (0 = charged)
if (params.get('select')) selected = params.get('select');
sizePhone();
