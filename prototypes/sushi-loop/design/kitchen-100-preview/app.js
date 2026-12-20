// #100 kitchen preview: a 7×7 kitchen on a plot, with its connectors and belt edited in
// the live view. Rules: engine.js (tests: tests/kitchen-100.test.js); tuning: balance.js.
//
// World art: this preview's kit (blender/kitchen_kit.py: floor, stone walls, the tiled
// back wall, steel hatches, plated ingredients; blender/render_junctions.py: junction
// tiles with a quadrant deck) and the approved #109 belt kit for straights, turns and ends.
// The roof over the back wall is the game's backdrop.
import manifest from '../../godot/assets/catalog/manifest.json';
import kitInfo from './kit/kit.json';
import beltInfo from '../seats-109-preview/kit/belt.json';
import junctionInfo from './kit/junctions.json';
import * as E from './engine.js';
import { BALANCE as B } from './balance.js';

const files = import.meta.glob('../../godot/assets/catalog/sprites/**/*.png', { eager: true, query: '?url', import: 'default' });
const kitFiles = import.meta.glob('./kit/*.png', { eager: true, query: '?url', import: 'default' });
const beltFiles = import.meta.glob(['../seats-109-preview/kit/belt/*.png', './kit/belt/*.png'], { eager: true, query: '?url', import: 'default' });
const CASH = new URL('../ui-kit/currency/cash.png', import.meta.url).href;
const ALERT = new URL('../ui-kit/bubbles/bubble-alert.png', import.meta.url).href;
const WARN = new URL('../ui-kit/bubbles/warning.png', import.meta.url).href;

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
const SAVE = () => `sushi-loop-kitchen-100-${params.get('conn') || layoutName}`;
function fresh() { return E.createKitchen(params.get('conn') || B.layouts[layoutName], { items: { 0: 'salmon' } }); }
function load() {
  if (params.has('fresh')) return fresh();
  try { const s = JSON.parse(localStorage.getItem(SAVE())); if (s && s.belts) return s; } catch {}
  return fresh();
}
S = load();
const save = () => localStorage.setItem(SAVE(), JSON.stringify(S));
let open = false, active = null, shownCash = S.cash, pickerFor = null;
let tickAt = performance.now(), acc = 0, departing = [];   // plates going into an outlet this tick
const pointers = {};                                        // junction tile -> drawn pointer angle

// ---------------------------------------------------------------- belt shapes
// Kit direction keys by the way a straight runs (as #109): east 'S', north 'E', west 'N', south 'W'.
const RUN = { E: 'S', N: 'E', W: 'N', S: 'W' };
const NAME = { N: 'north', E: 'east', S: 'south', W: 'west' };
const CORNER = { 'south:east': ['belt-corner-n-e', 'S'], 'east:north': ['belt-corner-n-e', 'E'], 'north:west': ['belt-corner-n-e', 'N'], 'west:south': ['belt-corner-n-e', 'W'],
  'west:north': ['belt-corner-e-n', 'S'], 'south:west': ['belt-corner-e-n', 'E'], 'east:south': ['belt-corner-e-n', 'N'], 'north:east': ['belt-corner-e-n', 'W'] };
// A tile's drawing: a kit shape and direction, or a junction; `still` when the belt has no flow.
function shapeOf(k, st = S) {
  const b = st.belts[k], links = E.linksOf(b);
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
  const b = st.belts[k], links = E.linksOf(b), cy = at.y - JH * cell;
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
// The junction's pointer, flat on its quadrant deck: which way out it sends next. It swings
// round when the junction takes its turn.
const ANGLE = { E: 0, S: Math.PI / 2, W: Math.PI, N: -Math.PI / 2 };
function turntable(k, at) {
  const b = S.belts[k], outs = b.outs;
  if (!outs.length) return;
  const want = ANGLE[outs[b.turn % outs.length]];
  let a = pointers[k] ?? want, diff = ((want - a + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
  a += diff * 0.25; pointers[k] = a;
  const cy = at.y - junctionInfo.disc.height * 0.7 * cell, r = junctionInfo.disc.radius * cell;
  ctx.save(); ctx.translate(at.x, cy); ctx.scale(1, 0.7); ctx.rotate(a);
  ctx.fillStyle = '#ffd77a'; ctx.strokeStyle = '#7a4a1c'; ctx.lineWidth = 1.2;
  ctx.beginPath(); ctx.moveTo(r * 0.95, 0); ctx.lineTo(r * 0.3, -r * 0.55); ctx.lineTo(r * 0.3, -r * 0.2); ctx.lineTo(-r * 0.45, -r * 0.2);
  ctx.lineTo(-r * 0.45, r * 0.2); ctx.lineTo(r * 0.3, r * 0.2); ctx.lineTo(r * 0.3, r * 0.55); ctx.closePath(); ctx.fill(); ctx.stroke();
  ctx.restore();
}

// ---------------------------------------------------------------- drawing helpers
function sprite(id, at, { t = 0 } = {}) {
  ctx.save(); ctx.globalAlpha *= dimmer;
  const o = manifest.objects[id], c = Object.values(o.clips)[0], d = c.directions.S || Object.values(c.directions)[0];
  const im = img(files[`../../godot/assets/catalog/${d.image}`]); if (!ready(im)) return;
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
const plateAt = (item, at, alpha = 1) => kit(`plate-${B.ingredients[item].art}-S`, { x: at.x, y: at.y - DECK }, alpha);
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
  acc += dt;
  while (acc >= B.tickSeconds) { acc -= B.tickSeconds; step(now); }
  const q = Math.min(1, acc / B.tickSeconds), eased = q * q * (3 - 2 * q);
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
  for (const k of Object.keys(S.belts)) { const [x, y] = E.xy(k); items.push({ y, order: 0, draw: () => beltTile(k, base(x, y), t) }); }
  if (typeof active === 'string' && !S.belts[active]) active = null;
  for (const g of currentGhosts()) {
    if (g.kind === 'outlet') { const c = g.to; items.push({ y: c.wall === 'N' ? -1 : c.wall === 'S' ? N : c.at, order: 4.6, draw: () => beckon(hatchAt(c.wall, c.at), t) }); continue; }
    items.push({ y: E.xy(g.to)[1], order: 1.5, draw: () => ghost(g, t) });
  }
  for (const [k, p] of Object.entries(S.plates)) {
    const at = platePoint(k, p, eased), row = (at.y - origin.y) / cell - 0.5;
    const grow = p.born === S.tick ? Math.min(1, q * 1.6) : 1;
    items.push({ y: Math.round(row), order: 2, draw: () => faded(() => plateAt(p.item, at, grow)) });
  }
  for (const d of departing) {
    const from = base(...E.xy(d.tile)), to = wallPoint(d.tile, d.side, 0.75);
    const at = { x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased };
    if (q < 1) items.push({ y: E.xy(d.tile)[1], order: 2, draw: () => faded(() => plateAt(d.item, at, 1 - q * 0.6)) });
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
      if (c.kind === 'in' && c.item) plateAt(c.item, { x: at.x, y: at.y + DECK - 0.24 * cell }, 1);
      carets(c, `hatch-${kind}-${FACE[c.wall]}`, at, t);
      if (pickerFor === c || active === c) ring(at);
    } });
  }
  items.sort((a, b) => a.y - b.y || a.order - b.order);
  for (const it of items) it.draw();

  if (typeof active === 'string') selected(base(...E.xy(active)), t);
  // Loose ends: a red warning bubble over the tile, bobbing.
  for (const k of loose) {
    if (open && k === active) continue;            // the active end is being built on
    const b = base(...E.xy(k)), bob = Math.sin(t * 3 + b.x) * 2;
    const w = img(ALERT), g = img(WARN);
    if (ready(w)) ctx.drawImage(w, b.x - 15, b.y - 1.25 * cell + bob - 16, 30, 32);
    if (ready(g)) ctx.drawImage(g, b.x - 9, b.y - 1.25 * cell + bob - 12, 18, 18);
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
  if (!open) return [];
  if (active != null) return E.ghostsOf(S, active).map((g) => ({ ...g, head: active }));
  return S.connectors.filter((c) => c.kind === 'in').flatMap((c) => E.ghostsOf(S, c).filter((g) => g.kind === 'build').map((g) => ({ ...g, head: c })));
}
const gcv = document.createElement('canvas'); gcv.width = 390 * scale; gcv.height = 844 * scale;
const gctx = gcv.getContext('2d');
// The tile as it would be after the tap, tinted: a new tile, or the joint on belt already there.
function ghost(g, t) {
  const H = { ...S, belts: structuredClone(S.belts), cash: Infinity };
  if (!E.draw(H, g.head, g.to).ok) return;
  const at = base(...E.xy(g.to)), keep = ctx;
  gctx.setTransform(scale, 0, 0, scale, 0, 0); gctx.clearRect(0, 0, 390, 844);
  ctx = gctx; beltTile(g.to, at, 0, H); ctx = keep;
  gctx.globalCompositeOperation = 'source-atop'; gctx.globalAlpha = 0.6; gctx.fillStyle = TINT[g.kind]; gctx.fillRect(0, 0, 390, 844);
  gctx.globalCompositeOperation = 'source-over'; gctx.globalAlpha = 1;
  ctx.save(); ctx.globalAlpha = 0.62 + 0.18 * Math.sin(t * 4); ctx.drawImage(gcv, 0, 0, 390, 844); ctx.restore();
}
// The active tile: a cyan outline round the whole belt piece (deck and front face),
// drawn over the scene so the tile in front never hides its lower edge.
function selected(at, t) {
  const top = at.y - DECK - cell * 0.5, bottom = at.y + cell * 0.5;
  ctx.save(); ctx.strokeStyle = '#6fe0ff'; ctx.lineWidth = 3; ctx.shadowColor = '#6fe0ff'; ctx.shadowBlur = 10;
  ctx.globalAlpha = 0.8 + 0.2 * Math.sin(t * 4);
  ctx.beginPath(); ctx.roundRect(at.x - cell * 0.5, top, cell, bottom - top, 8); ctx.stroke(); ctx.restore();
}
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
  const [dx, dy] = SCREEN[dir];
  const L = at.x + box.x0, T = at.y + box.y0, W = box.x1 - box.x0, H = box.y1 - box.y0;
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

function step() {
  const events = E.tick(S);
  departing = events.map((ev) => ({ ...ev, side: S.connectors[ev.connector].wall }));
  for (const ev of events) {
    if (ev.kind !== 'served') continue;
    const c = S.connectors[ev.connector], at = hatchAt(c.wall, c.at);
    rise({ x: at.x, y: at.y - 1.1 * cell }, ev.value);
  }
  if (events.some((ev) => ev.kind === 'served')) roll();
  if (S.tick % 10 === 0) save();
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
canvas.addEventListener('pointerdown', (e) => { press = toView(e); });
canvas.addEventListener('pointerup', (e) => { const p = toView(e); if (press && Math.hypot(p.x - press.x, p.y - press.y) < 14) tap(p); press = null; });
canvas.addEventListener('pointercancel', () => { press = null; });
const pointFor = (t) => typeof t === 'object' ? hatchAt(t.wall, t.at) : base(...E.xy(t));
function select(head) { active = head; render(); }
// A tile's raised piece covers its floor tile and reaches DECK above it, over the floor
// tile behind: a point names the raised tile first, then the floor tile.
const pieceTiles = (p) => [...new Set([tileAtPoint({ x: p.x, y: p.y + DECK }), tileAtPoint(p)])].filter(Boolean);
function ghostAt(p, hatch) {
  const gs = currentGhosts();
  for (const k of pieceTiles(p)) { const g = gs.find((x) => x.kind !== 'outlet' && x.to === k); if (g) return g; }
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
      return toggle(hatch);
    }
    const piece = beltAt(p);
    if (piece) return select(active === piece ? null : piece);
    return select(null);
  }
  if (hatch) return hatch.kind === 'in' ? openPicker(hatch) : toggle(hatch);
  const piece = beltAt(p);
  if (piece && E.loopAt(S, piece)) { const k = piece; E.reverseLoop(S, k); save(); return callout('Loop reversed', { x: p.x, y: p.y - 20 }, false); }
}
function lay1(g) {
  const r = E.draw(S, g.head, g.to);
  if (!r.ok) return callout(r.why, pointFor(g.to));
  if (r.laid && B.beltPrice) { rise(pointFor(g.to), -B.beltPrice); roll(); }
  if (g.kind === 'build') select(g.to);
  else { select(null); callout(g.kind === 'joint' ? 'Joined' : 'Runs into the outlet', pointFor(g.to), false); }
  save();
}
function toggle(c) {
  const r = E.toggleOutlet(S, c.id); save();
  const h = hatchAt(c.wall, c.at);
  callout(r.mode === 'serve' ? 'Serving' : 'Clearing the line', { x: h.x, y: h.y - 0.8 * cell }, r.mode !== 'serve');
}
function removeActive() {
  if (typeof active !== 'string') return;
  const back = E.feederOf(S, active), at = pointFor(active), r = E.erase(S, active);
  if (!r.ok) return;
  delete pointers[active]; if (r.refund) { rise(at, r.refund); roll(); } save();
  select(back);
}
function reverseActive() {
  if (typeof active !== 'string' || !E.loopAt(S, active)) return;
  E.reverseLoop(S, active); save(); callout('Loop reversed', pointFor(active), false); render();
}

// ---------------------------------------------------------------- inlet picker
const picker = $('#picker');
function openPicker(c) {
  pickerFor = c;
  const choices = [...Object.keys(B.ingredients), null];
  $('#pickerRow').innerHTML = choices.map((id) => {
    const on = c.item === id;
    const face = id ? `<span class="plate" style="background-image:url(${KIT[`plate-${B.ingredients[id].art}-S`]})"></span>` : '<span class="none">∅</span>';
    return `<button class="pick" data-item="${id ?? ''}" aria-pressed="${on}">${face}${id ? B.ingredients[id].name : 'Nothing'}</button>`;
  }).join('');
  picker.hidden = false;
  const h = hatchAt(c.wall, c.at);
  picker.style.left = Math.max(170, Math.min(220, h.x)) + 'px';
  // Beside the inlet, never over it: below a hatch in the top half, above one lower down.
  const below = c.wall === 'N' || (c.wall !== 'S' && c.at <= 3);
  picker.style.top = (below ? h.y + 0.5 * cell : h.y - 1.2 * cell - picker.offsetHeight) + 'px';
}
function closePicker() { picker.hidden = true; pickerFor = null; }
$('#pickerRow').addEventListener('click', (e) => {
  const b = e.target.closest('.pick'); if (!b || !pickerFor) return;
  E.setInlet(S, pickerFor.id, b.dataset.item || null); save(); closePicker();
});

// ---------------------------------------------------------------- palette and HUD
const band = $('#band');
// The build sheet acts on the active tile: take it up (refunded; the selection steps back
// to what fed it), or reverse the closed loop it is on.
function renderBand() {
  const tile = typeof active === 'string' ? active : null, loop = tile && E.loopAt(S, tile);
  const tools = [
    { id: 'remove', name: 'Remove', inner: '<span class="ui-glyph g-trash"></span>', chip: B.beltPrice ? '<span class="ui-chip ok">Refunds</span>' : '', on: !!tile, label: 'Remove the selected belt tile, refunded in full' },
    { id: 'reverse', name: 'Reverse', inner: '<span class="rev">⟲</span>', chip: '', on: !!loop, label: 'Reverse the closed loop the selected tile is on' },
  ];
  band.innerHTML = tools.map((x) => `<button class="good" data-tool="${x.id}" ${x.on ? '' : 'disabled'} aria-label="${x.label}"><span class="thumb">${x.inner}</span><span class="name">${x.name}</span>${x.chip}</button>`).join('');
}
band.addEventListener('click', (e) => { const b = e.target.closest('.good'); if (!b || b.disabled) return; if (b.dataset.tool === 'remove') removeActive(); else reverseActive(); });
function render() {
  $('#palette').hidden = !open;
  $('#buildLabel').textContent = open ? 'Done' : 'Build';
  $('#build').setAttribute('aria-expanded', open);
  const ins = $('#instruction');
  ins.hidden = !open;
  ins.textContent = active == null ? 'tap an inlet or your belt' : (B.beltPrice ? `tap a ghost to lay belt · $${B.beltPrice}` : 'tap a ghost to lay belt');
  renderBand();
}
function roll() {
  const from = shownCash, to = S.cash, t0 = performance.now(), el = $('#cash');
  if (from === to) return;
  shownCash = to;
  const go = (t) => { const q = Math.min(1, (t - t0) / 450); el.textContent = money(Math.round(from + (to - from) * q)); if (q < 1) requestAnimationFrame(go); };
  requestAnimationFrame(go);
}
function rise(at, amount) {
  const el = document.createElement('div');
  el.className = 'rise' + (amount < 0 ? ' spend' : '');
  el.innerHTML = `${amount > 0 ? '+' : '−'}<img src="${CASH}" alt="">${money(Math.abs(amount))}`;
  el.style.left = Math.max(30, Math.min(360, at.x)) + 'px'; el.style.top = at.y + 'px';
  phone.append(el);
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
$('#cashIcon').src = CASH;
$('#build').addEventListener('click', () => { open = !open; active = null; closePicker(); render(); });
$('#pier').addEventListener('click', (e) => { const r = e.currentTarget; callout('The pier is not in this preview', { x: r.offsetLeft + r.offsetWidth / 2 + 40, y: r.offsetTop + 104 }, false); });
window.addEventListener('keydown', (e) => { if (e.key === 'Escape') { if (pickerFor) closePicker(); else if (active != null) select(null); else { open = false; render(); } } });

// ---------------------------------------------------------------- review bar
const layoutSel = $('#layout');
layoutSel.innerHTML = Object.keys(B.layouts).map((k) => `<option value="${k}">${k.replace('/', ' in · ')} out — ${B.layouts[k]}</option>`).join('');
layoutSel.value = layoutName;
layoutSel.addEventListener('change', () => { params.delete('conn'); layoutName = layoutSel.value; params.set('plot', layoutName); history.replaceState(null, '', '?' + params); S = load(); active = null; render(); shownCash = S.cash; $('#cash').textContent = money(S.cash); departing = []; });
const reset = () => { S = fresh(); shownCash = S.cash; $('#cash').textContent = money(S.cash); departing = []; active = null; for (const k in pointers) delete pointers[k]; render(); };
// Shortest belt from a tile to a tile, over free floor.
function route(from, to, avoid = new Set()) {
  const prev = new Map([[from, null]]), todo = [from];
  while (todo.length) {
    const k = todo.shift();
    if (k === to) { const out = []; for (let s = k; s; s = prev.get(s)) out.unshift(s); return out; }
    for (const s of E.SIDES) { const n = E.step(k, s), [x, y] = E.xy(n); if (E.inside(x, y) && !prev.has(n) && !avoid.has(n) && (!S.belts[n] || n === to)) { prev.set(n, k); todo.push(n); } }
  }
  return null;
}
function lay(...pts) { for (let i = 1; i < pts.length; i++) { const r = E.draw(S, pts[i - 1], pts[i]); if (!r.ok) { console.warn(r.why, pts[i - 1], pts[i]); return false; } } return true; }
function starter() {
  reset();
  const inlet = S.connectors.find((c) => c.kind === 'in'), outlet = S.connectors.find((c) => c.kind === 'out');
  inlet.item = 'salmon';
  const path = route(E.mouthOf(inlet).tile, E.mouthOf(outlet).tile);
  lay(inlet, ...path, outlet); save(); roll();
}
// Every behaviour at once, for the 3/1 plot: a junction feeding an outlet and a loose
// branch, a merge into that loose end, and a loop closed by erasing its feed.
function showcase() {
  params.delete('conn'); layoutName = '3/1'; layoutSel.value = layoutName; params.set('plot', layoutName); history.replaceState(null, '', '?' + params);
  reset();
  const [w2, n4, e5, s2] = ['W2in', 'N4in', 'E5in', 'S2out'].map((t) => S.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === t));
  w2.item = 'salmon'; n4.item = 'rice'; e5.item = 'tuna';
  const K = E.key;
  lay(w2, K(0, 2), K(1, 2), K(2, 2), K(2, 3), K(2, 4), K(2, 5), K(2, 6), s2);
  lay(K(2, 4), K(3, 4), K(4, 4));
  lay(e5, K(6, 5), K(5, 5), K(4, 5), K(4, 4));
  lay(n4, K(4, 0), K(4, 1), K(5, 1), K(5, 2), K(4, 2), K(3, 2), K(3, 1), K(4, 1));
  for (let i = 0; i < 16; i++) E.tick(S);
  E.erase(S, K(4, 0));                            // the loop's feed comes up: now it is closed
  save(); roll();
}
$('#starter').addEventListener('click', starter);
$('#showcase').addEventListener('click', showcase);
$('#clearRoom').addEventListener('click', () => { reset(); save(); });
$('#rich').addEventListener('click', () => { S.cash = Math.max(S.cash, 600); roll(); save(); });
window.kitchen = { state: () => S, E, starter, showcase, tap, ghosts: currentGhosts, at: (k) => pointFor(k), active: () => active, build: (v = true) => { open = v; active = null; render(); }, extend: (from, ...pts) => lay(from, ...pts) };

function fit() {
  const small = innerWidth < 500, k = small ? Math.min(innerWidth / 390, innerHeight / 844) : 1;
  phone.style.transformOrigin = 'top left';
  phone.style.transform = small ? `scale(${k})` : '';
  phone.style.marginLeft = small ? `${(innerWidth - 390 * k) / 2}px` : '';
  phone.parentElement.style.height = small ? `${844 * k}px` : '';
}
addEventListener('resize', fit); fit();
$('#cash').textContent = money(S.cash);
render();
if (!Object.keys(S.belts).length && !params.has('empty')) starter();
requestAnimationFrame(frame);
