// #90 build palette preview: the #89 guest room (door S3, hatches W2in,W3out,W4in,
// as in content/guest_room.json) with the Shop and inventory gone. Pieces are bought
// as they are placed, from a palette that is the wood dock without stock counts.
// Floor paint is the palette's second tab and is paid per tile painted.
// There is no Edit mode: the room keeps running while you build. Guests walk in, eat
// and leave; any layout is allowed, a guest with no way to a stool or the door
// panics, and you can drag a guest to rescue them.
// UI comes from the shared kit (../ui-kit/): HUD capsules, sheet, catalog, GameButton
// tones, chips, tips and the round close. World art is the game's native catalog.
import manifest from '../../godot/assets/catalog/manifest.json';
import tipsManifest from '../../godot/assets/tips/manifest.json';
import kitInfo from '../guest-room-89-preview/kit/kit.json';
import goodsManifest from '../../godot/assets/ui/editor-goods/manifest.json';

const files = import.meta.glob('../../godot/assets/catalog/sprites/**/*.png', { eager: true, query: '?url', import: 'default' });
const tipFiles = import.meta.glob('../../godot/assets/tips/sprites/*.png', { eager: true, query: '?url', import: 'default' });
const kitFiles = import.meta.glob('../guest-room-89-preview/kit/*.png', { eager: true, query: '?url', import: 'default' });
const patternFiles = import.meta.glob('../../godot/assets/ui/floor-patterns/*.png', { eager: true, query: '?url', import: 'default' });
const ATLAS = new URL('../../godot/assets/ui/editor-goods/atlas.png', import.meta.url).href;
const CASH = new URL('../ui-kit/currency/cash.png', import.meta.url).href;
const JAR = tipFiles['../../godot/assets/tips/sprites/tip-jar-empty.png'];

const $ = (s) => document.querySelector(s);
const loaded = new Map();
function img(url) { if (!loaded.has(url)) { const i = new Image(); i.src = url; loaded.set(url, i); } return loaded.get(url); }
const ready = (i) => i && i.complete && i.naturalWidth;
const KIT = {};
for (const [p, url] of Object.entries(kitFiles)) KIT[p.split('/').pop().slice(0, -4)] = img(url);
const PATTERN = {};
for (const [p, url] of Object.entries(patternFiles)) PATTERN[p.split('/').pop().slice(0, -4)] = url;

// ---------------------------------------------------------------- balance (preview)
// Piece prices are today's shop.json costs. Floor styles keep floor_styles.json's
// order and relative price; one tile costs about a fiftieth of the old style price.
const GOODS = [
  { id: 'stool', name: 'Stool', art: 'stool-wood', price: 80, kind: 'seat' },
  { id: 'plant', name: 'Plant', art: 'plant-angular', price: 180, kind: 'decor' },
  { id: 'crate', name: 'Crate', art: 'crate-wood', price: 90, kind: 'decor' },
  { id: 'barrel', name: 'Barrel', art: 'barrel-wood', price: 160, kind: 'decor' },
  { id: 'jar', name: 'Tip jar', art: 'tip-jar', price: 250, kind: 'decor', once: true },
];
const FLOORS = [
  { id: 'cream', name: 'Cream', price: 0 },
  { id: 'linen', name: 'Linen', price: 5 },
  { id: 'terracotta', name: 'Terracotta', price: 8 },
  { id: 'jade', name: 'Jade', price: 8 },
  { id: 'checker', name: 'Harbor', price: 10 },
  { id: 'blue-wave', name: 'Wave', price: 12 },
  { id: 'petal', name: 'Petal', price: 13 },
];
const good = (id) => GOODS.find((g) => g.id === id);
const floorOf = (id) => FLOORS.find((f) => f.id === id);
const money = (n) => n.toLocaleString('en-US');

// ---------------------------------------------------------------- room geometry (from #89)
const N = 7, WALL = 0.42, STREET = 2.5, NIGHT = '#151b3c';
const canvas = $('#view'), ctx = canvas.getContext('2d');
const scale = devicePixelRatio || 1;
canvas.width = 390 * scale; canvas.height = 844 * scale;
const cell = 390 / (N + 2 * WALL);
const origin = { x: WALL * cell, y: 3.1 * cell };
const base = (x, y) => ({ x: origin.x + (x + 0.5) * cell, y: origin.y + (y + 0.5) * cell });
const SOUTH = N - 0.5 + 0.13;
const westX = origin.x - WALL * cell / 2, eastX = origin.x + N * cell + WALL * cell / 2;
const DOOR = { wall: 'S', at: 3 };
const HATCHES = [{ wall: 'W', at: 2, kind: 'in' }, { wall: 'W', at: 3, kind: 'out' }, { wall: 'W', at: 4, kind: 'in' }];

const loop = [];
for (let x = 1; x <= 5; x++) loop.push([x, 2]);
for (let y = 3; y <= 4; y++) loop.push([5, y]);
for (let x = 4; x >= 1; x--) loop.push([x, 4]);
loop.push([1, 3]);
const FACING = {};
loop.forEach(([x, y], i) => { const [nx, ny] = loop[(i + 1) % loop.length]; FACING[`${x},${y}`] = nx > x ? 'east' : nx < x ? 'west' : ny > y ? 'south' : 'north'; });
const BELT = { east: 'S', north: 'E', west: 'N', south: 'W' };
const CORNER = { 'south:east': ['belt-corner-n-e', 'S'], 'east:north': ['belt-corner-n-e', 'E'], 'north:west': ['belt-corner-n-e', 'N'], 'west:south': ['belt-corner-n-e', 'W'],
  'west:north': ['belt-corner-e-n', 'S'], 'south:west': ['belt-corner-e-n', 'E'], 'east:south': ['belt-corner-e-n', 'N'], 'north:east': ['belt-corner-e-n', 'W'] };
const chutes = HATCHES.map(({ at, kind }) => ({ x: 0, y: at, kind, facing: kind === 'in' ? 'east' : 'west' }));

const key = (x, y) => `${x},${y}`;
const BELTS = new Set(loop.map(([x, y]) => key(x, y)));
const FIXED = new Set([...BELTS, ...chutes.map((c) => key(c.x, c.y)), key(2, 3), key(3, 3), key(4, 3)]); // loop, chutes, the loop's inside
const DOORSTEP = key(DOOR.at, N - 1);
const inside = (x, y) => x >= 0 && y >= 0 && x < N && y < N;
const STEPS = [[1, 0], [-1, 0], [0, 1], [0, -1]];

// ---------------------------------------------------------------- state
const SAVE = 'sushi-loop-build-palette-90-v1';
const START = () => ({
  cash: 600,
  items: [{ id: 'stool', x: 1, y: 1, dir: 'S' }, { id: 'stool', x: 5, y: 1, dir: 'S' }, { id: 'stool', x: 2, y: 5, dir: 'N' }, { id: 'stool', x: 4, y: 5, dir: 'N' }],
  floor: Array.from({ length: N * N }, () => 'cream'),
});
let S = (() => { if (new URLSearchParams(location.search).has('fresh')) return START(); try { return JSON.parse(localStorage.getItem(SAVE)) || START(); } catch { return START(); } })();
const save = () => localStorage.setItem(SAVE, JSON.stringify(S));
const CALM = new URLSearchParams(location.search).has('calm');   // tests: no guests unless added
let open = false, tab = 'layout', brush = null, selected = null;   // selected: a placed piece or a guest
const isGuest = (o) => !!o && 'art' in o;
let drag = null;              // { from: 'palette'|'room', good, item?, px, py, cell, valid, reason }
let shownCash = S.cash;

// ---------------------------------------------------------------- rules
const itemAt = (x, y, skip) => S.items.find((it) => it !== skip && it.x === x && it.y === y);
const touchesBelt = (x, y) => STEPS.some(([dx, dy]) => BELTS.has(key(x + dx, y + dy)));
// Why a piece can't go on (x, y), or '' if it can. `moving` is the placed piece being moved.
function refusal(g, x, y, moving) {
  if (!inside(x, y)) return 'Place it on the floor';
  if (FIXED.has(key(x, y))) return 'The belt runs here';
  if (key(x, y) === DOORSTEP) return 'Keep the doorway clear';
  if (itemAt(x, y, moving)) return 'Something is already here';
  if (g.kind === 'seat' && !touchesBelt(x, y)) return 'A stool must touch the belt';
  if (guests.some((q) => q !== carried && !q.seat && q.state !== 'street' && Math.round(q.x) === x && Math.round(q.y) === y)) return 'A guest is standing here';
  return '';   // any layout is allowed: a blocked guest panics and can be dragged out
}
const placedOnce = (g) => g.once && S.items.some((it) => it.id === g.id);
function faceBelt(x, y) {
  if (BELTS.has(key(x, y + 1))) return 'S';
  if (BELTS.has(key(x, y - 1))) return 'N';
  if (BELTS.has(key(x + 1, y))) return 'E';
  if (BELTS.has(key(x - 1, y))) return 'W';
  return 'S';
}

// ---------------------------------------------------------------- guests (the room keeps running)
// A guest walks in through the door, takes a free stool it can reach, eats, pays and
// leaves. Nothing about a layout is refused for their sake: a guest with no way to a
// stool waits puzzled at the door and leaves; one with no way to its goal or the door
// panics until the way opens or you carry them out.
const ARTS = ['customer-rosa', 'customer-ellis', 'customer-samir', 'customer-june'];
const MEAL = 12, BILL = 14, SPEED = 1.8, ARRIVE_EVERY = 5, DOOR_WAIT = 4;
const STREET_Y = N + 0.9;
let guests = [], carried = null, nextGuest = 2, clock = 0, arrivalAt = 1.5;
const isSeat = (it) => good(it.id).kind === 'seat';
const walkable = (x, y) => inside(x, y) && !FIXED.has(key(x, y)) && !itemAt(x, y);
const taken = (stool, skip) => guests.some((q) => q !== skip && (q.seat === stool || q.target === stool));
// Breadth-first path over open floor from (x, y) to the first tile `goal` accepts.
// A goal tile need not be walkable itself (a stool is entered as the last step).
function pathTo(x, y, goal) {
  const from = key(x, y), prev = new Map([[from, null]]), todo = [[x, y]];
  while (todo.length) {
    const [cx, cy] = todo.shift();
    if (goal(cx, cy) && key(cx, cy) !== from) { const out = []; for (let k = key(cx, cy); k !== from; k = prev.get(k)) out.unshift(k.split(',').map(Number)); return out; }
    for (const [dx, dy] of STEPS) {
      const nx = cx + dx, ny = cy + dy, k = key(nx, ny);
      if (prev.has(k)) continue;
      if (walkable(nx, ny) || goal(nx, ny)) { prev.set(k, key(cx, cy)); todo.push([nx, ny]); }   // a goal tile is returned when reached, never walked through
    }
  }
  return goal(x, y) ? [] : null;
}
const freeStoolAt = (x, y, q) => { const it = itemAt(x, y); return it && isSeat(it) && !taken(it, q) ? it : null; };
// Pick what a standing guest does next: a stool while hungry, otherwise the door.
function decide(q) {
  q.target = null; q.path = null;
  const tx = Math.round(q.x), ty = Math.round(q.y);
  if (!q.ate) {
    const path = pathTo(tx, ty, (x, y) => !!freeStoolAt(x, y, q));
    if (path && path.length) { const [sx, sy] = path[path.length - 1]; q.target = itemAt(sx, sy); return go(q, 'toSeat', path); }
    if (q.state === 'arriving' || q.state === 'waiting') {           // at the door: wait, then give up
      if (q.state !== 'waiting') { q.state = 'waiting'; q.waitLeft = DOOR_WAIT; q.bubble = 'puzzled'; q.bubbleAt = clock; }
      return;
    }
  }
  if (key(tx, ty) === DOORSTEP) return go(q, 'leaving', []);
  const out = pathTo(tx, ty, (x, y) => key(x, y) === DOORSTEP);
  if (out) return go(q, 'leaving', out);
  if (q.state !== 'trapped') { q.state = 'trapped'; q.bubble = 'panic'; q.bubbleAt = clock; }
}
function go(q, state, path) { q.state = state; q.bubble = null; q.path = path; }
function addGuest(opts = {}) {
  const q = { n: nextGuest++, art: ARTS[nextGuest % ARTS.length], x: DOOR.at, y: STREET_Y, dir: 'N', state: 'arriving', path: [[DOOR.at, N - 1]], seat: null, target: null, ate: false, eatLeft: MEAL, born: clock, ...opts };
  guests.push(q); return q;
}
function seatGuest(q, stool) { Object.assign(q, { seat: stool, target: null, path: null, state: 'seated', bubble: null, x: stool.x, y: stool.y, since: clock }); }
function standUp(q) { const st = q.seat; q.seat = null; q.x = st.x; q.y = st.y; q.state = 'standing'; decide(q); }
function stepGuests(dt) {
  clock += dt;
  if (!CALM && clock >= arrivalAt) {
    arrivalAt = clock + ARRIVE_EVERY;
    if (guests.length < S.items.filter(isSeat).length + 1) addGuest();
  }
  for (const q of [...guests]) {
    if (q === carried) continue;
    if (q.state === 'seated') {
      if (!S.items.includes(q.seat)) { standUp(q); continue; }
      q.dir = q.seat.dir; q.x = q.seat.x; q.y = q.seat.y;
      q.eatLeft -= dt;
      if (q.eatLeft <= 0) { q.ate = true; S.cash += BILL; save(); roll(); rise(base(q.x, q.y - 1.6), BILL); renderBand(); standUp(q); }
      continue;
    }
    if (q.state === 'waiting') { q.waitLeft -= dt; if (q.waitLeft <= 0) { q.ate = true; q.bubble = null; decide(q); } else if ((q.retry = (q.retry || 0) - dt) <= 0) { q.retry = 0.5; decide(q); } continue; }
    if (q.state === 'trapped') { if ((q.retry = (q.retry || 0) - dt) <= 0) { q.retry = 0.5; decide(q); } continue; }
    if (q.state === 'out') { q.y += SPEED * dt; q.dir = 'S'; if (q.y > STREET_Y + 0.4) guests.splice(guests.indexOf(q), 1); continue; }
    if (q.state === 'standing') { decide(q); continue; }
    // walking along a path of tile centres
    if (q.state === 'toSeat' && (!S.items.includes(q.target) || taken(q.target, q))) { decide(q); continue; }
    if (!q.path || !q.path.length) {
      if (q.state === 'arriving') { decide(q); continue; }
      if (q.state === 'toSeat') { const st = freeStoolAt(Math.round(q.x), Math.round(q.y), q); if (st) seatGuest(q, st); else decide(q); continue; }
      if (q.state === 'leaving') { q.state = 'out'; continue; }
      decide(q); continue;
    }
    const [nx, ny] = q.path[0];
    const last = q.path.length === 1 && q.state === 'toSeat';
    if (q.state !== 'arriving' && !walkable(nx, ny) && !(last && freeStoolAt(nx, ny, q))) { decide(q); continue; }   // the way changed under them
    const dx = nx - q.x, dy = ny - q.y, d = Math.hypot(dx, dy), go = SPEED * dt;
    if (Math.abs(dx) > 0.01) q.dir = dx > 0 ? 'E' : 'W'; else if (Math.abs(dy) > 0.01) q.dir = dy > 0 ? 'S' : 'N';
    if (d <= go) { q.x = nx; q.y = ny; q.path.shift(); } else { q.x += dx / d * go; q.y += dy / d * go; }
  }
}
// Start with two guests already eating, so the room is visibly running.
if (!CALM) for (const st of S.items.filter(isSeat).slice(0, 2)) { const q = addGuest(); seatGuest(q, st); q.eatLeft = 4 + 4 * Math.random(); }

// ---------------------------------------------------------------- drawing
function sprite(id, at, { clip, dir = 'S', t = 0, alpha = 1, grow = 1 } = {}) {
  let o, c, d, url, k;
  if (id === 'tip-jar') { o = tipsManifest.objects['tip-jar']; c = o.clips.static; d = c.directions.S; url = tipFiles[`../../godot/assets/tips/${d.image}`]; k = cell / tipsManifest.cellSize; }
  else { o = manifest.objects[id]; c = clip ? o.clips[clip] : Object.values(o.clips)[0]; d = c.directions[dir] || Object.values(c.directions)[0]; url = files[`../../godot/assets/catalog/${d.image}`]; k = cell / manifest.cellSize; }
  const im = img(url); if (!ready(im)) return;
  const frameSize = d.frameSize || o.frameSize, root = d.root || o.root;
  const cols = d.columns || 1, rows = d.rows || 1, atlas = d.atlasSize || [im.naturalWidth, im.naturalHeight];
  const fw = atlas[0] / cols, fh = atlas[1] / rows;
  const frame = c.static || !c.frames ? 0 : c.loop === false ? Math.min(c.frames - 1, Math.floor(t * (c.fps || 12))) : Math.floor(t * (c.fps || 12)) % c.frames;
  const sx = (frame % cols) * fw, sy = Math.floor(frame / cols) * fh;
  ctx.save(); ctx.globalAlpha = alpha;
  ctx.translate(at.x, at.y); ctx.scale(grow, grow);
  ctx.drawImage(im, sx, sy, fw, fh, -root[0] * k, -root[1] * k, frameSize[0] * k, frameSize[1] * k);
  ctx.restore();
}
function kit(id, at) {
  const im = KIT[id]; if (!ready(im)) return;
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')];
  const k = cell / kitInfo.cellSize, [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  ctx.drawImage(im, at.x - rx * k, at.y - ry * k, fw * k, fh * k);
}
function tile(x, y, pattern) {
  if (pattern === 'cream') return sprite('floor-cream', base(x, y));
  const im = img(PATTERN[pattern]); if (!ready(im)) return sprite('floor-cream', base(x, y));
  ctx.drawImage(im, origin.x + x * cell, origin.y + y * cell, cell + 0.5, cell + 0.5);
}
function mark(x, y, ok) {
  ctx.save();
  ctx.fillStyle = ok ? 'rgba(111,224,140,.42)' : 'rgba(255,95,72,.42)';
  ctx.strokeStyle = ok ? '#2c6b34' : '#b84432'; ctx.lineWidth = 2;
  ctx.beginPath(); ctx.roundRect(origin.x + x * cell + 3, origin.y + y * cell + 3, cell - 6, cell - 6, 8); ctx.fill(); ctx.stroke();
  ctx.restore();
}
const STREET_PROPS = [['street-lantern-S', 0.1, N + 0.25], ['street-lantern-S', 5.9, N + 0.25], ['street-lantern-S', 1.6, N + 1.45], ['street-lantern-S', 4.6, N + 1.45], ['planter-S', 0.15, N + 1.5], ['bench-S', 5.65, N + 1.5]];

let lastT = 0;
function frame(now) {
  requestAnimationFrame(frame);       // first, so one bad draw never freezes the view
  const t = now / 1000;
  stepGuests(Math.min(0.1, lastT ? t - lastT : 0)); lastT = t;
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.fillStyle = NIGHT; ctx.fillRect(0, 0, 390, 844);
  for (let y = N - 1; y <= N + Math.ceil(STREET); y++) for (let x = -1; x <= N; x++) kit('boardwalk-S', base(x, y));
  const fadeTop = origin.y + (N + STREET - 1.1) * cell, fadeEnd = origin.y + (N + STREET + 0.2) * cell;
  const fade = ctx.createLinearGradient(0, fadeTop, 0, fadeEnd);
  fade.addColorStop(0, 'rgba(21,27,60,0)'); fade.addColorStop(1, NIGHT);
  ctx.fillStyle = fade; ctx.fillRect(0, fadeTop, 390, 844 - fadeTop);

  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) tile(x, y, S.floor[y * N + x]);
  for (let x = -1; x <= N; x++) { sprite('backdrop-wall', base(x, -0.5)); kit('north-wall-S', base(x, -0.5)); }

  // Drop target under the dragged piece, and the selected piece's tile.
  if (drag && drag.cell) mark(drag.cell.x, drag.cell.y, drag.valid);
  if (selected && isGuest(selected) && !guests.includes(selected)) selected = null;   // walked out
  if (selected && isGuest(selected) && !drag) {   // a selected guest: a cream ring at their feet that walks with them
    const b = base(selected.x, selected.y);
    ctx.save(); ctx.fillStyle = 'rgba(255,241,211,.5)'; ctx.strokeStyle = '#fff1d3'; ctx.lineWidth = 3; ctx.shadowColor = '#592c10'; ctx.shadowBlur = 4;
    ctx.beginPath(); ctx.ellipse(b.x, b.y + 0.08 * cell, 0.42 * cell, 0.24 * cell, 0, 0, Math.PI * 2); ctx.fill(); ctx.stroke(); ctx.restore();
  } else if (selected && !drag) {
    ctx.save(); ctx.fillStyle = 'rgba(255,241,211,.55)'; ctx.strokeStyle = '#fff1d3'; ctx.lineWidth = 3; ctx.shadowColor = '#592c10'; ctx.shadowBlur = 4;
    ctx.beginPath(); ctx.roundRect(origin.x + selected.x * cell + 2, origin.y + selected.y * cell + 2, cell - 4, cell - 4, 9); ctx.fill(); ctx.stroke(); ctx.restore();
  }

  const fadeObjects = brush ? 0.28 : 1;
  const items = [];
  loop.forEach(([x, y], i) => {
    const [px, py] = loop[(i + loop.length - 1) % loop.length];
    const flow = FACING[key(px, py)], out = FACING[key(x, y)];
    const [id, dir] = flow === out ? ['belt-straight-e', BELT[out]] : CORNER[`${flow}:${out}`];
    items.push({ y, order: 0, draw: () => sprite(id, base(x, y), { dir, alpha: fadeObjects }) });
    if (i % 3 === 0) items.push({ y, order: 2, draw: () => { const b = base(x, y); sprite('dish-salmon', { x: b.x, y: b.y - 57.3 * cell / 128 }, { alpha: fadeObjects }); } });
  });
  for (const c of chutes) {
    const id = c.kind === 'in' ? 'belt-start-e' : 'belt-end-e';
    items.push({ y: c.y, order: 0, draw: () => sprite(id, base(c.x, c.y), { dir: BELT[c.facing], alpha: fadeObjects }) });
  }
  for (const it of S.items) {
    if (drag && drag.item === it) continue;
    const g = good(it.id);
    const grow = it.born ? popScale((now - it.born) / 1000) : 1;
    items.push({ y: it.y, order: 1, draw: () => sprite(g.art, base(it.x, it.y), { dir: it.dir, t, alpha: fadeObjects, grow }) });
  }
  for (const q of guests) {
    if (q === carried) continue;
    const seated = q.state === 'seated';
    const clip = seated ? (clock - q.since < 1 ? 'sit-down' : 'eat') : q.state === 'trapped' ? 'restless' : q.path && q.path.length || q.state === 'out' ? 'walk' : 'stand';
    const ct = clip === 'sit-down' ? clock - q.since : t + q.n * 0.37;
    const at = base(q.x, q.y);
    items.push({ y: q.y + (seated ? 0.01 : 0.02), order: 3, draw: () => sprite(q.art, at, { clip, dir: q.dir, t: ct, alpha: fadeObjects }) });
    // Bubbles draw over everything, so a guest waiting under the door frame still shows one.
    if (q.bubble) items.push({ y: 98, order: 9, draw: () => sprite(`bubble-${q.bubble}`, at, { clip: clock - q.bubbleAt < 1 ? 'appear' : 'idle', t: clock - q.bubbleAt < 1 ? clock - q.bubbleAt : t }) });
  }
  if (drag && drag.guest) {   // a carried guest dangles under the finger, above everything
    const q = drag.guest;
    const at = drag.cell ? base(drag.cell.x, drag.cell.y) : { x: drag.px, y: drag.py };   // snaps to the marked tile
    items.push({ y: 99, order: 9, draw: () => sprite(q.art, at, { clip: 'restless', dir: 'S', t, alpha: drag.cell && !drag.valid ? 0.6 : 1 }) });
  }
  if (drag && drag.cell && drag.good) {
    const g = drag.good, c = drag.cell;
    const dir = drag.item ? drag.item.dir : g.kind === 'seat' ? faceBelt(c.x, c.y) : 'S';
    items.push({ y: c.y, order: 1.5, draw: () => sprite(g.art, base(c.x, c.y), { dir, t, alpha: drag.valid ? 0.85 : 0.5 }) });
  }
  const lanterns = [];
  for (const [id, x, y] of STREET_PROPS) {
    if (Math.abs(x - DOOR.at) < 1.1 && y < N + 1) continue;
    items.push({ y, order: 1, draw: () => kit(id, base(x, y)) });
    if (id === 'street-lantern-S') lanterns.push(base(x, y));
  }
  for (let y = 0; y < N; y++) for (const side of ['W', 'E']) {
    const at = { x: side === 'W' ? westX : eastX, y: base(0, y).y };
    items.push({ y, order: 4, draw: () => kit(y % 2 ? 'wall-E' : 'wall-post-E', at) });
  }
  for (let x = 0; x < N; x++) if (x !== DOOR.at) items.push({ y: N, order: 4, draw: () => kit(x % 2 ? 'wall-S' : 'wall-post-S', base(x, SOUTH)) });
  items.push({ y: N, order: 4, draw: () => { kit('corner-S', { x: westX, y: base(0, SOUTH).y }); kit('corner-S', { x: eastX, y: base(0, SOUTH).y }); } });
  const door = base(DOOR.at, SOUTH);
  items.push({ y: N, order: 4, draw: () => kit('door-N', door) });
  for (const s of [-1, 1]) items.push({ y: N, order: 5, draw: () => sprite('lantern-gold', { x: door.x + s * 0.8 * cell, y: door.y + 0.1 * cell }, { t }) });
  for (const h of HATCHES) items.push({ y: h.at, order: 4.5, draw: () => kit(`hatch-${h.kind}-E`, { x: origin.x - 0.2 * cell, y: base(0, h.at).y }) });
  items.sort((a, b) => a.y - b.y || a.order - b.order);
  for (const it of items) it.draw();

  ctx.save(); ctx.globalCompositeOperation = 'lighter';
  ctx.beginPath(); ctx.rect(0, origin.y + (N + 0.28) * cell, 390, 844); ctx.clip();
  for (const l of lanterns) {
    const g = ctx.createRadialGradient(l.x, l.y, 0, l.x, l.y, 1.3 * cell);
    g.addColorStop(0, 'rgba(255,160,60,.2)'); g.addColorStop(1, 'rgba(255,160,60,0)');
    ctx.fillStyle = g; ctx.fillRect(l.x - 1.3 * cell, l.y - 1.3 * cell, 2.6 * cell, 2.6 * cell);
  }
  ctx.restore();
}
// UiMotion pop: overshoot then settle.
function popScale(s) { if (s >= 0.32) return 1; const q = s / 0.32; return q < 0.6 ? 0.6 + 0.55 * (q / 0.6) : 1.15 - 0.15 * ((q - 0.6) / 0.4); }

// ---------------------------------------------------------------- UI
const phone = $('#phone'), band = $('#band'), palette = $('#palette');
$('#cashIcon').src = CASH; $('#sell img').src = CASH;
const toPhone = (e) => { const r = phone.getBoundingClientRect(); return { x: (e.clientX - r.left) * 390 / r.width, y: (e.clientY - r.top) * 844 / r.height }; };
const cellAt = (p) => ({ x: Math.floor((p.x - origin.x) / cell), y: Math.floor((p.y - origin.y) / cell) });
const overPalette = (p) => !palette.hidden && p.y >= palette.offsetTop;

function thumb(g) {
  if (g.id === 'jar') return `<span class="thumb jar" style="background-image:url(${JAR})"></span>`;
  const [x, y, w] = goodsManifest.sprites[g.art].region, s = 70 / w, [aw, ah] = goodsManifest.atlas_size;
  return `<span class="thumb" style="background-image:url(${ATLAS});background-size:${aw * s}px ${ah * s}px;background-position:${-x * s}px ${-y * s}px"></span>`;
}
function renderBand() {
  const keep = band.scrollLeft;
  if (tab === 'layout') {
    band.innerHTML = GOODS.map((g) => {
      const done = placedOnce(g), short = !done && g.price > S.cash;
      const chip = done ? `<span class="ui-chip ok">Placed</span>` : `<span class="ui-chip${short ? ' short' : ''}"><img src="${CASH}" alt="">${money(g.price)}</span>`;
      return `<button class="good${short ? ' short' : ''}${done ? ' done' : ''}" data-good="${g.id}" aria-label="${g.name}, ${done ? 'placed' : `$${g.price}`}. Drag up into the room to buy">${thumb(g)}<span class="name">${g.name}</span>${chip}</button>`;
    }).join('');
  } else {
    band.innerHTML = FLOORS.map((f) => {
      const chip = f.price ? `<span class="ui-chip${f.price > S.cash ? ' short' : ''}"><img src="${CASH}" alt="">${f.price}</span>` : `<span class="ui-chip">Free</span>`;
      return `<button class="good${brush === f.id ? ' brush' : ''}" data-floor="${f.id}" aria-pressed="${brush === f.id}" aria-label="${f.name} floor, ${f.price ? `$${f.price} a tile` : 'free'}"><span class="tile" style="background-image:url(${PATTERN[f.id]})"></span><span class="name">${f.name}</span>${chip}</button>`;
    }).join('');
  }
  band.scrollLeft = keep;
}
function render() {
  palette.hidden = !open;
  $('#buildLabel').textContent = open ? 'Hide' : 'Build';
  $('#build').setAttribute('aria-expanded', open);
  document.querySelectorAll('.tabs .ui-btn').forEach((b) => { const on = b.dataset.tab === tab; b.classList.toggle('selected', on); b.setAttribute('aria-selected', on); });
  renderBand();
  const ins = $('#instruction');
  ins.hidden = !(open && tab === 'floor' && !insHidden);
  ins.textContent = brush ? 'paint the floor' : 'select a tile pattern';
  const x = $('#brushX'); x.hidden = !(open && brush);
  x.style.top = (palette.offsetTop - 54) + 'px';
  renderActions();
}
function renderActions() {
  const a = $('#actions');
  if (!selected || isGuest(selected) || drag) { a.hidden = true; return; }
  const g = good(selected.id);
  a.hidden = false;
  const b = base(selected.x, selected.y);
  a.style.left = Math.max(110, Math.min(280, b.x)) + 'px';
  a.style.top = (b.y - 1.55 * cell - 50) + 'px';
  const turn = $('#turn');
  turn.setAttribute('aria-disabled', g.id === 'jar');
  $('#sell').innerHTML = `Sell&nbsp;<img src="${CASH}" alt="">${money(g.price)}`;
  $('#sell').setAttribute('aria-label', `Sell for $${g.price}`);
}
let insHidden = false;

// UiMotion count: the cash pill rolls to the new balance.
function roll() {
  const from = shownCash, to = S.cash, t0 = performance.now(), el = $('#cash');
  shownCash = to;
  const step = (t) => { const q = Math.min(1, (t - t0) / 450); el.textContent = money(Math.round(from + (to - from) * q)); if (q < 1) requestAnimationFrame(step); };
  requestAnimationFrame(step);
  $('.hud .cash').animate([{ transform: 'scale(1)' }, { transform: 'scale(1.08)' }, { transform: 'scale(1)' }], { duration: 260 });
}
function rise(at, amount) {
  const el = document.createElement('div');
  el.className = 'rise' + (amount > 0 ? ' gain' : '');
  el.innerHTML = `${amount > 0 ? '+' : '−'}<img src="${CASH}" alt="">${money(Math.abs(amount))}`;
  el.style.left = Math.max(40, Math.min(350, at.x)) + 'px'; el.style.top = at.y + 'px';
  phone.append(el);
  el.animate([{ opacity: 0, translate: '0 6px' }, { opacity: 1, translate: '0 -6px', offset: 0.2 }, { opacity: 0, translate: '0 -44px' }], { duration: 1100, easing: 'ease-out' }).finished.then(() => el.remove());
}
function callout(text, at, warn = true) {
  phone.querySelectorAll('.callout').forEach((e) => e.remove());
  const el = document.createElement('div');
  el.className = 'callout ui-tip' + (warn ? ' warn' : '');
  el.textContent = text;
  el.style.top = (at.y - 48) + 'px';
  phone.append(el); clampX(el, at.x); setTimeout(() => el.remove(), 2200);
}
function commit() { save(); roll(); render(); }

// ---------------------------------------------------------------- HUD
// Build only folds the palette away or brings it back: the room never pauses.
$('#build').addEventListener('click', () => { open = !open; brush = null; insHidden = false; render(); });
$('#pier').addEventListener('click', (e) => { const r = e.currentTarget; callout('The pier is not in this preview', { x: r.offsetLeft + r.offsetWidth / 2 + 40, y: r.offsetTop + 104 }, false); });
document.querySelectorAll('.tabs .ui-btn').forEach((b) => b.addEventListener('click', () => {
  if (tab === b.dataset.tab) return;
  tab = b.dataset.tab; brush = null; selected = null; insHidden = false; band.scrollLeft = 0; render();
}));
$('#brushX').addEventListener('click', () => { brush = null; render(); });
$('#turn').addEventListener('click', () => {
  if (!selected || isGuest(selected) || selected.id === 'jar') return;
  const order = ['S', 'W', 'N', 'E'];
  selected.dir = order[(order.indexOf(selected.dir) + 1) % 4];
  save();
});
$('#sell').addEventListener('click', () => {
  if (!selected || isGuest(selected)) return;
  const g = good(selected.id);
  S.items = S.items.filter((it) => it !== selected);
  const sitter = guests.find((q) => q.seat === selected);
  if (sitter) standUp(sitter);          // the guest gets up, keeps their meal, and looks for another stool
  S.cash += g.price;
  rise(base(selected.x, selected.y - 1), g.price);
  selected = null; commit();
});

// ---------------------------------------------------------------- palette: drag a piece up to buy it
// Direction-locked: a mostly upward drag lifts the piece; sideways scrolls the band.
const SLOP = 8;
let press = null;
band.addEventListener('pointerdown', (e) => {
  const btn = e.target.closest('.good'); if (!btn) return;
  press = { btn, id: btn.dataset.good, floor: btn.dataset.floor, x: e.clientX, y: e.clientY, scroll: band.scrollLeft, mode: null, pointer: e.pointerId, mouse: e.pointerType === 'mouse' };
  btn.classList.add('pressed');
});
band.addEventListener('click', (e) => {
  const btn = e.target.closest('.good'); if (!btn) return;
  if (btn.dataset.floor) { brush = brush === btn.dataset.floor ? null : btn.dataset.floor; insHidden = false; render(); return; }
  // A tap never arms a piece (native rule): say how to place it.
  const g = good(btn.dataset.good), r = btn.getBoundingClientRect(), p = toPhone({ clientX: r.left + r.width / 2, clientY: r.top });
  if (placedOnce(g)) return callout('One tip jar per room', p);
  if (g.price > S.cash) return callout(`Need $${money(g.price - S.cash)} more`, p);
  callout('Drag it up into the room', p, false);
});
window.addEventListener('pointermove', (e) => {
  if (press && !press.mode) {
    const dx = e.clientX - press.x, dy = e.clientY - press.y;
    if (Math.hypot(dx, dy) < SLOP) return;
    press.btn.classList.remove('pressed');
    if (press.id && -dy > Math.abs(dx)) {
      const g = good(press.id), p = toPhone(e);
      if (placedOnce(g)) { press.mode = 'done'; return callout('One tip jar per room', p); }
      if (g.price > S.cash) { press.mode = 'done'; return callout(`Need $${money(g.price - S.cash)} more`, p); }
      press.mode = 'lift'; selected = null;
      drag = { from: 'palette', good: g, cell: null, valid: false };
      setLift(g);
      $('#lift').hidden = false;
    } else press.mode = 'scroll';
  }
  if (press && press.mode === 'scroll' && press.mouse) band.scrollLeft = press.scroll - (e.clientX - press.x);
  if (drag) moveDrag(toPhone(e));
});
function setLift(g) {
  // The lifted thumbnail is the same goods render the card shows.
  const lift = $('#lift');
  if (g.id === 'jar') { lift.src = JAR; lift.style.cssText = ''; return; }
  const [x, y, w] = goodsManifest.sprites[g.art].region, s = 76 / w, [aw, ah] = goodsManifest.atlas_size;
  lift.src = 'data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw==';
  lift.style.cssText = `background:url(${ATLAS}) ${-x * s}px ${-y * s}px/${aw * s}px ${ah * s}px no-repeat`;
}
function moveDrag(p) {
  const lift = $('#lift'), tag = $('#ghostTag');
  // The piece lands a little above the finger, so the finger never hides it.
  const aim = { x: p.x, y: p.y - 0.7 * cell };
  const c = cellAt(aim);
  if (overPalette(p) || !inside(c.x, c.y)) {
    drag.cell = null; drag.valid = false;
    if (drag.guest) { drag.px = aim.x; drag.py = aim.y; $('#ghostTag').hidden = true; return; }
    tag.hidden = true;
    lift.hidden = drag.from !== 'palette';
    lift.style.left = p.x + 'px'; lift.style.top = p.y + 'px';
    return;
  }
  lift.hidden = true;
  drag.cell = c;
  if (drag.guest) {
    drag.px = aim.x; drag.py = aim.y;
    drag.reason = guestRefusal(drag.guest, c.x, c.y);
    drag.valid = !drag.reason;
    tag.hidden = drag.valid; tag.innerHTML = drag.valid ? '' : `<span class="ui-tip warn">${drag.reason}</span>`;
    const b = base(c.x, c.y); tag.style.left = b.x + 'px'; tag.style.top = (b.y - 1.6 * cell) + 'px'; clampX(tag, b.x);
    return;
  }
  drag.reason = refusal(drag.good, c.x, c.y, drag.item);
  drag.valid = !drag.reason;
  const b = base(c.x, c.y);
  tag.hidden = false;
  tag.style.left = b.x + 'px'; tag.style.top = (b.y - 1.45 * cell) + 'px';
  tag.innerHTML = drag.valid
    ? (drag.from === 'palette' ? `<span class="ui-chip"><img src="${CASH}" alt="">${money(drag.good.price)}</span>` : '')
    : `<span class="ui-tip warn">${drag.reason}</span>`;
  clampX(tag, b.x);
}
// Keep a centred note on screen: its centre stays half its width from either edge.
function clampX(el, x) { const h = el.offsetWidth / 2 + 8; el.style.left = Math.max(h, Math.min(390 - h, x)) + 'px'; }
window.addEventListener('pointerup', (e) => endPress(e, true));
window.addEventListener('pointercancel', (e) => endPress(e, false));
function endPress(e, drop) {
  if (press) { press.btn.classList.remove('pressed'); if (press.mode) suppressClick(); press = null; }
  if (paint) endStroke();
  if (roomPress && !drag) { if (!roomPress.dead) tapRoom(roomPress); roomPress = null; render(); }
  if (!drag) return;
  const d = drag; drag = null; roomPress = null;
  $('#lift').hidden = true; $('#ghostTag').hidden = true;
  if (d.guest) return dropGuest(d, drop);
  if (drop && d.valid && d.cell) {
    if (d.from === 'palette') {
      const g = d.good;
      const it = { id: g.id, x: d.cell.x, y: d.cell.y, dir: g.kind === 'seat' ? faceBelt(d.cell.x, d.cell.y) : 'S', born: performance.now() };
      S.items.push(it); S.cash -= g.price;
      rise(base(it.x, it.y - 1), -g.price);
      selected = null;
    } else {
      Object.assign(d.item, { x: d.cell.x, y: d.cell.y, born: performance.now() });
      selected = d.item;
    }
    commit();
  } else {
    if (d.from === 'room') selected = d.item;
    if (drop && d.cell && d.reason) callout(d.reason, { x: base(d.cell.x, d.cell.y).x, y: base(d.cell.x, d.cell.y).y - 1.2 * cell });
    render();
  }
}
// A tap selects what is under the finger. Tapping the selection again switches between a
// seated guest and their stool, which share a tile.
function tapRoom({ target, was }) {
  if (isGuest(target)) selected = was === target && target.seat ? target.seat : target;
  else if (was === target) { const q = guests.find((g) => g.seat === target); if (q) selected = q; }
}
// A carried guest lands on a free stool (and sits) or on open floor (and carries on).
function guestRefusal(q, x, y) {
  if (!inside(x, y)) return 'Put them on the floor';
  if (FIXED.has(key(x, y))) return 'The belt runs here';
  const it = itemAt(x, y);
  if (it && isSeat(it)) { if (taken(it, q)) return 'Someone is sitting here'; if (q.ate) return 'They have eaten already'; return ''; }
  if (it) return 'Something is already here';
  return '';
}
function dropGuest(d, drop) {
  const q = d.guest; carried = null;
  if (drop && d.valid && d.cell) {
    const it = itemAt(d.cell.x, d.cell.y);
    if (it) seatGuest(q, it);
    else { Object.assign(q, { x: d.cell.x, y: d.cell.y, seat: null, state: 'standing', bubble: null }); decide(q); }
  } else {
    Object.assign(q, d.was);                 // put back exactly as they were
    if (drop && d.cell && d.reason) callout(d.reason, { x: base(d.cell.x, d.cell.y).x, y: base(d.cell.x, d.cell.y).y - 1.3 * cell });
  }
  render();
}
// A drag that started on a card must not also click it.
function suppressClick() { const stop = (ev) => { ev.stopPropagation(); ev.preventDefault(); }; window.addEventListener('click', stop, { capture: true, once: true }); setTimeout(() => window.removeEventListener('click', stop, { capture: true }), 0); }

// ---------------------------------------------------------------- room: select, move, paint
let roomPress = null, paint = null;
// The guest whose body is under the finger (art stands about 1.4 tiles tall above its feet).
function guestAt(p) {
  let best = null, bd = 1e9;
  for (const q of guests) {
    if (q.state === 'out' || q.y > N - 0.5) continue;
    const b = base(q.x, q.y), dx = Math.abs(p.x - b.x), up = b.y - p.y;
    if (dx < 0.38 * cell && up > -0.3 * cell && up < 1.5 * cell && dx + Math.abs(up - 0.6 * cell) < bd) { best = q; bd = dx + Math.abs(up - 0.6 * cell); }
  }
  return best;
}
canvas.addEventListener('pointerdown', (e) => {
  const p = toPhone(e), c = cellAt(p);
  if (open && tab === 'floor') {
    insHidden = !brush; render();       // a touch outside the palette hides "select a tile pattern" until release (#20)
    if (brush) { canvas.setPointerCapture(e.pointerId); paint = { last: null, spent: 0, at: null, stopped: false }; paintTo(c); }
    return;
  }
  // Tall pieces stand above their tile: a touch on the art one row up still picks them.
  // Guests are tap first, then drag: a tap selects a guest, and only a drag that starts
  // on the selected guest carries them. Whatever is already selected wins the press,
  // so a selected stool still moves (with its seated guest) when dragged.
  const hit = itemAt(c.x, c.y) || itemAt(c.x, c.y + 1), who = guestAt(p);
  const target = who && who === selected ? who : hit && hit === selected ? hit : who || hit;
  if (target) { roomPress = { target, was: selected, x: e.clientX, y: e.clientY }; canvas.setPointerCapture(e.pointerId); }
  if (!target) selected = null;
  else if (!isGuest(target)) selected = target;   // pieces select on press and move on drag, as before
  render();
});
canvas.addEventListener('pointermove', (e) => {
  if (paint) return paintTo(cellAt(toPhone(e)));
  if (roomPress && !roomPress.dead && !drag && Math.hypot(e.clientX - roomPress.x, e.clientY - roomPress.y) > SLOP) {
    const t = roomPress.target;
    if (isGuest(t)) {
      if (roomPress.was !== t) { roomPress.dead = true; return; }   // an unselected guest is never dragged
      drag = { guest: t, was: { x: t.x, y: t.y, seat: t.seat, state: t.state, path: t.path, target: t.target, bubble: t.bubble }, cell: null, valid: false };
      carried = t; t.seat = null; t.target = null;
    } else { drag = { from: 'room', good: good(t.id), item: t, cell: null, valid: false }; selected = null; }
    render();
  }
});
function paintTo(c) {
  if (paint.stopped) return;
  const cells = [];
  if (paint.last) { // every tile between two samples, so a fast stroke leaves no gaps
    let { x, y } = paint.last; const dx = Math.sign(c.x - x), dy = Math.sign(c.y - y);
    while (x !== c.x || y !== c.y) { if (x !== c.x) x += dx; else y += dy; cells.push({ x, y }); }
  } else cells.push(c);
  paint.last = c;
  const price = floorOf(brush).price;
  for (const { x, y } of cells) {
    if (!inside(x, y) || FIXED.has(key(x, y)) || S.floor[y * N + x] === brush) continue;
    if (price > S.cash) { paint.stopped = true; callout(`Need $${money(price - S.cash)} more`, { x: base(x, y).x, y: base(x, y).y - 0.6 * cell }); break; }
    S.floor[y * N + x] = brush; S.cash -= price; paint.spent += price; paint.at = { x, y };
    $('#cash').textContent = money(S.cash); shownCash = S.cash;
  }
}
function endStroke() {
  if (paint.spent) { rise(base(paint.at.x, paint.at.y - 0.6), -paint.spent); save(); renderBand(); }
  paint = null; insHidden = false; render();
}

// ---------------------------------------------------------------- review bar
$('#rich').addEventListener('click', () => { S.cash = 2000; commit(); });
$('#poor').addEventListener('click', () => { S.cash = 60; commit(); });
$('#reset').addEventListener('click', () => { S = START(); guests = []; selected = null; brush = null; commit(); });
$('#guest').addEventListener('click', () => addGuest());
// Test hook: the specs add and inspect guests without waiting for arrivals.
window.preview = { addGuest, guests: () => guests, seatGuest, items: () => S.items };
window.addEventListener('keydown', (e) => {
  if (e.key !== 'Escape') return;
  if (selected) selected = null; else if (brush) brush = null; else open = false;
  render();
});

// Narrow windows: scale the 390 x 844 phone to fit (pointer maths already divides by the drawn size).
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
requestAnimationFrame(frame);
