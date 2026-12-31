// #96: the approved #94 kitchen (../../plater-94-preview/app.js) with the rush. Runs inside the pier page
// (../app.js), which owns the clock, the cash and the pipes; opened alone it runs itself. New here: "the rush",
// the outlet tags of #93, and a kitchen clock that a rush speeds up. Rules: ../rush.js; the line's: #94's engine.js.
import manifest from '../../../godot/assets/catalog/manifest.json';
import kit100 from '../../kitchen-100-preview/kit/kit.json';
import kit101 from '../../kitchen-101-preview/kit/kit.json';
import kit103 from '../../kitchen-103-preview/kit/kit.json';
import kit104 from '../../kitchen-104-preview/kit/kit.json';
import kit94 from '../../plater-94-preview/kit/kit.json';
import beltInfo from '../../seats-109-preview/kit/belt.json';
import * as E from '../../plater-94-preview/engine.js';
import { BALANCE as B } from '../../plater-94-preview/balance.js';
import * as R from '../rush.js';
import { RUSH } from '../balance.js';

const kitInfo = { cellSize: 128, pieces: { ...kit100.pieces, ...kit101.pieces, ...kit103.pieces, ...kit104.pieces, ...kit94.pieces } };

const files = import.meta.glob('../../../godot/assets/catalog/sprites/**/*.png', { eager: true, query: '?url', import: 'default' });
const kitFiles = import.meta.glob(['../../kitchen-100-preview/kit/*.png', '../../kitchen-101-preview/kit/*.png', '../../kitchen-103-preview/kit/*.png', '../../kitchen-104-preview/kit/*.png', '../../plater-94-preview/kit/*.png'], { eager: true, query: '?url', import: 'default' });
const beltFiles = import.meta.glob(['../../seats-109-preview/kit/belt/*.png', '../../kitchen-100-preview/kit/belt/*.png'], { eager: true, query: '?url', import: 'default' });
const CASH = new URL('../../ui-kit/currency/cash.png', import.meta.url).href;
const ALERT = new URL('../../ui-kit/bubbles/bubble-alert.png', import.meta.url).href;
const FLAME = new URL('../../ui-kit/bubbles/flame.png', import.meta.url).href;
const WARN = new URL('../../ui-kit/bubbles/warning.png', import.meta.url).href;

const $ = (s) => document.querySelector(s);
const loaded = new Map();
function img(url) { if (!url) return null; if (!loaded.has(url)) { const i = new Image(); i.src = url; loaded.set(url, i); } return loaded.get(url); }
const ready = (i) => i && i.complete && i.naturalWidth;
const byName = (glob) => { const out = {}; for (const [p, url] of Object.entries(glob)) out[p.split('/').pop().slice(0, -4)] = url; return out; };
const KIT = byName(kitFiles), BELT_ART = byName(beltFiles);
const money = (n) => n.toLocaleString('en-US');

// ---------------------------------------------------------------- room geometry (as #89)
const N = E.N, WALL = 0.42, STREET = 2.5, NIGHT = '#151b3c';
const canvas = $('#view');
let ctx = canvas.getContext('2d');
const scale = devicePixelRatio || 1;
canvas.width = 390 * scale; canvas.height = 844 * scale;
const cell = 390 / (N + 2 * WALL);
const origin = { x: WALL * cell, y: 3.1 * cell };
const base = (x, y) => ({ x: origin.x + (x + 0.5) * cell, y: origin.y + (y + 0.5) * cell });
const SOUTH = N - 0.5 + 0.13;
const westX = origin.x - WALL * cell / 2, eastX = origin.x + N * cell + WALL * cell / 2;
const FACE = { N: 'S', S: 'N', W: 'E', E: 'W' };          // a hatch in a wall faces into the room
const DECK = 57.3 * cell / 128;                          // a plate rides this far above the floor
function hatchAt(wall, at) {
  if (wall === 'N') return base(at, -0.5 - 0.36);
  if (wall === 'S') return base(at, SOUTH);
  return { x: wall === 'W' ? origin.x - 0.2 * cell : origin.x + N * cell + 0.2 * cell, y: base(0, at).y };
}

// ---------------------------------------------------------------- state
const params = new URLSearchParams(location.search);
let layoutName = params.get('plot') || '3/1';
let S;
function fresh() { return E.createKitchen(params.get('conn') || B.layouts[layoutName], { items: { 0: 'salmon' } }); }
S = fresh();
const save = () => {};                                   // a review page: every load starts from its scenario
const host = () => (parent !== window ? parent.rushHost : null), PLOT = params.get('key');
let open = false, active = null, shownCash = S.cash, pickerFor = null;
let acc = 0, departing = [];   // plates going into an outlet this tick
let drag = null;            // a machine under the finger: { id, from: middle | null, axis, at: middle | null, ok }
let binning = [];           // plates dropping into a Bin: { on, tile, from, at: when they set off }

// ---------------------------------------------------------------- belt shapes
// Kit direction keys by the way a straight runs (as #109): east 'S', north 'E', west 'N', south 'W'.
const RUN = { E: 'S', N: 'E', W: 'N', S: 'W' };
const NAME = { N: 'north', E: 'east', S: 'south', W: 'west' };
const CORNER = { 'south:east': ['belt-corner-n-e', 'S'], 'east:north': ['belt-corner-n-e', 'E'], 'north:west': ['belt-corner-n-e', 'N'], 'west:south': ['belt-corner-n-e', 'W'],
  'west:north': ['belt-corner-e-n', 'S'], 'south:west': ['belt-corner-e-n', 'E'], 'east:south': ['belt-corner-e-n', 'N'], 'north:east': ['belt-corner-e-n', 'W'] };
// A tile's drawing: a kit shape and direction, or a junction; `still` when the belt has no flow.
// Belt under a machine draws with the machine's own links added: a Join's ends run to its
// middle, and its middle takes from both ends.
function beltView(st, k) {
  const b = st.belts[k], mid = E.machineAt(st, k);
  if (mid == null || st.machines[mid].id !== 'join') return b;
  const ends = E.ENDS[st.machines[mid].axis];
  return mid === k ? { ins: ends, outs: b.outs } : { ins: b.ins, outs: [E.sideTo(k, mid)] };
}
function shapeOf(k, st = S) {
  const b = beltView(st, k), links = E.linksOf(b);
  if (links.length >= 3) return { junction: 'junction-' + E.SIDES.filter((s) => links.includes(s)).join('') };
  let travelIn, travelOut, still = false;
  if (b.ins.length === 1 && b.outs.length === 1) { travelIn = E.OPP[b.ins[0]]; travelOut = b.outs[0]; }
  else if (links.length === 2) { travelIn = E.OPP[links[0]]; travelOut = links[1]; still = true; }   // two ins or two outs
  else if (b.ins.length === 1) return { id: 'belt-end-e', dir: RUN[E.OPP[b.ins[0]]] };                   // a loose end
  else if (b.outs.length === 1) return { id: 'belt-start-e', dir: RUN[b.outs[0]] };                       // belt with nothing feeding it
  else return { id: 'belt-straight-e', dir: 'S', still: true };
  if (travelIn === travelOut) return { id: 'belt-straight-e', dir: RUN[travelOut], still };
  if (travelIn === E.OPP[travelOut]) return { id: 'belt-straight-e', dir: RUN[travelOut], still: true };
  const [id, dir] = CORNER[`${NAME[travelIn]}:${NAME[travelOut]}`];
  return { id, dir, still };
}
const S2 = cell / 256;                                    // belt kit pixels per tile
const [RX, RY] = beltInfo.root, [FW, FH] = beltInfo.frameSize;
function beltTile(k, at, t, st = S) {
  const sh = shapeOf(k, st);
  if (sh.junction) {
    const im = img(BELT_ART[sh.junction]);
    if (ready(im)) ctx.drawImage(im, at.x - RX * S2, at.y - RY * S2, FW * S2, FH * S2);
    junctionDecks(k, at, t, st);
    return;
  }
  const e = beltInfo.shapes[sh.id][sh.dir];
  const body = img(BELT_ART[e.body.slice(0, -4)]);
  if (ready(body)) ctx.drawImage(body, at.x - RX * S2, at.y - RY * S2, FW * S2, FH * S2);
  const d = e.deck, deck = img(BELT_ART[d.image.slice(0, -4)]);
  if (ready(deck)) {
    const i = sh.still ? 0 : Math.floor(t * beltInfo.fps) % beltInfo.frames, f = ((d.shift + (d.reverse ? -i : i)) % beltInfo.frames + beltInfo.frames) % beltInfo.frames;
    const [w, h] = d.size;
    ctx.drawImage(deck, (f % beltInfo.columns) * w, Math.floor(f / beltInfo.columns) * h, w, h, at.x + (d.at[0] - RX) * S2, at.y + (d.at[1] - RY) * S2, w * S2, h * S2);
  }
  for (const p of Object.keys(e.lips)) {
    const im = img(BELT_ART[e.lips[p].slice(0, -4)]);
    if (ready(im)) ctx.drawImage(im, at.x - RX * S2, at.y - RY * S2, FW * S2, FH * S2);
  }
}
// A junction (user, 2026-12-19): each linked side shows the ordinary moving belt deck,
// running the way that side runs, cut to its share of the tile. Shares meet at the centre;
// seams run from there to the corners between two links and to the middle of a closed side,
// which its two neighbours split.
const JQ = 0.35, JH = 0.63 * 0.7;                       // deck half width (to the rails), deck height on screen
const TURN = { N: (x, y) => [x, y], S: (x, y) => [-x, -y], E: (x, y) => [y, -x], W: (x, y) => [-y, x] };
const RIGHT = { N: 'E', E: 'S', S: 'W', W: 'N' }, LEFT = { N: 'W', E: 'N', S: 'E', W: 'S' };
function junctionDecks(k, at, t, st) {
  const b = beltView(st, k), links = E.linksOf(b), cy = at.y - JH * cell;
  const P = (lx, ly) => [at.x + lx * cell, cy - ly * cell];
  for (const e of links) {
    const travel = b.ins.includes(e) ? E.OPP[e] : e;
    const poly = [[0, 0], ...(links.includes(RIGHT[e]) ? [] : [[JQ, 0]]), [JQ, JQ], [JQ, 0.52], [-JQ, 0.52], [-JQ, JQ], ...(links.includes(LEFT[e]) ? [] : [[-JQ, 0]])];
    const sh = beltInfo.shapes['belt-straight-e'][RUN[travel]], d = sh.deck, deck = img(BELT_ART[d.image.slice(0, -4)]);
    if (!ready(deck)) continue;
    ctx.save(); ctx.beginPath();
    poly.forEach(([x, y], i) => { const [sx, sy] = P(...TURN[e](x, y)); i ? ctx.lineTo(sx, sy) : ctx.moveTo(sx, sy); });
    ctx.closePath(); ctx.clip();
    const i = st === S ? Math.floor(t * beltInfo.fps) % beltInfo.frames : 0, f = ((d.shift + (d.reverse ? -i : i)) % beltInfo.frames + beltInfo.frames) % beltInfo.frames;
    const [w, h] = d.size;
    ctx.drawImage(deck, (f % beltInfo.columns) * w, Math.floor(f / beltInfo.columns) * h, w, h, at.x + (d.at[0] - RX) * S2, at.y + (d.at[1] - RY) * S2, w * S2, h * S2);
    ctx.restore();
  }
  const ends = [];
  for (const [v, hz] of [['N', 'E'], ['N', 'W'], ['S', 'E'], ['S', 'W']]) if (links.includes(v) && links.includes(hz)) ends.push([hz === 'E' ? JQ : -JQ, v === 'N' ? JQ : -JQ]);
  for (const e of E.SIDES) if (!links.includes(e)) ends.push(TURN[e](0, JQ));
  ctx.save(); ctx.strokeStyle = 'rgba(12,14,18,.85)'; ctx.lineWidth = 1.6; ctx.lineCap = 'round';
  for (const [x, y] of ends) { ctx.beginPath(); ctx.moveTo(...P(0, 0)); ctx.lineTo(...P(x, y)); ctx.stroke(); }
  ctx.restore();
}
// ---------------------------------------------------------------- drawing helpers
function sprite(id, at, { t = 0 } = {}) {
  ctx.save(); ctx.globalAlpha *= dimmer;
  const o = manifest.objects[id], c = Object.values(o.clips)[0], d = c.directions.S || Object.values(c.directions)[0];
  const im = img(files[`../../../godot/assets/catalog/${d.image}`]); if (!ready(im)) return;
  const k = cell / manifest.cellSize, frameSize = d.frameSize || o.frameSize, root = d.root || o.root;
  const cols = d.columns || 1, rows = d.rows || 1, atlas = d.atlasSize || [im.naturalWidth, im.naturalHeight];
  const fw = atlas[0] / cols, fh = atlas[1] / rows;
  const frame = c.static || !c.frames ? 0 : Math.floor(t * (c.fps || 12)) % c.frames;
  ctx.drawImage(im, (frame % cols) * fw, Math.floor(frame / cols) * fh, fw, fh, at.x - root[0] * k, at.y - root[1] * k, frameSize[0] * k, frameSize[1] * k);
  ctx.restore();
}
function kit(id, at, alpha = 1, grow = 1) {
  const im = img(KIT[id]); if (!ready(im)) return;
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')];
  const k = cell / kitInfo.cellSize * grow, [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  ctx.save(); ctx.globalAlpha = alpha * dimmer; ctx.drawImage(im, at.x - rx * k, at.y - ry * k, fw * k, fh * k); ctx.restore();
}
// Food on its paper, or on a coloured plate: bigger there, so a plated dish stands out. A set no recipe allows is ruined. One raw or seared ingredient
// lies loose on its paper, with any add-on on top; more stack in z order, each lifted by what is
// under it.
const HEIGHT = { ...kit101.heights, ...kit104.heights, ...kit94.heights };
const LOOSE = { salmon: 0.075, 'salmon.sear': 0.075, tuna: 0.075, rice: 0.1, egg: 0.12, eel: 0.09, 'eel.sear': 0.09, squid: 0.09, budai: 0.09 };   // how high an add-on sits on a plate of one
const isAddOn = (tok) => !!B.ingredients[E.itemOf(tok)].addOn;
const PLATED = 1.25;
function plateAt(on, at, alpha = 1, plate = null, t = performance.now() / 1000) {
  const p = { x: at.x, y: at.y - DECK };
  if (E.ruined(on)) { kit('plate-ruined-S', p, alpha); return fumes(p, alpha, t); }
  if (plate != null) {
    let up = 0;
    kit(`plate-${B.plates[plate].id}-S`, p, alpha);
    for (const i of on) { kit(`stack-${i}-S`, { x: p.x, y: p.y - up * 0.7 * cell }, alpha, PLATED); up += HEIGHT[i] * PLATED; }
    return glints(p, plate, alpha, t);
  }
  const first = `paper-${on[0]}-S`, alone = on.filter((i) => !isAddOn(i)).length === 1 && KIT[first];
  let up = 0;
  kit(alone ? first : 'stack-paper-S', p, alpha);
  on.forEach((i, n) => {
    if (alone && !n) { up = LOOSE[i]; return; }
    kit(`stack-${i}-S`, { x: p.x, y: p.y - up * 0.7 * cell }, alpha); up += HEIGHT[i];
  });
}
// A four-point star, the one sparkle shape.
function star(x, y, r, color, turn = 0) {
  ctx.save(); ctx.translate(x, y); ctx.rotate(turn); ctx.beginPath();
  for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4, q = i % 2 ? r * 0.26 : r; ctx.lineTo(Math.cos(a) * q, Math.sin(a) * q); }
  ctx.closePath(); ctx.fillStyle = color; ctx.strokeStyle = 'rgba(110,62,10,.55)'; ctx.lineWidth = Math.max(0.6, r * 0.14); ctx.stroke(); ctx.fill(); ctx.restore();
}
// A plated dish glints on its rim: the better the plate, the more often.
const SPOTS = [[0.24, -0.15], [-0.25, 0.09], [0.1, 0.19], [-0.17, -0.17], [0.28, 0.05]];
const calm = matchMedia('(prefers-reduced-motion: reduce)'), still = { on: false, get matches() { return calm.matches || this.on; } };
function glints(p, plate, alpha, t) {
  ctx.save(); ctx.globalAlpha = alpha * dimmer;
  for (let i = 0; i <= Math.min(4, plate + 1); i++) {
    const f = still.matches ? 0.5 : (t * 0.6 + i * 0.37 + p.x * 0.003) % 1, s = f < 0.5 ? Math.sin(f * 2 * Math.PI) : still.matches ? 0.7 : 0;
    if (s > 0.05) star(p.x + SPOTS[i][0] * cell, p.y + SPOTS[i][1] * cell, (0.09 + 0.008 * plate) * cell * s, plate === 4 ? '#ffe08a' : '#ffffff', f * 0.6);
  }
  ctx.restore();
}
// The reveal: rays and stars fly out as the Plater's dome lifts off the plate.
let bursts = [];
const BURST = 1.1;
function burstItems(now) {
  bursts = bursts.filter((b) => now - b.at < BURST * 1000);
  return bursts.map((b) => { const [x, y] = E.xy(b.tile), at = base(x, y); return { y: N, order: 9, draw: () => faded(() => burst({ x: at.x, y: at.y - DECK }, b.plate, (now - b.at) / 1000 / BURST)) }; });
}
function burst(p, plate, f) {
  const out = 1 - (1 - f) ** 3, n = 7 + plate, gold = ['#fff3c4', '#ffe27a', '#ffd15a', '#ffe27a', '#ffc83a'][plate];
  ctx.save(); ctx.globalAlpha = dimmer * (1 - f);
  const g = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, 0.75 * cell); g.addColorStop(0, 'rgba(255,240,180,.95)'); g.addColorStop(1, 'rgba(255,215,90,0)');
  ctx.fillStyle = g; ctx.beginPath(); ctx.arc(p.x, p.y, 0.75 * cell, 0, Math.PI * 2); ctx.fill();
  ctx.globalAlpha = dimmer * Math.min(1, 2.2 * (1 - f));
  if (still.matches) { ctx.restore(); return; }
  for (let i = 0; i < n; i++) {
    const a = i / n * Math.PI * 2 + 0.3, r = (0.35 + (0.62 + 0.07 * plate) * out * (i % 2 ? 0.75 : 1)) * cell;
    star(p.x + Math.cos(a) * r, p.y + Math.sin(a) * r * 0.85, (i % 2 ? 0.13 : 0.2 + 0.015 * plate) * cell * (1 - f * 0.6), i % 2 ? '#ffffff' : gold, f * 1.4 + i);
  }
  ctx.restore();
}
// Two or three wavy wisps rising off a ruined plate.
function fumes(p, alpha, t) {
  ctx.save(); ctx.lineCap = 'round';
  for (let i = 0; i < 3; i++) {
    const f = (t * 0.55 + i / 3) % 1, x = p.x + (i - 1) * 0.12 * cell, y = p.y - (0.12 + f * 0.34) * cell;
    ctx.globalAlpha = alpha * dimmer * Math.sin(f * Math.PI);
    ctx.beginPath();
    for (let j = 0; j <= 8; j++) { const yy = y - j * 0.022 * cell, xx = x + Math.sin(j * 0.9 + t * 3 + i * 2) * 0.03 * cell; j ? ctx.lineTo(xx, yy) : ctx.moveTo(xx, yy); }
    ctx.strokeStyle = '#3b2a45'; ctx.lineWidth = 4.4; ctx.stroke();
    ctx.strokeStyle = '#d3e05c'; ctx.lineWidth = 2.4; ctx.stroke();
  }
  ctx.restore();
}

// ---------------------------------------------------------------- the Bin
// One can, the same from every side, in place of its tile's belt. A plate slides off the
// belt over the rim, then drops: it shrinks and darkens as it sinks, and the can bumps.
// Every side a belt feeds has a chute clamped over the rim; no chute, no connection.
const chutes = (st, mid) => st.belts[mid]?.ins || [];
const DROP = 0.34;                                       // seconds from the rim to the bottom
function binItems(st, mid, alpha = 1, now = 0) {
  const [x, y] = E.xy(mid), at = base(x, y);
  let squash = 0;
  for (const b of binning) if (b.tile === mid) { const e = (now - b.at) / 1000 - B.tickSeconds - DROP * 0.6; if (e > 0 && e < 0.26) squash = Math.max(squash, Math.sin(e / 0.26 * Math.PI)); }
  return [{ y, order: 1, draw: () => { ctx.save(); ctx.translate(at.x, at.y + 0.36 * cell); ctx.scale(1 + 0.05 * squash, 1 - 0.06 * squash); ctx.translate(-at.x, -at.y - 0.36 * cell); kit('bin-S', at, alpha); ctx.restore();
    // The chutes belong to the belts, so they stay still while the can bumps.
    for (const s of ['N', 'W', 'E', 'S']) if (chutes(st, mid).includes(s)) kit(`bin-chute-${s}`, at, alpha); } }];
}
function binnedItems(now) {
  binning = binning.filter((b) => now - b.at < (B.tickSeconds + DROP + 0.3) * 1000);
  return binning.map((b) => {
    const e = (now - b.at) / 1000, f = Math.min(1, e / B.tickSeconds), to = base(...E.xy(b.tile));
    const from = b.from.startsWith('wall:') ? wallPoint(b.tile, b.from.slice(5)) : base(...E.xy(b.from));
    const s = f * f * (3 - 2 * f), at = { x: from.x + (to.x - from.x) * s, y: from.y + (to.y - from.y) * s };
    const d = Math.max(0, Math.min(1, (e - B.tickSeconds) / DROP)), g = d * d;
    if (d >= 1) return null;
    return { y: Math.max(E.xy(b.tile)[1], Math.round((at.y - origin.y) / cell - 0.5)), order: 2, draw: () => faded(() => {
      if (!d) return plateAt(b.on, at, 1, b.plate);
      const p = { x: at.x, y: at.y - DECK + g * 0.2 * cell };           // the drop, foreshortened
      ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(g * 0.5); ctx.scale(1 - 0.35 * g, 1 - 0.35 * g); ctx.translate(-p.x, -p.y);
      plateAt(b.on, { x: p.x, y: p.y + DECK }, 1 - g * g, b.plate); ctx.restore();
    }) };
  }).filter(Boolean);
}
const machineItems = (st, mid, alpha = 1, now = 0) => { const { id } = st.machines[mid]; return id === 'bin' ? binItems(st, mid, alpha, now) : id === 'join' ? joinItems(st, mid, alpha) : stationItems(st, mid, alpha); };

// ---------------------------------------------------------------- the stations
// The work tile is built of the Join's pieces: steel block, amber rails on the open sides no
// belt uses yet, posts at the corners clear of the body. The body stands on its own floor
// beside it, and what works on the plate hangs over it.
const PRESS_WAY = { ES: 'S', NE: 'E', WN: 'N', SW: 'W' };
const REST = { wasabi: 0.2, press: 0.12, plater: 0.3 };               // how far up a tool waits, from where it is modelled
// How far through a job, in ticks: 0..1 the plate slides in, 1..3 the work.
const jobAt = (st, mid) => { const w = st.machines[mid].work; return w ? st.tick - w.began + beat : -1; };
const SWAP = { plater: 1.7, wasabi: 1.7, roe: 2.0, press: 1.5, sear: 1.9 };   // when the plate changes
function toolUp(st, mid) {
  const { id } = st.machines[mid], e = jobAt(st, mid), rest = REST[id];
  if (e < 0) return rest;
  if (id === 'plater') return rest * (1 - smooth((e - 0.75) / 0.5) + smooth((e - 2.05) / 0.6)) + (e > 1.3 && e < 2 ? Math.abs(Math.sin(e * 12)) * 0.025 : 0);
  if (e < 1) return rest;
  if (id === 'wasabi') return rest * (1 - smooth((e - 1) / 0.6) + smooth((e - 2) / 0.8)) + 0.03;
  const down = Math.min(1, Math.max(0, (e - 1) / 0.45)), up = smooth((e - 2.2) / 0.75);     // the Press falls, holds, lifts
  return rest - (rest + 0.18) * (down * down - up);
}
function stationItems(st, mid, alpha = 1) {
  const m = st.machines[mid], [x, y] = E.xy(mid), at = base(x, y), links = E.linksOf(st.belts[mid]), free = E.freeSides(m.axis), FC = kit101.frameCorner;
  const body = E.bodyOf(mid, m.axis), front = Math.max(y, ...body.map((k) => E.xy(k)[1])), out = [];
  const add = (yy, order, id, p = at, dy = 0) => out.push({ y: yy, order, draw: () => kit(id, { x: p.x, y: p.y - (typeof dy === 'function' ? dy() : dy) * 0.7 * cell }, alpha) });
  add(y, -0.5, 'join-base-S');
  for (const s of free) if (!links.includes(s)) { if (s === 'S') add(y, 2.5, 'join-skirt-S'); add(y, { N: 0.3, W: 0.4, E: 0.4, S: 2.5 }[s], `join-rail-${s}`); }
  if (m.id === 'plater') {
    add(y, 1, 'join-frame-back-S'); add(y, 3, `plater-dome-${B.plates[m.level].id}-S`, at, () => toolUp(st, mid)); add(y, 3.2, 'join-frame-front-S');
    return out;
  }
  if (m.id === 'wasabi') {
    add(y, 1, 'join-frame-back-S'); add(y, 3, 'wasabi-tool-S', at, () => toolUp(st, mid)); add(y, 2.9, 'wasabi-bar-S'); add(y, 3.2, 'join-frame-front-S');
    return out;
  }
  for (const v of ['N', 'S']) for (const h of ['W', 'E']) if (free.includes(v) && free.includes(h)) add(y, v === 'N' ? 0.5 : 2.6, v === 'N' ? 'join-post-back-S' : 'join-post-S', base(x + (h === 'W' ? -FC : FC), y + (v === 'N' ? -FC : FC)));
  const tile = (k) => [E.xy(k)[1], base(...E.xy(k))];
  if (m.id === 'press') {
    const way = PRESS_WAY[m.axis], [a, b, tower] = body.map(tile);
    add(a[0], 1, `press-side-a-${way}`, a[1]); add(b[0], 1, `press-side-b-${way}`, b[1]); add(tower[0], 1.1, 'press-tower-S', tower[1]);
    add(front, 3.3, 'press-tool-S', at, () => toolUp(st, mid)); add(front, 3.4, `press-arm-${way}`);
    return out;
  }
  const [by, bp] = tile(body[0]);
  add(by, 1, `${m.id}-body-S`, bp);
  if (m.id === 'sear') out.push({ y: front, order: 3.3, draw: () => flame(at, jobAt(st, mid), alpha) });
  if (m.id === 'roe') out.push({ y: front, order: 3.5, draw: () => pour(at, m.axis, jobAt(st, mid), alpha) });
  add(front, 3.4, `${m.id}-arm-${m.axis}`);
  return out;
}
// The Sear's flame: tongues from the burner down onto the plate, and their glow on the belt.
function flame(at, e, alpha) {
  const on = smooth((e - 1) / 0.25) * (1 - smooth((e - 2.6) / 0.3)); if (e < 1 || on <= 0) return;
  const top = at.y - 1.15 * 0.7 * cell, low = at.y - DECK - 0.02 * cell, t = performance.now() / 1000;
  ctx.save(); ctx.globalAlpha = alpha * dimmer * on;
  const g = ctx.createRadialGradient(at.x, low, 0, at.x, low, 0.42 * cell);
  g.addColorStop(0, 'rgba(255,190,70,.75)'); g.addColorStop(1, 'rgba(255,120,30,0)');
  ctx.fillStyle = g; ctx.beginPath(); ctx.arc(at.x, low, 0.42 * cell, 0, Math.PI * 2); ctx.fill();
  for (const [color, wide, reach] of [['#ff7a1f', 0.075, 1], ['#ffc23a', 0.05, 0.86], ['#fff3c0', 0.026, 0.62]]) {
    ctx.fillStyle = color;
    for (let i = -2; i <= 2; i++) {
      const lick = 0.86 + 0.16 * Math.sin(t * 21 + i * 1.9), x0 = at.x + i * 0.05 * cell, x1 = at.x + i * 0.085 * cell + Math.sin(t * 15 + i) * 0.012 * cell, y1 = top + (low - top + 0.06 * cell) * reach * lick * on, w = wide * cell;
      ctx.beginPath(); ctx.moveTo(x0 - w * 0.5, top); ctx.quadraticCurveTo(x1 - w * 1.3, top + (y1 - top) * 0.65, x1, y1); ctx.quadraticCurveTo(x1 + w * 1.3, top + (y1 - top) * 0.65, x0 + w * 0.5, top); ctx.fill();
    }
  }
  ctx.restore();
}
// Roe rolling off the spout onto the plate.
function pour(at, side, e, alpha) {
  if (e < 1 || e > 2.75) return;
  const [dx, dy] = E.VEC[side];
  ctx.save(); ctx.globalAlpha = alpha * dimmer;
  for (let i = 0; i < 12; i++) {
    const f = (e - 1 - i * 0.1) / 0.5; if (f < 0 || f > 1) continue;
    const far = 0.32 * (1 - f), z = 0.95 + 0.1 * f - 0.24 * f * f, j = ((i * 7) % 5 - 2) * 0.026;
    const x = at.x + (dx * far + (dy ? j : 0)) * cell, y = at.y + (dy * far + (dx ? j : 0) - z * 0.7) * cell;
    ctx.beginPath(); ctx.arc(x, y, 0.036 * cell, 0, Math.PI * 2); ctx.fillStyle = '#f2541b'; ctx.fill();
    ctx.beginPath(); ctx.arc(x - 0.01 * cell, y - 0.012 * cell, 0.013 * cell, 0, Math.PI * 2); ctx.fillStyle = '#ffc08a'; ctx.fill();
  }
  ctx.restore();
}
// A plate a station is working on: it changes part way through, the Sear's little by little.
function platedAt(k, p, at, grow) {
  const m = S.machines[k], w = m?.work; if (!w || m.id === 'join') return plateAt(p.on, at, grow, p.plate);
  const e = jobAt(S, k);
  if (m.id !== 'sear' || E.ruined(w.on)) return plateAt(e < SWAP[m.id] ? w.was : w.on, at, grow, e < SWAP[m.id] ? null : w.plate);
  plateAt(w.was, at, grow);
  if (e > 1.2) plateAt(w.on, at, smooth((e - 1.2) / 1.3));
}

// ---------------------------------------------------------------- the Join
// Its pieces as draw items, so plates pass between them: a steel block under each belt
// tile, an amber rail on every side no belt uses, a post at each corner, and over the
// middle a ring on four posts with the cover inside it.
const CORNERS = { h: [[-1, -1, -1], [-1, 1, -1], [1, -1, 1], [1, 1, 1]], v: [[-1, -1, -1], [1, -1, -1], [-1, 1, 1], [1, 1, 1]] };  // x side, y side, which end
function joinItems(st, mid, alpha = 1) {
  const m = st.machines[mid], out = [], [mx, my] = E.xy(mid), FC = kit101.frameCorner;
  for (const k of E.blockOf(mid, m.axis)) {
    const [x, y] = E.xy(k), at = base(x, y), links = E.linksOf(beltView(st, k));
    out.push({ y, order: -0.5, draw: () => kit('join-base-S', at, alpha) });
    for (const s of E.SIDES) if (!links.includes(s)) out.push({ y, order: { N: 0.3, W: 0.4, E: 0.4, S: 2.5 }[s], draw: () => { if (s === 'S') kit('join-skirt-S', at, alpha); kit(`join-rail-${s}`, at, alpha); } });
  }
  for (const [sx, sy, end] of CORNERS[m.axis]) {
    const ex = mx + (m.axis === 'h' ? end : 0), ey = my + (m.axis === 'v' ? end : 0);
    out.push({ y: ey, order: sy < 0 ? 0.5 : 2.6, draw: () => kit(sy < 0 ? 'join-post-back-S' : 'join-post-S', base(ex + sx * FC, ey + sy * FC), alpha) });
  }
  const at = base(mx, my);
  out.push({ y: my, order: 1, draw: () => kit('join-frame-back-S', at, alpha) });
  out.push({ y: my, order: 3, draw: () => { const c = coverAt(st, mid); kit('join-cover-S', { x: at.x + c.x * cell, y: at.y - c.up * 0.7 * cell }, alpha); } });
  out.push({ y: my, order: 3.2, draw: () => kit('join-frame-front-S', at, alpha) });
  return out;
}
// The cover waits up in the ring, drops over the two plates once they meet, rattles while
// the Join works, and lifts off the merged plate.
let beat = 0;                                            // how far through this tick, 0..1
const smooth = (f) => { f = Math.max(0, Math.min(1, f)); return f * f * (3 - 2 * f); };
function coverAt(st, mid) {
  const m = st.machines[mid], p = st.plates[mid], UP = kit101.coverLift;
  if (m.work) {
    const e = st.tick - m.work.began + beat;             // ticks into the job
    const down = smooth((e - 0.55) / 0.4), busy = e > 1 ? 1 : 0;
    return { up: UP * (1 - down) + busy * Math.abs(Math.sin(e * 9)) * 0.035, x: busy * Math.sin(e * 23) * 0.012 };
  }
  if (p && p.made === st.tick) return { up: UP * smooth(beat / 0.6), x: 0 };
  return { up: UP, x: 0 };
}
// The two plates sliding in under the cover.
function workItems(mid) {
  const m = S.machines[mid]; if (!m.work || m.id !== 'join') return [];
  const e = S.tick - m.work.began + beat, [mx, my] = E.xy(mid), f = smooth(e / 0.9);
  if (e > 1) return [];
  return E.ENDS[m.axis].map((s, i) => { const [dx, dy] = E.VEC[s], far = 1 - f * 0.88;
    return { y: Math.round(my + dy * far), order: 2, draw: () => faded(() => plateAt(i ? m.work.b : m.work.a, base(mx + dx * far, my + dy * far))) }; });
}
// Tint whatever `fn` draws, on the spare canvas.
function tinted(fn, color, amount) {
  const keep = ctx;
  gctx.setTransform(scale, 0, 0, scale, 0, 0); gctx.clearRect(0, 0, 390, 844);
  ctx = gctx; fn(); ctx = keep;
  gctx.save(); gctx.globalCompositeOperation = 'source-atop'; gctx.globalAlpha = amount; gctx.fillStyle = color; gctx.fillRect(0, 0, 390, 844); gctx.restore();
}
// Where the machine under the finger would stand: its pieces and belt as they would be.
function dropGhost(t) {
  if (!drag?.at) return;
  let H = { ...structuredClone(S), cash: Infinity };
  const r = !drag.ok ? null : drag.from ? E.moveMachine(H, drag.from, drag.at, drag.axis) : E.placeMachine(H, drag.id, drag.at, drag.axis);
  if (!r?.ok) { H = { ...H, belts: {}, plates: {}, machines: { [drag.at]: { id: drag.id, axis: drag.axis, work: null } } }; for (const k of E.blockOf(drag.at, drag.axis)) H.belts[k] = { ins: [], outs: [], turn: 0, take: 0 }; }
  H.machines[drag.at].work = null;
  const belts = E.blockOf(drag.at, drag.axis).filter((k) => H.belts[k]); H.plates = {};
  tinted(() => {
    const items = machineItems(H, drag.at);
    if (drag.id !== 'bin') for (const k of belts) items.push({ y: E.xy(k)[1], order: 0, draw: () => beltTile(k, base(...E.xy(k)), 0, H) });
    items.sort((a, b) => a.y - b.y || a.order - b.order); for (const it of items) it.draw();
  }, drag.ok ? TINT.build : '#d81f34', drag.ok ? 0.32 : 0.7);
  ctx.save(); ctx.globalAlpha = 0.86 + 0.08 * Math.sin(t * 4); ctx.drawImage(gcv, 0, 0, 390, 844); ctx.restore();
}
// A plate's point on screen: between the tile it came from and the one it is on.
function wallPoint(k, side, f = 0.62) { const b = base(...E.xy(k)), [dx, dy] = E.VEC[side]; return { x: b.x + dx * f * cell, y: b.y + dy * f * cell }; }
function platePoint(k, p, q) {
  const to = base(...E.xy(k));
  const from = typeof p.from === 'string' && p.from.startsWith('wall:') ? wallPoint(k, p.from.slice(5)) : base(...E.xy(p.from || k));
  return { x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q };
}

// ---------------------------------------------------------------- frame
// While building, everything but belt and connectors fades back (eased in and out).
let dimmer = 1, dimNow = 1;
const DIM = 0.38;
function faded(fn) { const keep = dimmer; dimmer = dimNow; fn(); dimmer = keep; }
let lastT = 0;
function frame(now) {
  requestAnimationFrame(frame);
  const t = now / 1000, dt = Math.min(0.25, lastT ? t - lastT : 0); lastT = t;
  if (parent === window) advance(dt);
  if (!visible) return;
  const kt = clock / 1000;                               // the kitchen's own time: everything the line does runs on it
  const q = Math.min(1, acc / B.tickSeconds), eased = q * q * (3 - 2 * q);
  beat = q;
  dimNow += ((open ? DIM : 1) - dimNow) * Math.min(1, dt * 10);

  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.fillStyle = NIGHT; ctx.fillRect(0, 0, 390, 844);
  faded(() => { for (let y = N - 1; y <= N + Math.ceil(STREET); y++) for (let x = -1; x <= N; x++) kit('boardwalk-S', base(x, y)); });
  const fadeTop = origin.y + (N + STREET - 1.1) * cell, fadeEnd = origin.y + (N + STREET + 0.2) * cell;
  const fade = ctx.createLinearGradient(0, fadeTop, 0, fadeEnd);
  fade.addColorStop(0, 'rgba(21,27,60,0)'); fade.addColorStop(1, NIGHT);
  ctx.fillStyle = fade; ctx.fillRect(0, fadeTop, 390, 844 - fadeTop);
  faded(() => {
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) kit('floor-S', base(x, y));
    for (let x = -1; x <= N; x++) { sprite('backdrop-wall', base(x, -0.5)); kit('north-wall-S', base(x, -0.5)); }
  });

  const items = [], loose = new Set(E.looseEnds(S));
  for (const k of Object.keys(S.belts)) { if (E.isBin(S, k) && drag?.from !== k) continue; const [x, y] = E.xy(k); items.push({ y, order: 0, draw: () => beltTile(k, base(x, y), kt) }); }
  for (const mid of Object.keys(S.machines)) {
    const ghosted = drag?.from === mid ? 0.3 : 1;
    items.push(...machineItems(S, mid, ghosted, clock), ...workItems(mid));
    if (open && !drag) for (const s of E.endsOf(S.machines[mid].axis)) {   // an end no belt feeds asks for one
      const k = E.step(mid, s), at = base(...E.xy(k));
      if (!S.belts[k].ins.length) items.push({ y: E.xy(k)[1], order: 2.2, draw: () => drift({ x: at.x - 0.33 * cell, y: at.y - DECK - 0.33 * cell, w: 0.66 * cell, h: 0.66 * cell }, E.OPP[s], t) });
    }
  }
  if (typeof active === 'string' && !S.belts[active]) active = null;
  for (const g of currentGhosts()) {
    if (g.kind === 'outlet') { const c = g.to; items.push({ y: c.wall === 'N' ? -1 : c.wall === 'S' ? N : c.at, order: 4.6, draw: () => beckon(hatchAt(c.wall, c.at), t) }); continue; }
    items.push({ y: E.xy(g.to)[1], order: 1.5, draw: () => ghost(g, t) });
  }
  for (const [k, p] of Object.entries(S.plates)) {
    const at = platePoint(k, p, eased), row = (at.y - origin.y) / cell - 0.5;
    const grow = p.born === S.tick && !p.made ? Math.min(1, q * 1.6) : 1;
    items.push({ y: Math.round(row), order: 2, draw: () => faded(() => { streaks(k, p, at); platedAt(k, p, at, grow); }) });
  }
  for (const [k, m] of Object.entries(S.machines)) if (m.work?.plate != null && jobAt(S, k) > 2.15 && m.shone !== m.work.began) { m.shone = m.work.began; bursts.push({ tile: k, plate: m.work.plate, at: now }); }
  items.push(...binnedItems(clock), ...burstItems(now));
  for (const d of departing) {
    const from = base(...E.xy(d.tile)), to = wallPoint(d.tile, d.side, 0.75);
    const at = { x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased };
    if (q < 1) items.push({ y: E.xy(d.tile)[1], order: 2, draw: () => faded(() => plateAt(d.on, at, 1 - q * 0.6, d.plate)) });
  }
  for (let y = 0; y < N; y++) for (const side of ['W', 'E']) {
    const at = { x: side === 'W' ? westX : eastX, y: base(0, y).y };
    items.push({ y, order: 4, draw: () => faded(() => kit(y % 2 ? 'wall-E' : 'wall-post-E', at)) });
  }
  const southHatch = (x) => S.connectors.some((c) => c.wall === 'S' && c.at === x);
  for (let x = 0; x < N; x++) if (!southHatch(x)) items.push({ y: N, order: 4, draw: () => faded(() => kit(x % 2 ? 'wall-S' : 'wall-post-S', base(x, SOUTH))) });
  items.push({ y: N, order: 4, draw: () => faded(() => { kit('corner-S', { x: westX, y: base(0, SOUTH).y }); kit('corner-S', { x: eastX, y: base(0, SOUTH).y }); }) });
  for (const c of S.connectors) {
    const y = c.wall === 'N' ? -1 : c.wall === 'S' ? N : c.at, at = hatchAt(c.wall, c.at);
    const kind = c.kind === 'in' ? 'in' : c.mode === 'serve' ? 'out' : 'clear';
    items.push({ y, order: 4.5, draw: () => {
      kit(`hatch-${kind}-${FACE[c.wall]}`, at);
      if (c.kind === 'in' && c.item) plateAt([c.item], { x: at.x, y: at.y + DECK - 0.24 * cell }, 1);
      carets(c, `hatch-${kind}-${FACE[c.wall]}`, at, kt);
      if (pickerFor === c || active === c) ring(at);
    } });
  }
  items.sort((a, b) => a.y - b.y || a.order - b.order);
  for (const it of items) it.draw();
  heatOver(t, dt); renderRush();

  if (drag) dropGhost(t);
  else if (typeof active === 'string') selected(active, t);
  // Loose ends: a red warning bubble over the tile, bobbing.
  for (const k of loose) {
    if (open && k === active) continue;            // the active end is being built on
    const b = base(...E.xy(k)), bob = Math.sin(t * 3 + b.x) * 2, high = (S.machines[k] ? 1.55 : 1.25) * cell;
    const w = img(ALERT), g = img(WARN);
    if (ready(w)) ctx.drawImage(w, b.x - 15, b.y - high + bob - 16, 30, 32);
    if (ready(g)) ctx.drawImage(g, b.x - 9, b.y - high + bob - 12, 18, 18);
  }
}
function ring(at, color = '#6fe0ff', t = null) {
  ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = 3; ctx.shadowColor = color; ctx.shadowBlur = 8;
  if (t != null) ctx.globalAlpha = 0.65 + 0.35 * Math.sin(t * 4);
  ctx.beginPath(); ctx.ellipse(at.x, at.y - 0.25 * cell, 0.55 * cell, 0.42 * cell, 0, 0, Math.PI * 2); ctx.stroke(); ctx.restore();
}
// ---------------------------------------------------------------- ghosts
// Build mode: the active head (a tile or an inlet) shows tinted ghosts of what it can lay
// next. With nothing active, every unconnected inlet shows the ghost of its first tile.
const TINT = { build: '#6fe0ff', joint: '#ffc24a', outlet: '#6fe0ff' };
function currentGhosts() {
  if (!open || drag) return [];
  if (active != null) return E.ghostsOf(S, active).map((g) => ({ ...g, head: active }));
  return S.connectors.filter((c) => c.kind === 'in').flatMap((c) => E.ghostsOf(S, c).filter((g) => g.kind === 'build').map((g) => ({ ...g, head: c })));
}
const gcv = document.createElement('canvas'); gcv.width = 390 * scale; gcv.height = 844 * scale;
const gctx = gcv.getContext('2d');
// The tile as it would be after the tap, tinted: a new tile, or the joint on belt already there.
function ghost(g, t) {
  const H = { ...S, belts: structuredClone(S.belts), cash: Infinity };
  if (!E.draw(H, g.head, g.to).ok) return;
  const at = base(...E.xy(g.to)), keep = ctx, isBin = E.isBin(H, g.to), station = E.isStation(H, g.to), d = dimmer;
  gctx.setTransform(scale, 0, 0, scale, 0, 0); gctx.clearRect(0, 0, 390, 844);
  ctx = gctx; dimmer = 1; if (isBin) for (const it of binItems(H, g.to)) it.draw(); else { beltTile(g.to, at, 0, H); if (station) { H.machines = { ...H.machines, [g.to]: { ...H.machines[g.to], work: null } }; for (const it of stationItems(H, g.to).sort((a, b) => a.y - b.y || a.order - b.order)) if (it.order > -0.5) it.draw(); } } ctx = keep; dimmer = d;
  gctx.globalCompositeOperation = 'source-atop'; gctx.globalAlpha = 0.6; gctx.fillStyle = TINT[g.kind]; gctx.fillRect(0, 0, 390, 844);
  gctx.globalCompositeOperation = 'source-over'; gctx.globalAlpha = 1;
  ctx.save(); ctx.globalAlpha = 0.62 + 0.18 * Math.sin(t * 4); ctx.drawImage(gcv, 0, 0, 390, 844); ctx.restore();
}
// The active tile: a cyan outline round the whole belt piece (deck and front face),
// drawn over the scene so the tile in front never hides its lower edge.
function selected(k, t) {
  const m = S.machines[k], tiles = (m ? E.blockOf(k, m.axis) : [k]).map(E.xy), xs = tiles.map((p) => p[0]), ys = tiles.map((p) => p[1]);
  const a = base(Math.min(...xs), Math.min(...ys)), z = base(Math.max(...xs), Math.max(...ys)), high = HIGH[m?.id] || DECK / cell;
  const top = a.y - (high + 0.5) * cell, bottom = z.y + cell / 2;
  ctx.save(); ctx.strokeStyle = '#6fe0ff'; ctx.lineWidth = 3; ctx.shadowColor = '#6fe0ff'; ctx.shadowBlur = 10;
  ctx.globalAlpha = 0.8 + 0.2 * Math.sin(t * 4);
  ctx.beginPath(); ctx.roundRect(a.x - cell / 2, top, z.x - a.x + cell, bottom - top, 8); ctx.stroke(); ctx.restore();
}
const HIGH = { plater: 0.75, wasabi: 0.75, roe: 0.6, sear: 0.7, press: 0.85 };   // how far a station reaches up, for its outline and buttons
// An outlet the active tile can run into: a steady ring and one closing in on it, again and again.
function beckon(at, t) {
  const f = (t * 0.9) % 1, cy = at.y - 0.25 * cell;
  ctx.save(); ctx.strokeStyle = TINT.outlet; ctx.shadowColor = TINT.outlet; ctx.shadowBlur = 8;
  ctx.lineWidth = 3; ctx.beginPath(); ctx.ellipse(at.x, cy, 0.55 * cell, 0.42 * cell, 0, 0, Math.PI * 2); ctx.stroke();
  const k = 1 + 1.1 * (1 - f) * (1 - f);
  ctx.globalAlpha = Math.min(1, f * 3) * (1 - f * 0.3); ctx.lineWidth = 2.5;
  ctx.beginPath(); ctx.ellipse(at.x, cy, 0.55 * cell * k, 0.42 * cell * k, 0, 0, Math.PI * 2); ctx.stroke();
  ctx.restore();
}
// The glass on a hatch's top, found once per sprite from its pixels (the bright, saturated
// panel), as a box relative to the hatch's root on screen.
const glassBoxes = {};
function glassOf(id) {
  if (id in glassBoxes) return glassBoxes[id];
  const im = img(KIT[id]); if (!ready(im)) return null;
  const c = document.createElement('canvas'); c.width = im.naturalWidth; c.height = im.naturalHeight;
  const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(im, 0, 0);
  const d = g.getImageData(0, 0, c.width, c.height).data;
  // Only the top glass: the first band of glass rows from the top. The frame's top bar
  // separates it from the front pane below (side hatches show both).
  const glass = (x, y) => { const i = (y * c.width + x) * 4, hi = Math.max(d[i], d[i + 1], d[i + 2]), lo = Math.min(d[i], d[i + 1], d[i + 2]); return d[i + 3] > 200 && hi > 150 && hi - lo > 80; };
  let x0 = 1e9, y0 = -1, x1 = -1, y1 = -1;
  for (let y = 0; y < c.height; y++) {
    let n = 0, a = 1e9, b = -1;
    for (let x = 0; x < c.width; x++) if (glass(x, y)) { n++; a = Math.min(a, x); b = Math.max(b, x); }
    if (n > 3) { if (y0 < 0) y0 = y; y1 = y; x0 = Math.min(x0, a); x1 = Math.max(x1, b); }
    else if (y0 >= 0) break;
  }
  // Image pixels to kit frame pixels (the PNG may be stored at another size), then to screen.
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')], k = cell / kitInfo.cellSize, [rx, ry] = piece.root;
  const sx = piece.frameSize[0] / c.width, sy = piece.frameSize[1] / c.height;
  return (glassBoxes[id] = x1 < 0 ? null : { x0: (x0 * sx - rx) * k, y0: (y0 * sy - ry) * k, x1: ((x1 + 1) * sx - rx) * k, y1: ((y1 + 1) * sy - ry) * k });
}
// Carets drift across a hatch's top glass the way plates go: out into the room from an
// inlet, into the wall at an outlet. Clipped to the glass.
const SCREEN = { N: [0, -1], S: [0, 1], E: [1, 0], W: [-1, 0] };
function carets(c, id, at, t) {
  const box = glassOf(id); if (!box) return;
  const into = FACE[c.wall], dir = c.kind === 'in' ? into : E.OPP[into];
  drift({ x: at.x + box.x0, y: at.y + box.y0, w: box.x1 - box.x0, h: box.y1 - box.y0 }, dir, t);
}
function drift({ x: L, y: T, w: W, h: H }, dir, t) {
  const [dx, dy] = SCREEN[dir];
  const cx = L + W / 2, cy = T + H / 2, along = dx ? W : H, across = dx ? H : W;
  const w = Math.min(across * 0.22, along * 0.28), span = along / 2 + w;
  ctx.save(); ctx.beginPath(); ctx.rect(L, T, W, H); ctx.clip();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (let i = 0; i < 2; i++) {
    const f = (t * 0.7 + i / 2) % 1, o = (f - 0.5) * span * 2;
    const x = cx + dx * o, y = cy + dy * o;
    ctx.globalAlpha = 0.9 * Math.sin(f * Math.PI);
    ctx.beginPath();
    ctx.moveTo(x - dx * w - dy * w * 1.4, y - dy * w - dx * w * 1.4); ctx.lineTo(x + dx * w * 0.5, y + dy * w * 0.5); ctx.lineTo(x - dx * w + dy * w * 1.4, y - dy * w + dx * w * 1.4);
    ctx.strokeStyle = '#ffffff'; ctx.lineWidth = Math.max(2, w * 0.55); ctx.stroke();
  }
  ctx.restore();
}

// `dt` real seconds pass, drawn or not. A rush makes them more seconds of kitchen work.
let clock = 0, visible = parent === window;
function advance(dt) {
  const work = R.advance(rush, dt);
  clock += work * 1000; acc += work;
  while (acc >= B.tickSeconds) { acc -= B.tickSeconds; step(clock); }
}
function step(now) {
  const events = E.tick(S);
  for (const ev of events) if (ev.kind === 'binned') binning.push({ on: ev.on, plate: ev.plate, tile: ev.tile, from: ev.from, at: now - acc * 1000 });
  departing = events.map((ev) => ({ ...ev, side: S.connectors[ev.connector]?.wall }));
  departing = departing.filter((ev) => ev.side);
  for (const ev of events) {
    if (ev.kind === 'worked' && ev.first && visible) discovered(ev);
    if ((ev.kind === 'merged' || ev.kind === 'worked') && ev.ruined && visible) ruinedTip(ev);
    if (ev.kind !== 'served') continue;
    S.cash -= ev.value;                                  // a kitchen earns nothing itself (#93): the guest room pays
    if (E.ruined(ev.on)) continue;
    const dish = !!E.recipeOf(ev.on), c = S.connectors[ev.connector];
    host()?.deliver(PLOT, outlets().indexOf(c), { value: ev.value, dish });
    if (dish && R.deliver(rush)) spark(hatchAt(c.wall, c.at));
  }
  if (sheetFor && events.some((ev) => ev.kind === 'served')) renderSheet();
  if (S.tick % 10 === 0) save();
}

// The first time a mix comes out ruined, say which.
const told = new Set();
function ruinedTip(ev) {
  const mix = ev.on.map(E.nameOf).join(' + ');
  if (told.has(mix) || drag) return;
  told.add(mix);
  const at = pointFor(ev.tile);
  callout(`Ruined: no dish has ${mix}`, { x: at.x, y: at.y - 0.9 * cell });
}

// ---------------------------------------------------------------- input
const phone = $('#phone');
function toView(e) { const r = canvas.getBoundingClientRect(); return { x: (e.clientX - r.left) * 390 / r.width, y: (e.clientY - r.top) * 844 / r.height }; }
function connectorAtPoint(p) {
  let best = null, bd = 1e9;
  for (const c of S.connectors) {
    const at = hatchAt(c.wall, c.at), dx = p.x - at.x, dy = p.y - (at.y - 0.3 * cell);
    if (Math.abs(dx) < 0.5 * cell && Math.abs(dy) < 0.62 * cell) { const d = dx * dx + dy * dy; if (d < bd) { bd = d; best = c; } }
  }
  return best;
}
function tileAtPoint(p) {
  const x = Math.floor((p.x - origin.x) / cell), y = Math.floor((p.y - origin.y) / cell);
  return E.inside(x, y) ? E.key(x, y) : null;
}
let press = null;
canvas.addEventListener('pointerdown', (e) => {
  if (drag) return;
  press = { ...toView(e), id: e.pointerId };
  if (!open) return;
  // A machine can be dragged straight away, selected or not; a lit tile over it wins.
  const k = pieceTiles(press)[0], mid = k ? E.machineAt(S, k) : null;
  if (mid != null) { press.mid = mid; const at = base(...E.xy(mid)); press.off = { x: at.x - press.x, y: at.y - press.y }; canvas.setPointerCapture(e.pointerId); }
});
canvas.addEventListener('pointermove', (e) => {
  if (!press || press.id !== e.pointerId) return;
  const p = toView(e);
  if (!drag && press.mid != null && S.machines[press.mid] && Math.hypot(p.x - press.x, p.y - press.y) > 10) {
    const m = S.machines[press.mid];
    active = null; closePicker(); drag = { id: m.id, from: press.mid, axis: m.axis, at: press.mid, ok: true }; render();
  }
  if (drag) aim({ x: p.x + press.off.x, y: p.y + press.off.y });
});
canvas.addEventListener('pointerup', (e) => {
  if (!press || press.id !== e.pointerId) return;
  const p = toView(e), was = press; press = null;
  if (drag) return drop();
  if (Math.hypot(p.x - was.x, p.y - was.y) < 14) tap(p);
});
canvas.addEventListener('pointercancel', () => { press = null; if (drag) { drag = null; render(); } });
// Point the carried machine at the floor: its middle snaps to the nearest tile that keeps
// it inside the walls. Off the floor it lets go of the room (a drop there changes nothing).
function aim(p) {
  const fx = (p.x - origin.x) / cell - 0.5, fy = (p.y - origin.y) / cell - 0.5;
  if (fx < -1.2 || fy < -1.2 || fx > N + 0.2 || fy > N + 0.2) { drag.at = null; return; }
  const mid = (axis) => {                                // the nearest tile that keeps the whole block inside
    const off = E.blockOf(K(3, 3), axis).map((k) => E.xy(k).map((v) => v - 3)), snap = (f, i) => Math.max(-Math.min(...off.map((o) => o[i])), Math.min(N - 1 - Math.max(...off.map((o) => o[i])), Math.round(f)));
    return E.key(snap(fx, 0), snap(fy, 1));
  };
  // A new machine turns to suit the belt under it, and so does a station moved to another tile
  // (its way round is kept when that suits as well): its body would take up belt otherwise.
  const station = !['join', 'bin'].includes(drag.id);
  if (drag.from) drag.axis = S.machines[drag.from].axis;
  if (drag.from ? station && mid('o') !== drag.from : true) {
    const axes = E.axesOf(drag.id), k = mid(axes[0] === 'h' ? 'h' : 'o');
    drag.axis = E.bestAxis(S, drag.id, k, drag.from && drag.axis, drag.from) || axes.find((a) => mid(a) === k || E.endsOf(a).length) || axes[0];
  }
  drag.at = mid(drag.axis);
  drag.ok = E.fits(S, drag.at, drag.axis, drag.from);
}
function drop() {
  const d = drag; drag = null;
  if (!d.at) return render();
  const r = d.from ? E.moveMachine(S, d.from, d.at, d.axis) : E.placeMachine(S, d.id, d.at, d.axis);
  if (!r.ok) callout(d.ok ? r.why : 'Another machine is in the way', pointFor(d.at));
  else if (!d.from) { rise({ x: pointFor(d.at).x, y: pointFor(d.at).y - cell }, -B.machines[d.id].price); roll(); }
  save(); select(r.ok ? d.at : d.from);
}
const pointFor = (t) => typeof t === 'object' ? hatchAt(t.wall, t.at) : base(...E.xy(t));
function select(head) { active = head; render(); }
// A tile's raised piece covers its floor tile and reaches DECK above it, over the floor
// tile behind: a point names the raised tile first, then the floor tile.
const pieceTiles = (p) => [...new Set([tileAtPoint({ x: p.x, y: p.y + DECK }), tileAtPoint(p)])].filter(Boolean);
function ghostAt(p, hatch) {
  const gs = currentGhosts();
  for (const k of pieceTiles(p)) { if (E.machineAt(S, k) != null && !gs.some((x) => x.to === k)) break; const g = gs.find((x) => x.kind !== 'outlet' && x.to === k); if (g) return g; }
  return gs.find((x) => x.kind === 'outlet' && x.to === hatch) || null;
}
const beltAt = (p) => pieceTiles(p).find((k) => S.belts[k]) || null;
function tap(p) {
  closePicker();
  const hatch = connectorAtPoint(p), k = tileAtPoint(p);
  if (open) {
    // A ghost first: it covers whatever is under it.
    const g = ghostAt(p, hatch);
    if (g) return lay1(g);
    if (hatch) {
      if (hatch.kind === 'in') return select(active === hatch ? null : hatch);
      return select(null);
    }
    const piece = beltAt(p);
    if (piece) { const head = E.machineAt(S, piece) ?? piece; return select(active === head ? null : head); }
    return select(null);
  }
  if (hatch) return hatch.kind === 'in' ? openPicker(hatch) : host()?.link(outlets().indexOf(hatch));
  const piece = beltAt(p), mid = piece && E.machineAt(S, piece);
  if (mid && S.machines[mid].id === 'plater') return openSheet(mid);
  closeSheet();
}
function lay1(g) {
  const r = E.draw(S, g.head, g.to);
  if (!r.ok) return callout(r.why, pointFor(g.to));
  if (r.laid && B.beltPrice) { rise(pointFor(g.to), -B.beltPrice); roll(); }
  if (g.kind === 'build') select(g.to);
  else { select(null); callout(g.kind === 'joint' ? (E.machineAt(S, g.to) != null ? `Runs into the ${B.machines[S.machines[E.machineAt(S, g.to)].id].name}` : 'Joined') : 'Runs into the outlet', pointFor(g.to), false); }
  save();
}
function removeActive() {
  if (typeof active !== 'string' || S.machines[active]) return;
  const back = E.feederOf(S, active), at = pointFor(active), r = E.erase(S, active);
  if (!r.ok) return;
  if (r.refund) { rise(at, r.refund); roll(); } save();
  select(back);
}

// ---------------------------------------------------------------- inlet picker
const picker = $('#picker');
function openPicker(c) {
  pickerFor = c;
  const choices = [...Object.keys(B.ingredients).filter((i) => !B.ingredients[i].addOn), null];
  $('#pickerRow').innerHTML = choices.map((id) => {
    const on = c.item === id;
    if (id && !E.unlocked(S, id)) return `<button class="pick locked" data-item="${id}" aria-label="Unknown ingredient. Catch it on a dive"><span class="plate" style="background-image:url(${KIT[`stack-${id}-S`]})"></span>???</button>`;
    const face = id ? `<span class="plate${unseen.has(id) ? ' ui-new' : ''}" style="background-image:url(${KIT[`paper-${B.ingredients[id].art}-S`]})"></span>` : '<span class="none">∅</span>';
    return `<button class="pick" data-item="${id ?? ''}" aria-pressed="${on}">${face}${id ? B.ingredients[id].name : 'Nothing'}</button>`;
  }).join('');
  picker.hidden = false;
  const h = hatchAt(c.wall, c.at);
  picker.style.left = Math.max(170, Math.min(220, h.x)) + 'px';
  // Beside the inlet, never over it: below a hatch in the top half, above one lower down.
  const below = c.wall === 'N' || (c.wall !== 'S' && c.at <= 3);
  picker.style.top = (below ? h.y + 0.5 * cell : h.y - 1.2 * cell - picker.offsetHeight) + 'px';
}
function closePicker() { if (pickerFor) unseen.clear(); picker.hidden = true; pickerFor = null; }
$('#pickerRow').addEventListener('click', (e) => {
  const b = e.target.closest('.pick'); if (!b || !pickerFor) return;
  if (b.classList.contains('locked')) { const r = b.getBoundingClientRect(), v = toView({ clientX: r.left + r.width / 2, clientY: r.top }); return callout('Catch it on a dive first', v, false); }
  E.setInlet(S, pickerFor.id, b.dataset.item || null); save(); closePicker();
});

// ---------------------------------------------------------------- palette and HUD
const band = $('#band');
// The build sheet: Remove takes up the active belt tile (the selection steps back to what
// fed it), and the machines to buy.
let bandKey = '';
function renderBand() {
  const now = JSON.stringify([typeof active === 'string' && !S.machines[active], Object.values(B.machines).map((m) => S.cash < m.price), Object.values(thumbs).map((t) => t.length)]);
  if (now === bandKey) return; bandKey = now;             // never rebuild under a finger
  const tile = typeof active === 'string' && !S.machines[active];
  band.innerHTML = `<button class="good" data-tool="remove" ${tile ? '' : 'disabled'} aria-label="Remove the selected belt tile"><span class="thumb"><span class="ui-glyph g-trash"></span></span><span class="name">Remove</span></button><div class="goods">`
    + Object.entries(B.machines).map(([id, m]) => `<button class="good machine" data-machine="${id}" aria-label="${m.name}, $${m.price}. Drag onto the floor"><img class="thumb" alt="" src="${thumbs[id]}" draggable="false"><span class="name">${m.name}</span><span class="ui-chip${S.cash < m.price ? ' short' : ''}"><img src="${CASH}" alt="">${money(m.price)}</span></button>`).join('') + '</div>';
  const row = band.querySelector('.goods'); row.scrollLeft = bandAt; row.addEventListener('scroll', () => { bandAt = row.scrollLeft; });
}
let bandAt = 0;
band.addEventListener('click', (e) => {
  const b = e.target.closest('.good'); if (!b || b.disabled) return;
  if (b.dataset.tool === 'remove') return removeActive();
  if (e.detail === 0) {                                   // from the keyboard: the first clear spot from the middle out
    const spots = Array.from({ length: N * N }, (_, i) => [i % N, Math.floor(i / N)]).sort((p, q) => Math.hypot(p[0] - 3, p[1] - 3) - Math.hypot(q[0] - 3, q[1] - 3)).map(([x, y]) => E.key(x, y));
    const id = b.dataset.machine, at = spots.find((k) => E.bestAxis(S, id, k)); if (!at) return;
    drag = { id, from: null, axis: E.bestAxis(S, id, at), at, ok: true }; drop();
  }
});
// A machine is dragged from its card onto the floor. A tap only says so.
let lifting = null;
band.addEventListener('pointerdown', (e) => {
  const b = e.target.closest('.machine'); if (!b || drag) return;
  lifting = { id: b.dataset.machine, pointer: e.pointerId, touch: e.pointerType === 'touch', ...toView(e) }; band.setPointerCapture(e.pointerId);
});
band.addEventListener('pointermove', (e) => {
  if (!lifting || lifting.pointer !== e.pointerId) return;
  const p = toView(e);
  if (!drag && lifting.touch && Math.abs(p.x - lifting.x) > Math.abs(p.y - lifting.y)) return;   // a sideways swipe scrolls the row
  if (!drag && Math.hypot(p.x - lifting.x, p.y - lifting.y) > 10) {
    if (S.cash < B.machines[lifting.id].price) { lifting = null; return callout('Not enough cash', { x: p.x, y: tall - 204 }); }
    active = null; drag = { id: lifting.id, from: null, axis: E.axesOf(lifting.id)[0], at: null, ok: false }; $('#lift').src = thumbs[lifting.id]; $('#lift').style.width = LIFT[lifting.id]; render();
  }
  if (!drag) return;
  aim(p);
  const el = $('#lift'); el.hidden = !!drag.at; el.style.left = p.x + 'px'; el.style.top = p.y + 'px';
});
band.addEventListener('pointerup', (e) => {
  if (!lifting) return;
  const at = toView(e), name = B.machines[lifting.id].name; lifting = null; $('#lift').hidden = true;
  if (drag) drop(); else callout(`Drag the ${name} onto the floor`, { x: at.x, y: tall - 204 }, false);
});
band.addEventListener('pointercancel', () => { lifting = null; $('#lift').hidden = true; if (drag) { drag = null; render(); } });
const LIFT = { join: '150px', plater: '56px', bin: '56px', wasabi: '56px', sear: '100px', roe: '100px', press: '110px' };
// Turn and Sell float by the selected machine, clear of the lit tiles beside its middle.
function renderActions() {
  const m = typeof active === 'string' && !drag ? S.machines[active] : null, el = $('#actions');
  el.hidden = !open || !m; if (el.hidden) return;
  const at = pointFor(active), ys = E.blockOf(active, m.axis).map((k) => pointFor(k).y), above = Math.min(at.y - 2.05 * cell, Math.min(...ys) - ((HIGH[m.id] || 0) + 0.6) * cell) - 50;
  el.style.top = (above > 140 ? above : Math.max(...ys) + 1.7 * cell) + 'px';
  $('#turn').hidden = m.axis === 'o';
  $('#sell').innerHTML = `Sell&nbsp;<img src="${CASH}" alt="">${money(E.worthOf(m))}`;
  $('#sell').setAttribute('aria-label', `Sell for $${E.worthOf(m)}`);
  $('#upgrade').hidden = m.id !== 'plater' || !E.nextPlate(m);
  const half = el.offsetWidth / 2 + 8; el.style.left = Math.max(half, Math.min(390 - half, at.x)) + 'px';
}
$('#turn').addEventListener('click', () => { const r = E.turnMachine(S, active); if (!r.ok) return callout(r.why, pointFor(active)); save(); select(r.mid); });
$('#sell').addEventListener('click', () => { const at = pointFor(active), r = E.sellMachine(S, active); if (!r.ok) return; rise(at, r.refund); roll(); save(); select(null); });
function render() {
  $('#palette').hidden = !open; $('#log').hidden = $('#rush').hidden = open || !!sheetFor; $('#tags').hidden = open;
  $('#buildLabel').textContent = open ? 'Done' : 'Build';
  $('#build').setAttribute('aria-expanded', open);
  const ins = $('#instruction');
  ins.hidden = !open;
  ins.textContent = active == null ? 'tap an inlet or your belt' : (B.beltPrice ? `tap a lit tile to lay belt · $${B.beltPrice}` : 'tap a lit tile to lay belt');
  if (S.machines[active] && (E.isBin(S, active) || S.belts[active].outs.length)) ins.textContent = 'drag to move it';
  ins.hidden ||= !!drag;
  renderBand(); renderActions();
}
function roll() {
  const from = shownCash, to = S.cash, t0 = performance.now(), el = $('#cash');
  if (from === to) return;
  shownCash = to;
  const go = (t) => { const q = Math.min(1, (t - t0) / 450); el.textContent = money(Math.round(from + (to - from) * q)); if (q < 1) requestAnimationFrame(go); };
  requestAnimationFrame(go);
}
function rise(at, amount, plate = null) {
  const el = document.createElement('div');
  el.className = 'rise' + (amount < 0 ? ' spend' : plate != null ? ' plated' : amount < 10 ? ' little' : '');
  el.innerHTML = `${amount > 0 ? '+' : '−'}<img src="${CASH}" alt="">${money(Math.abs(amount))}${plate != null ? '<i></i>' : ''}`;
  el.style.left = Math.max(plate != null ? 64 : 30, Math.min(plate != null ? 326 : 360, at.x)) + 'px'; el.style.top = at.y + 'px';
  phone.append(el);
  if (plate != null) return void el.animate([{ opacity: 0, translate: '0 6px', scale: 0.6 }, { opacity: 1, translate: '0 -8px', scale: 1.15, offset: 0.14 }, { opacity: 1, translate: '0 -12px', scale: 1, offset: 0.7 }, { opacity: 0, translate: '0 -40px', scale: 1 }], { duration: 1500, easing: 'ease-out' }).finished.then(() => el.remove());
  el.animate([{ opacity: 0, translate: '0 6px' }, { opacity: 1, translate: '0 -6px', offset: 0.2 }, { opacity: 0, translate: '0 -40px' }], { duration: 1000, easing: 'ease-out' }).finished.then(() => el.remove());
}
function callout(text, at, warn = true) {
  phone.querySelectorAll('.callout').forEach((e) => e.remove());
  const el = document.createElement('div');
  el.className = 'callout ui-tip' + (warn ? ' warn' : '');
  el.textContent = text; el.style.top = (at.y - 48) + 'px';
  phone.append(el);
  const h = el.offsetWidth / 2 + 8; el.style.left = Math.max(h, Math.min(390 - h, at.x)) + 'px';
  setTimeout(() => el.remove(), 2000);
}
// The palette pictures, composed once from each machine's own pieces.
const BLANK = 'data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw==', thumbs = Object.fromEntries(Object.keys(B.machines).map((id) => [id, BLANK]));
async function makeThumb() {
  const names = Object.keys(kit101.pieces).filter((p) => p.startsWith('join-')).flatMap((p) => kit101.pieces[p].directions.map((d) => KIT[`${p}-${d}`]));
  await Promise.all([...names, KIT['bin-S'], ...Object.keys(KIT).filter((k) => /^(wasabi|roe|sear|press|plater|plate|paper|stack)-/.test(k)).map((k) => KIT[k]), ...Object.values(BELT_ART)].map((u) => { const i = img(u); return i.complete ? null : new Promise((r) => { i.onload = i.onerror = r; }); }));
  const mid = K(3, 3), H = { tick: 0, plates: {}, belts: {}, machines: { [mid]: { id: 'join', axis: 'h', work: null } } };
  for (const k of E.blockOf(mid, 'h')) H.belts[k] = { ins: [], outs: [], turn: 0, take: 0 };
  H.belts[K(2, 3)].ins = ['W']; H.belts[K(4, 3)].ins = ['E'];
  const c = document.createElement('canvas'), w = 3.3 * cell, h = 2 * cell, at = base(3, 3); c.width = w * 3; c.height = h * 3;
  const keep = ctx, d = dimmer; ctx = c.getContext('2d'); dimmer = 1; ctx.setTransform(3, 0, 0, 3, -(at.x - w / 2) * 3, -(at.y - 1.42 * cell) * 3);
  const items = joinItems(H, mid);
  for (const k of E.blockOf(mid, 'h')) items.push({ y: 3, order: 0, draw: () => beltTile(k, base(...E.xy(k)), 0, H) });
  items.sort((a, b) => a.y - b.y || a.order - b.order); for (const it of items) it.draw();
  thumbs.join = c.toDataURL();
  const c2 = document.createElement('canvas'); c2.width = 1.1 * cell * 4; c2.height = 1.36 * cell * 4;
  ctx = c2.getContext('2d'); ctx.setTransform(4, 0, 0, 4, -(at.x - 0.55 * cell) * 4, -(at.y - 0.92 * cell) * 4); kit('bin-S', at);
  thumbs.bin = c2.toDataURL();
  // A station with a belt running through it: [way round, belt in, belt out, box in tiles].
  for (const [id, [axis, i, o, x0, x1, up, down]] of Object.entries({ plater: ['o', 'W', 'E', -0.6, 0.6, 1.62, 0.55], wasabi: ['o', 'W', 'E', -0.6, 0.6, 1.62, 0.55], sear: ['E', 'W', 'S', -0.6, 1.6, 1.62, 0.55], roe: ['E', 'W', 'S', -0.6, 1.6, 1.42, 0.55], press: ['NE', 'W', 'S', -0.6, 1.6, 2.45, 0.55] })) {
    const G = { tick: 0, plates: {}, belts: { [mid]: { ins: [i], outs: [o], turn: 0, take: 0 } }, machines: { [mid]: { id, axis, level: 0, work: null } } };
    const cv = document.createElement('canvas'); cv.width = (x1 - x0) * cell * 3; cv.height = (up + down) * cell * 3;
    ctx = cv.getContext('2d'); ctx.setTransform(3, 0, 0, 3, -(at.x + x0 * cell) * 3, -(at.y - up * cell) * 3);
    const list = stationItems(G, mid); list.push({ y: 3, order: 0, draw: () => beltTile(mid, at, 0, G) });
    list.sort((a, b) => a.y - b.y || a.order - b.order); for (const it of list) it.draw();
    thumbs[id] = cv.toDataURL();
  }
  ctx = keep; dimmer = d; artReady = true; renderBand(); renderLog();
}
$('#cashIcon').src = CASH;
$('#build').addEventListener('click', () => { open = !open; active = null; closePicker(); closeSheet(); render(); });
$('#pier').addEventListener('click', () => host()?.leave());
window.addEventListener('keydown', (e) => { if (e.key === 'Escape') { if (!$('#veil').hidden) closeVeil(); else if (sheetFor) closeSheet(); else if (drag) { drag = null; render(); } else if (pickerFor) closePicker(); else if (active != null) select(null); else if (open) { open = false; render(); } else host()?.leave(); } });

// ---------------------------------------------------------------- dish pictures
let artReady = false;
const shots = {};
// A dish drawn alone, on paper or a plate; `dark` makes it the silhouette of one not made yet.
function shot(on, plate = null, dark = false) {
  const id = [on.join('+'), plate, dark].join('|');
  if (shots[id] || !artReady) return shots[id] || BLANK;
  const c = document.createElement('canvas'), w = 0.84 * cell, z = 5; c.width = c.height = w * z;
  const keep = ctx, d = dimmer; ctx = c.getContext('2d'); dimmer = 1; ctx.setTransform(z, 0, 0, z, 0, 0);
  const at = { x: w / 2, y: w / 2 + 0.04 * cell };
  if (!dark) plateAt(on, { x: at.x, y: at.y + DECK }, 1, plate, 0);
  else {
    let up = 0;
    for (const i of on) { kit(`stack-${i}-S`, { x: at.x, y: at.y + 0.08 * cell - up * 0.7 * cell }, 1, 1.7); up += HEIGHT[i] * 1.7; }
 ctx.globalCompositeOperation = 'source-in'; ctx.fillStyle = '#b08d62'; ctx.fillRect(0, 0, w, w);
  }
  ctx = keep; dimmer = d;
  return (shots[id] = c.toDataURL());
}
const price = (r, plate) => `<img src="${CASH}" alt="$">${money(E.priceOf(r, plate))}`;

// ---------------------------------------------------------------- the Plater's sheet
// Tap the Plater: what its last dish sells for on paper and on every plate, and the next level.
let sheetFor = null, sheetKey = '';
function openSheet(mid) { sheetFor = mid; sheetKey = ''; renderSheet(); render(); }
function closeSheet() { if (!sheetFor) return; sheetFor = null; $('#plater').hidden = true; render(); }
function renderSheet() {
  const m = S.machines[sheetFor]; if (!m) return closeSheet();
  const dish = m.last || 'nigiri', r = B.recipes[dish], next = E.nextPlate(m), can = E.canUpgrade(S, sheetFor), level = E.masteryOf(S);
  const part = next && level < next.mastery ? S.sent / (next.mastery * B.masteryStep) : null;
  const now = JSON.stringify([dish, m.level, can.ok, part, artReady]); if (now === sheetKey) return; sheetKey = now;
  $('#ladder').innerHTML = [null, ...B.plates.keys()].map((p) => `<li class="${p === m.level ? 'now' : p != null && p > m.level ? 'later' : ''}"${p === m.level ? ' aria-current="true"' : ''}><img src="${shot(r.has, p)}" alt=""><b>${p == null ? 'No plate' : B.plates[p].name}</b><span>${price(dish, p)}</span></li>`).join('');
  $('#platerDish').textContent = r.name;
  const b = $('#buyPlate'), bar = $('#mastery'); b.hidden = !next; bar.hidden = part == null; $('#finest').hidden = !!next;
  if (part != null) { bar.querySelector('i').style.width = part * 100 + '%'; bar.querySelector('span').textContent = `Send out more dishes to unlock ${next.name}`; }
  if (next) { b.innerHTML = `<span class="ui-glyph g-upgrade"></span>${next.name} plate&nbsp; <img src="${CASH}" alt="$">${money(next.price)}`; b.setAttribute('aria-disabled', !can.ok); }
  $('#plater').hidden = false;
}
$('#buyPlate').addEventListener('click', () => {
  const mid = sheetFor, r = E.upgradePlater(S, mid), at = pointFor(mid);
  if (!r.ok) return callout(r.why, { x: 195, y: tall - 284 });
  rise({ x: at.x, y: at.y - cell }, -r.next.price); roll(); save(); renderSheet();
  bursts.push({ tile: mid, plate: S.machines[mid].level, at: performance.now() });
});
$('#platerX').addEventListener('click', closeSheet);
$('#upgrade').addEventListener('click', () => { const mid = active; open = false; active = null; openSheet(mid); });

// ---------------------------------------------------------------- the dish log and its news
let newDish = false, newsTimer = 0;
const unseen = new Set();                                // catches not seen in a picker yet
function renderLog() { $('#logCount').textContent = Object.keys(S.book).length; $('#log').classList.toggle('dot', newDish); }
// The first time a Plater finishes a dish: a short card that puts itself away in the log.
function discovered(ev) {
  newDish = true; save();
  const el = $('#news'), r = B.recipes[ev.dish];
  $('#newsArt').src = shot(ev.on, ev.plate); $('#newsName').textContent = r.name;
  $('#newsPrice').innerHTML = `<s>${price(ev.dish, null)}</s><span class="to">›</span><b>${price(ev.dish, ev.plate)}</b>`;
  el.classList.toggle('high', open || !!sheetFor); el.hidden = false; renderLog();
  el.getAnimations().forEach((a) => a.cancel());
  if (!still.matches) el.animate([{ opacity: 0, transform: 'translateX(-50%) scale(.8)' }, { opacity: 1, transform: 'translateX(-50%) scale(1.04)', offset: 0.7 }, { opacity: 1, transform: 'translateX(-50%)' }], { duration: 320, easing: 'ease-out' });
  clearTimeout(newsTimer); newsTimer = setTimeout(putAway, 3400);
}
function putAway() {
  const el = $('#news'); if (el.hidden) return;
  const done = () => { el.hidden = true; if (!open) $('#log').animate([{ scale: 1 }, { scale: 1.12 }, { scale: 1 }], { duration: 240 }); };
  if (still.matches || open) return done();
  const a = el.getBoundingClientRect(), b = $('#log').getBoundingClientRect(), z = phone.getBoundingClientRect().width / 390;
  el.animate([{ transform: 'translateX(-50%)', opacity: 1 }, { transform: `translateX(-50%) translate(${(b.left + b.width / 2 - a.left - a.width / 2) / z}px,${(b.top + b.height / 2 - a.top - a.height / 2) / z}px) scale(.15)`, opacity: 0.4 }], { duration: 380, easing: 'cubic-bezier(.5,0,.8,.4)' }).finished.then(done, () => {});
}
$('#news').addEventListener('click', () => { clearTimeout(newsTimer); $('#news').hidden = true; openLog(); });
let back = null;
function veil(id) { back = document.activeElement; closePicker(); $('#veil').hidden = false; $('#book').hidden = id !== 'book'; $(`#${id} button`).focus({ preventScroll: true }); }
function closeVeil() { $('#veil').hidden = true; back?.focus?.({ preventScroll: true }); }
function openLog() {
  newDish = false; renderLog();
  $('#kinds').textContent = `${Object.keys(S.book).length} of ${Object.keys(B.recipes).length} made`;
  $('#dishes').innerHTML = Object.entries(B.recipes).map(([id, r]) => {
    const best = S.book[id], dive = r.has.some((t) => !E.unlocked(S, E.itemOf(t)) && B.ingredients[E.itemOf(t)].catch);
    return best == null ? `<li class="unknown"><img src="${shot(r.has, null, true)}" alt=""><b>???</b>${dive ? '<span class="dive"><i class="ui-glyph g-anchor"></i>Dive</span>' : '<span>&nbsp;</span>'}</li>`
      : `<li><img src="${shot(r.has, best)}" alt="On a ${B.plates[best].name.toLowerCase()} plate"><b>${r.name}</b><span>${price(id, best)}</span></li>`;
  }).join('');
  veil('book');
}
$('#log').addEventListener('click', openLog);
$('#bookX').addEventListener('click', closeVeil);
$('#veil').addEventListener('click', (e) => { if (e.target.id === 'veil') closeVeil(); });
// ---------------------------------------------------------------- the rush
// One control beside Dishes, in three states: a bar that fills with each dish sent out, the red Rush
// button once it is full, and the bar draining while the rush lasts.
const rush = R.create(Number(params.get('energy') || 0));
const outlets = () => S.connectors.filter((c) => c.kind === 'out');
const rushEl = $('#rush');
let flying = 0, rushKey = '', heat = 0;                  // sparks on their way; how hot the room looks, 0..1
$('#rushFlame').src = FLAME;
const rushState = () => (R.running(rush) ? 'on' : R.ready(rush) && !flying ? 'ready' : 'fill');
function renderRush() {
  const s = rushState(), full = s === 'on' ? R.level(rush) : (rush.energy - flying) / RUSH.dishes;
  $('#rushBar').style.width = Math.max(0, full) * 100 + '%';
  if (s === rushKey) return;
  const was = rushKey; rushKey = s;
  rushEl.className = `rush ${s} ${s === 'ready' ? 'ui-btn primary' : 'ui-hud'}`;
  $('#rushWord').textContent = s === 'on' ? 'Rush!' : 'Rush';
  rushEl.setAttribute('aria-label', { fill: 'Rush: send out dishes to fill it', ready: 'Start the rush', on: 'Rush on' }[s]);
  rushEl.setAttribute('aria-disabled', s !== 'ready');
  if (was && s === 'ready' && !still.matches) rushEl.animate([{ scale: 1 }, { scale: 1.12 }, { scale: 1 }], { duration: 320, easing: 'ease-out' });
}
rushEl.addEventListener('click', () => {
  const s = rushState(), at = { x: rushEl.offsetLeft + rushEl.offsetWidth / 2, y: rushEl.offsetTop - 2 };
  if (s === 'fill') return callout('Send out dishes to fill it', at, false);
  if (s === 'on' || !R.start(rush, { inRoom: visible }).ok) return;
  closePicker(); renderRush();
  const el = $('#shout'); el.hidden = false;
  el.getAnimations().forEach((a) => a.cancel());
  el.animate(still.matches ? [{ opacity: 1 }, { opacity: 1, offset: 0.8 }, { opacity: 0 }]
    : [{ opacity: 0, scale: 0.4, rotate: '-8deg' }, { opacity: 1, scale: 1.15, rotate: '-4deg', offset: 0.16 }, { opacity: 1, scale: 1, rotate: '-4deg', offset: 0.26 }, { opacity: 1, scale: 1.03, rotate: '-4deg', offset: 0.75 }, { opacity: 0, scale: 1.3, rotate: '-4deg' }],
  { duration: 1300, easing: 'ease-out' }).finished.then(() => { el.hidden = true; }, () => {});
});
// A dish sent out throws a spark from its outlet to the bar, which grows as the spark lands.
function spark(from) {
  if (!visible || rushEl.hidden || still.matches) return;
  const to = { x: rushEl.offsetLeft + 28, y: rushEl.offsetTop + rushEl.offsetHeight / 2 }, el = document.createElement('img');
  el.className = 'spark'; el.src = FLAME; el.alt = ''; phone.append(el); flying++;
  const x = from.x, y = from.y - 0.3 * cell, mx = (x + to.x) / 2 + (to.x - x) * 0.15, my = Math.min(y, to.y) - 40;
  const path = Array.from({ length: 9 }, (_, i) => { const f = i / 8, g = 1 - f; return { left: `${g * g * x + 2 * g * f * mx + f * f * to.x}px`, top: `${g * g * y + 2 * g * f * my + f * f * to.y}px`, scale: 0.6 + 0.7 * Math.sin(f * Math.PI) }; });
  const land = () => { flying = Math.max(0, flying - 1); el.remove(); };
  el.animate(path, { duration: 620, easing: 'ease-in' }).finished.then(() => { land(); if (rushKey === 'fill') $('#rushFlame').animate([{ scale: 1 }, { scale: 1.35 }, { scale: 1 }], { duration: 220 }); }, land);
}
// Hot streaks behind every plate that moves during a rush.
function streaks(k, p, at) {
  if (heat < 0.05 || still.matches || !p.from || p.from === k) return;
  const to = base(...E.xy(k)), from = p.from.startsWith('wall:') ? wallPoint(k, p.from.slice(5)) : base(...E.xy(p.from));
  const dx = Math.sign(Math.round(to.x - from.x)), dy = Math.sign(Math.round(to.y - from.y)); if (!dx && !dy) return;
  ctx.save(); ctx.globalAlpha = heat * dimmer; ctx.lineCap = 'round';
  for (const [side, long, w] of [[-0.17, 0.42, 2.5], [0, 0.6, 3.5], [0.17, 0.42, 2.5]]) {
    const x = at.x - dx * 0.2 * cell + dy * side * cell, y = at.y - DECK - dy * 0.16 * cell + dx * side * cell, ex = x - dx * long * cell, ey = y - dy * long * cell;
    const g = ctx.createLinearGradient(x, y, ex, ey); g.addColorStop(0, 'rgba(255,214,90,.95)'); g.addColorStop(1, 'rgba(255,110,30,0)');
    ctx.strokeStyle = g; ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(ex, ey); ctx.stroke();
  }
  ctx.restore();
}
// The room during a rush: a warm glow in from the screen's edges, and embers rising through it.
const chance = (i, n) => ((Math.sin(i * 12.9898 + n * 78.233) * 43758.5453) % 1 + 1) % 1;
function heatOver(t, dt) {
  heat += ((R.running(rush) ? 1 : 0) - heat) * Math.min(1, dt * 7);
  if (heat < 0.02) return;
  const pulse = still.matches ? 0.85 : 0.85 + 0.15 * Math.sin(t * 7), H = tall;
  ctx.save(); ctx.globalAlpha = heat * pulse;
  for (const [x0, y0, x1, y1] of [[0, 0, 70, 0], [390, 0, 320, 0], [0, H, 0, H - 190], [0, 0, 0, 60]]) {
    const g = ctx.createLinearGradient(x0, y0, x1, y1); g.addColorStop(0, 'rgba(255,104,24,.5)'); g.addColorStop(0.45, 'rgba(255,140,40,.2)'); g.addColorStop(1, 'rgba(255,170,60,0)');
    ctx.fillStyle = g; ctx.fillRect(0, 0, 390, H);
  }
  if (!still.matches) for (let i = 0; i < 26; i++) {
    const f = (t * (0.22 + 0.2 * chance(i, 1)) + chance(i, 2)) % 1, x = chance(i, 3) * 390 + Math.sin(t * 2 + i) * 10, y = H + 10 - f * H * (0.55 + 0.45 * chance(i, 4)), r = (1.6 + 2.4 * chance(i, 5)) * (1 - f * 0.5);
    ctx.globalAlpha = heat * Math.sin(f * Math.PI); ctx.fillStyle = i % 3 ? '#ffb53c' : '#ff6a2a';
    ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
  }
  ctx.restore();
}
// #93's tag on each outlet: where its pipe goes, and the way to change it.
function renderTags(html) {
  $('#tags').innerHTML = outlets().map((c, i) => {
    const at = hatchAt(c.wall, c.at), side = { W: 'left', E: 'right', S: 'mid', N: 'mid' }[c.wall];
    const x = { left: 8, right: 382, mid: at.x }[side], y = side === 'mid' ? at.y + 48 : at.y - 84;
    return `<button class="ui-btn secondary outlet-tag ${side}" data-outlet="${i}" aria-label="Outlet ${i + 1}: change its pipe" style="left:${x}px;top:${y}px"><span class="ui-port out"></span>${html[i]}</button>`;
  }).join('');
}
$('#tags').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) host()?.link(+b.dataset.outlet); });

// ---------------------------------------------------------------- the lines the preview opens with
const K = E.key, C = (t) => S.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === t);
function lay(...pts) { for (let i = 1; i < pts.length; i++) { const r = E.draw(S, pts[i - 1], pts[i]); if (!r.ok) { console.warn(r.why, pts[i - 1], pts[i]); return false; } } return true; }
const put = (mid, axis, id, level = 0) => { S.cash += B.machines[id].price; E.placeMachine(S, id, mid, axis); if (id === 'plater') S.machines[mid].level = level; };
// Three inlets, one outlet: salmon and rice into a Join, then the Plater, out by the front.
function oneDoor() {
  C('W2in').item = 'salmon'; C('N4in').item = 'rice';
  put(K(3, 3), 'h', 'join');
  lay(C('W2in'), K(0, 2), K(1, 2), K(2, 2), K(2, 3));
  lay(C('N4in'), K(4, 0), K(4, 1), K(4, 2), K(4, 3));
  lay(K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), C('S2out'));
  put(K(3, 5), 'o', 'plater', 1);
}
// Two outlets: a junction shares tuna nigiri between them, each past its own Plater.
function twoDoors() {
  C('W1in').item = 'tuna'; C('N5in').item = 'rice';
  put(K(3, 2), 'h', 'join');
  lay(C('W1in'), K(0, 1), K(1, 1), K(1, 2), K(2, 2));
  lay(C('N5in'), K(5, 0), K(5, 1), K(5, 2), K(4, 2));
  lay(K(3, 2), K(3, 3), K(3, 4), K(2, 4), K(1, 4), K(0, 4), K(0, 5), C('W5out'));
  lay(K(3, 4), K(4, 4), K(5, 4), K(6, 4), K(6, 3), K(6, 2), C('E2out'));
  put(K(1, 4), 'o', 'plater'); put(K(5, 4), 'o', 'plater');
}
layoutName === '3/2' ? twoDoors() : oneDoor();
S.cash = B.startCash; for (let i = 0; i < 200; i++) E.tick(S);   // a line already running
S.cash = shownCash = B.startCash; S.sent = 0;

// ---------------------------------------------------------------- what the pier page uses
window.kitchen = {
  R, RUSH, E, state: () => S, rush: () => rush, tap, at: (k) => pointFor(k), openSheet,
  advance, ready: () => R.ready(rush), running: () => R.running(rush), level: () => R.level(rush),
  fill: () => { if (!R.running(rush)) rush.energy = RUSH.dishes; },
  calm: (v) => { still.on = v; document.body.classList.toggle('reduced', v); },
  tags: renderTags,
  setPiped: (piped) => outlets().forEach((c, i) => { c.mode = piped[i] ? 'serve' : 'clear'; }),
  // Coming in starts clean: nothing half open, and the bar as it stands.
  show(v) {
    visible = v; flying = 0; phone.querySelectorAll('.spark,.rise,.callout').forEach((e) => e.remove());
    if (!v) { open = false; active = null; drag = null; closePicker(); closeSheet(); $('#veil').hidden = true; $('#news').hidden = true; $('#shout').hidden = true; }
    heat = R.running(rush) ? 1 : 0; lastT = 0; fit(); render();
  },
  roll,
};

// The kitchen fills its page's width; a taller or shorter page shows more or less street.
let tall = 844;
function fit() {
  const k = document.documentElement.clientWidth / 390 || 1;
  tall = Math.round(innerHeight / k) || 844;
  phone.style.cssText = `width:390px;height:${tall}px;transform-origin:top left;transform:scale(${k})`;
}
addEventListener('resize', fit); fit();
$('#cash').textContent = money(S.cash);
render(); makeThumb(); renderLog(); renderRush(); renderTags(outlets().map(() => '+ Pipe'));
requestAnimationFrame(frame);
