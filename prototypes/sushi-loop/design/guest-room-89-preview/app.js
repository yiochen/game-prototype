// #89 guest room preview: today's native catalog sprites laid out on a 7x7 room
// with walls on all four sides. Walls, door, hatches and the street are a
// Blender kit (blender/room_kit.py -> kit/) captured with the catalog camera.
// Outside the south wall is a boardwalk street (fits any plot) fading into night.
//
// The room is driven by two parameters, never by hard-coded positions:
//   door=S3                 the guest entrance: wall (N/E/S/W) and tile along it
//   hatches=W3in,N3in,E3out pipe hatches: wall, tile along it, in or out
// They come from the URL, the text field or clicks on the wall slots.
import manifest from '../../godot/assets/catalog/manifest.json';
import kitInfo from './kit/kit.json';

const files = import.meta.glob('../../godot/assets/catalog/sprites/**/*.png', { eager: true, query: '?url', import: 'default' });
const kitFiles = import.meta.glob('./kit/*.png', { eager: true, query: '?url', import: 'default' });
const concepts = { start: new URL('./concept/room-start-v2.png', import.meta.url).href, busy: new URL('./concept/room-busy-v2.png', import.meta.url).href };

const images = new Map();
function image(path) {
  if (!images.has(path)) { const img = new Image(); img.src = files[`../../godot/assets/catalog/${path}`]; images.set(path, img); }
  return images.get(path);
}
const KIT = {};
for (const [path, url] of Object.entries(kitFiles)) { const img = new Image(); img.src = url; KIT[path.slice(6, -4)] = img; }

const N = 7;                 // floor tiles per side
const WALL = 0.42;           // side wall strip, in tiles
const STREET = 2.5;          // boardwalk street depth below the room, in tiles
const NIGHT = '#151b3c';      // backdrop the street fades into
const canvas = document.getElementById('view');
const ctx = canvas.getContext('2d');
const scale = devicePixelRatio || 1;
canvas.width = 390 * scale; canvas.height = 844 * scale;
const cell = 390 / (N + 2 * WALL);
const origin = { x: WALL * cell, y: 3.1 * cell }; // three backdrop rows above the floor, as in the game
const base = (x, y) => ({ x: origin.x + (x + 0.5) * cell, y: origin.y + (y + 0.5) * cell });

function sprite(id, at, { clip, dir = 'S', t = 0, alpha = 1 } = {}) {
  const o = manifest.objects[id];
  const c = o.clips[clip || Object.keys(o.clips)[0]];
  const d = c.directions[dir] || Object.values(c.directions)[0];
  const img = image(d.image);
  if (!img.complete || !img.naturalWidth) return;
  const frame = c.static ? 0 : Math.floor(t * (c.fps || 12)) % c.frames;
  const fw = d.atlasSize[0] / d.columns, fh = d.atlasSize[1] / d.rows;
  const sx = (frame % d.columns) * fw, sy = Math.floor(frame / d.columns) * fh;
  const k = cell / manifest.cellSize;
  ctx.save(); ctx.globalAlpha = alpha;
  ctx.drawImage(img, sx, sy, fw, fh, at.x - o.root[0] * k, at.y - o.root[1] * k, o.frameSize[0] * k, o.frameSize[1] * k);
  ctx.restore();
}
// Kit sprites keep the catalog frame/root contract, rendered at 2x.
function kit(id, at) {
  const img = KIT[id];
  if (!img || !img.complete || !img.naturalWidth) return;
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')];
  const k = cell / kitInfo.cellSize, [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  ctx.drawImage(img, at.x - rx * k, at.y - ry * k, fw * k, fh * k);
}

// ---------------------------------------------------------------- room rules
// The fixed loop: a clockwise 5x3 ring, columns 1-5 and rows 2-4 (0-based).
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

const WALLS = ['N', 'E', 'S', 'W'];
const LIMITS = { in: 4, out: 2 };           // a plot has at most 4 inlets and 2 outlets
// A hatch needs a straight chute into the loop: side walls beside rows 2-4,
// north/south walls above/below columns 1-5. The door can use any wall tile.
const hatchSlot = (wall, at) => (wall === 'W' || wall === 'E') ? at >= 2 && at <= 4 : at >= 1 && at <= 5;

const PRESETS = {
  'start-any':  { door: 'S3', hatches: 'W3in,N3in,E3out' },
  'busy-any':   { door: 'S3', hatches: 'W3in,N2in,N4in,E2in,E3out,S5out' },
  'start-side': { door: 'S3', hatches: 'W2in,W4in,E3out' },
  'busy-side':  { door: 'S3', hatches: 'W2in,W3in,W4in,E2in,E3out,E4out' },
};

function parse(doorText, hatchText) {
  const errors = [];
  const slot = (text) => { const m = /^([NESW])([0-6])$/.exec(text); return m && { wall: m[1], at: +m[2] }; };
  const door = slot(doorText.trim().toUpperCase());
  if (!door) errors.push(`Door "${doorText}" must be a wall and a tile, like S3.`);
  const hatches = [];
  for (const part of hatchText.split(',').map(s => s.trim()).filter(Boolean)) {
    const m = /^([NESW])([0-6])(in|out)$/i.exec(part);
    if (!m) { errors.push(`Hatch "${part}" must look like W3in or E3out.`); continue; }
    hatches.push({ wall: m[1].toUpperCase(), at: +m[2], kind: m[3].toLowerCase() });
  }
  return { door, hatches, errors };
}
const format = (room) => ({ door: room.door ? `${room.door.wall}${room.door.at}` : '', hatches: room.hatches.map(h => `${h.wall}${h.at}${h.kind}`).join(',') });

function validate(room) {
  const errors = [...room.errors];
  const seen = new Set();
  for (const h of room.hatches) {
    const key = h.wall + h.at;
    if (seen.has(key)) errors.push(`Two hatches share ${key}.`);
    seen.add(key);
    if (!hatchSlot(h.wall, h.at)) errors.push(`${key}: a chute from there cannot reach the loop.`);
  }
  for (const kind of ['in', 'out']) {
    const n = room.hatches.filter(h => h.kind === kind).length;
    if (n > LIMITS[kind]) errors.push(`${n} ${kind === 'in' ? 'inlets' : 'outlets'}; a plot has at most ${LIMITS[kind]}.`);
  }
  if (!room.hatches.some(h => h.kind === 'in')) errors.push('No inlet: market plates need at least one in-hatch.');
  if (room.door && seen.has(room.door.wall + room.door.at)) errors.push(`The door and a hatch share ${room.door.wall}${room.door.at}.`);
  return errors;
}

// Chutes and stools follow from the hatches; nothing below names a position.
function plan(room) {
  const hatches = room.hatches.filter(h => hatchSlot(h.wall, h.at));
  const chutes = [];
  for (const { wall, at, kind } of hatches) {
    const cells = wall === 'W' ? [[0, at]] : wall === 'E' ? [[N - 1, at]] : wall === 'N' ? [[at, 0], [at, 1]] : [[at, N - 1], [at, N - 2]];
    const toward = { W: 'east', E: 'west', N: 'south', S: 'north' }[wall];
    const away = { east: 'west', west: 'east', south: 'north', north: 'south' }[toward];
    const ordered = kind === 'in' ? cells : [...cells].reverse();
    ordered.forEach(([x, y], i) => chutes.push({ x, y, facing: kind === 'in' ? toward : away, first: i === 0, last: i === ordered.length - 1, kind }));
  }
  const taken = new Set(chutes.map(c => `${c.x},${c.y}`));
  const stools = [];
  for (let x = 1; x <= 5; x++) { if (!taken.has(`${x},1`)) stools.push({ x, y: 1, dir: 'S' }); if (!taken.has(`${x},5`)) stools.push({ x, y: 5, dir: 'N' }); }
  return { hatches, chutes, stools };
}

// ---------------------------------------------------------------- state & input
const els = Object.fromEntries(['preset', 'doorText', 'hatchText', 'slots', 'grid', 'concept', 'errors'].map(id => [id, document.getElementById(id)]));
let room = parse('S3', '');

function setRoom(next, { fromFields = false } = {}) {
  room = next;
  const f = format(room);
  if (!fromFields) { els.doorText.value = f.door; els.hatchText.value = f.hatches; }
  const errors = validate(room);
  els.errors.textContent = errors.join(' ');
  els.errors.hidden = !errors.length;
  const q = new URLSearchParams(location.search);
  q.set('door', els.doorText.value); q.set('hatches', els.hatchText.value);
  history.replaceState(null, '', `?${q}`);
  const match = Object.entries(PRESETS).find(([, p]) => p.door === f.door && p.hatches === f.hatches);
  els.preset.value = match ? match[0] : 'custom';
  syncConcept();
}
const fromFields = () => setRoom(parse(els.doorText.value, els.hatchText.value), { fromFields: true });
els.doorText.addEventListener('input', fromFields);
els.hatchText.addEventListener('input', fromFields);
els.preset.addEventListener('change', () => { const p = PRESETS[els.preset.value]; if (p) setRoom(parse(p.door, p.hatches)); });

// Wall slot geometry: where each wall tile sits on screen, for drawing and taps.
const SOUTH = N - 0.5 + 0.13;      // south wall centre line, in base() rows
const westX = () => origin.x - WALL * cell / 2, eastX = () => origin.x + N * cell + WALL * cell / 2;
function slotCenter(wall, at) {
  if (wall === 'N') return { x: base(at, 0).x, y: origin.y - 0.45 * cell };
  if (wall === 'S') return base(at, SOUTH);
  return { x: wall === 'W' ? westX() : eastX(), y: base(0, at).y };
}
function slotAt(px, py) {
  let best = null, bestD = cell * 0.6;
  for (const wall of WALLS) for (let at = 0; at < N; at++) {
    const c = slotCenter(wall, at), d = Math.hypot(px - c.x, py - c.y);
    if (d < bestD) { best = { wall, at }; bestD = d; }
  }
  return best;
}
// A tap cycles the slot: empty -> in -> out -> door -> empty.
canvas.addEventListener('click', (e) => {
  const r = canvas.getBoundingClientRect();
  const s = slotAt((e.clientX - r.left) * 390 / r.width, (e.clientY - r.top) * 844 / r.height);
  if (!s) return;
  const hatches = room.hatches.filter(h => !(h.wall === s.wall && h.at === s.at));
  const current = room.hatches.find(h => h.wall === s.wall && h.at === s.at);
  const isDoor = room.door && room.door.wall === s.wall && room.door.at === s.at;
  let door = room.door;
  if (isDoor) door = null;
  else if (!current) hatches.push({ ...s, kind: 'in' });
  else if (current.kind === 'in') hatches.push({ ...s, kind: 'out' });
  else door = s;
  setRoom({ door, hatches, errors: [] });
});

// ---------------------------------------------------------------- draw
// A hatch's front face sits 0.36 tiles ahead of its root; place it at the floor edge.
function hatchAt(wall, at) {
  if (wall === 'N') return base(at, -0.5 - 0.36);
  if (wall === 'S') return base(at, SOUTH);
  return { x: wall === 'W' ? origin.x - 0.2 * cell : origin.x + N * cell + 0.2 * cell, y: base(0, at).y };
}
const FACE = { N: 'S', S: 'N', W: 'E', E: 'W' };          // a piece in a wall faces into the room
// Street dressing in tiles: [kit sprite, x, y]. The street starts at row N.
const STREET_PROPS = [
  ['street-lantern-S', 0.1, N + 0.25], ['street-lantern-S', 5.9, N + 0.25],
  ['street-lantern-S', 1.6, N + 1.45], ['street-lantern-S', 4.6, N + 1.45],
  ['planter-S', 0.15, N + 1.5], ['bench-S', 5.65, N + 1.5],
];
const GUESTS = ['customer-rosa', 'customer-ellis', 'customer-samir', 'customer-june'];

// The arriving guest's path, in tiles, from the door's outside to the room.
function arrival(door) {
  const { wall, at } = door;
  if (wall === 'S') return [[-1.5, N + 0.9], [at, N + 0.9], [at, N - 1.5]];
  if (wall === 'N') return [[at, -0.7], [at, 0.6]];
  if (wall === 'W') return [[-0.9, at], [0.6, at]];
  return [[N - 0.1, at], [N - 1.6, at]];
}
function along(path, t) {
  const legs = path.slice(1).map((p, i) => Math.hypot(p[0] - path[i][0], p[1] - path[i][1]));
  const total = legs.reduce((a, b) => a + b, 0);
  let d = (t * 1.2) % (total + 1.5);                  // 1.2 tiles/s, then a short pause
  for (let i = 0; i < legs.length; i++) {
    if (d <= legs[i]) {
      const [a, b] = [path[i], path[i + 1]], k = d / legs[i];
      const dir = b[0] > a[0] ? 'E' : b[0] < a[0] ? 'W' : b[1] > a[1] ? 'S' : 'N';
      return { x: a[0] + (b[0] - a[0]) * k, y: a[1] + (b[1] - a[1]) * k, dir };
    }
    d -= legs[i];
  }
  return null;
}

function frame(now) {
  const t = now / 1000;
  const { hatches, chutes, stools } = plan(room);
  const door = room.door;
  const isDoor = (wall, at) => door && door.wall === wall && door.at === at;
  ctx.setTransform(scale, 0, 0, scale, 0, 0);

  // Outside: night backdrop, then the boardwalk street, fading out at its far edge.
  ctx.fillStyle = NIGHT; ctx.fillRect(0, 0, 390, 844);
  for (let y = N - 1; y <= N + Math.ceil(STREET); y++) for (let x = -1; x <= N; x++) kit('boardwalk-S', base(x, y));
  const fadeTop = origin.y + (N + STREET - 1.1) * cell, fadeEnd = origin.y + (N + STREET + 0.2) * cell;
  const fade = ctx.createLinearGradient(0, fadeTop, 0, fadeEnd);
  fade.addColorStop(0, 'rgba(21,27,60,0)'); fade.addColorStop(1, NIGHT);
  ctx.fillStyle = fade; ctx.fillRect(0, fadeTop, 390, 844 - fadeTop);

  // Floor and the north wall: the game's backdrop gives the roof, the kit the wall.
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) sprite('floor-cream', base(x, y));
  for (let x = -1; x <= N; x++) { sprite('backdrop-wall', base(x, -0.5)); kit('north-wall-S', base(x, -0.5)); }
  if (els.grid.checked) {
    ctx.strokeStyle = 'rgba(120,80,40,.35)'; ctx.lineWidth = 1;
    for (let i = 0; i <= N; i++) { ctx.beginPath(); ctx.moveTo(origin.x + i * cell, origin.y); ctx.lineTo(origin.x + i * cell, origin.y + N * cell); ctx.stroke(); ctx.beginPath(); ctx.moveTo(origin.x, origin.y + i * cell); ctx.lineTo(origin.x + N * cell, origin.y + i * cell); ctx.stroke(); }
  }

  // Everything standing on the floor, sorted by row.
  const items = [];
  loop.forEach(([x, y], i) => {
    const [px, py] = loop[(i + loop.length - 1) % loop.length];
    const flow = FACING[`${px},${py}`], out = FACING[`${x},${y}`];
    const [id, dir] = flow === out ? ['belt-straight-e', BELT[out]] : CORNER[`${flow}:${out}`];
    items.push({ y, order: 0, draw: () => sprite(id, base(x, y), { dir, t }) });
    if (i % 2 === 0) items.push({ y, order: 2, draw: () => { const b = base(x, y); sprite('dish-salmon', { x: b.x, y: b.y - 57.3 * cell / 128 }); } });
  });
  for (const c of chutes) {
    const id = c.kind === 'in' ? (c.first ? 'belt-start-e' : 'belt-straight-e') : (c.last ? 'belt-end-e' : 'belt-straight-e');
    items.push({ y: c.y, order: 0, draw: () => sprite(id, base(c.x, c.y), { dir: BELT[c.facing], t }) });
    if (c.kind === 'in' && c.first) items.push({ y: c.y, order: 2, draw: () => { const b = base(c.x, c.y); sprite('dish-salmon', { x: b.x, y: b.y - 57.3 * cell / 128 }); } });
  }
  stools.forEach((s, i) => {
    items.push({ y: s.y, order: 1, draw: () => sprite('stool-wood', base(s.x, s.y), { dir: s.dir }) });
    if (i % 3 !== 2) items.push({ y: s.y, order: 3, draw: () => sprite(GUESTS[i % GUESTS.length], base(s.x, s.y), { clip: 'eat', dir: s.dir, t: t + i * 0.37 }) });
  });
  if (door) {
    const p = along(arrival(door), t);
    if (p) items.push({ y: p.y, order: 3, draw: () => sprite('customer-june', base(p.x, p.y), { clip: 'walk', dir: p.dir, t }) });
  }

  // Street dressing. Props near a south door step aside so the entrance stays clear.
  const lanterns = [];
  for (const [id, x, y] of STREET_PROPS) {
    if (door && door.wall === 'S' && Math.abs(x - door.at) < 1.1 && y < N + 1) continue;
    items.push({ y, order: 1, draw: () => kit(id, base(x, y)) });
    if (id === 'street-lantern-S') lanterns.push(base(x, y));
  }
  if (door && door.wall === 'S') {
    items.push({ y: N - 0.4, order: 0, draw: () => kit('doormat-S', base(door.at, N + 0.02)) });
    items.push({ y: N + 0.45, order: 3, draw: () => sprite('customer-samir', base(door.at + 1.45, N + 0.45), { clip: 'stand', dir: 'W', t }) });
  }

  // Side and south walls: concept-style wood, posts every other tile, gaps for the door.
  for (let y = 0; y < N; y++) for (const wall of ['W', 'E']) {
    if (isDoor(wall, y)) continue;
    const at = { x: wall === 'W' ? westX() : eastX(), y: base(0, y).y };
    items.push({ y, order: 4, draw: () => kit(y % 2 ? 'wall-E' : 'wall-post-E', at) });
  }
  for (let x = 0; x < N; x++) {
    if (isDoor('S', x) || hatches.some(h => h.wall === 'S' && h.at === x)) continue;
    items.push({ y: N, order: 4, draw: () => kit(x % 2 ? 'wall-S' : 'wall-post-S', base(x, SOUTH)) });
  }
  items.push({ y: N, order: 4, draw: () => { kit('corner-S', { x: westX(), y: base(0, SOUTH).y }); kit('corner-S', { x: eastX(), y: base(0, SOUTH).y }); } });
  if (door) {
    const c = slotCenter(door.wall, door.at);
    const y = door.wall === 'N' ? -0.6 : door.wall === 'S' ? N : door.at;
    const at = door.wall === 'N' ? base(door.at, -0.5) : c;
    items.push({ y, order: 4, draw: () => kit(`door-${FACE[door.wall]}`, at) });
    const side = door.wall === 'N' || door.wall === 'S';
    for (const s of [-1, 1]) {
      const lx = side ? c.x + s * 0.8 * cell : c.x, ly = side ? c.y + 0.1 * cell : c.y + s * 0.8 * cell;
      items.push({ y: y + (side ? 0 : s * 0.8), order: 5, draw: () => sprite('lantern-gold', { x: lx, y: ly }, { t }) });
    }
  }
  for (const h of hatches) {
    const y = h.wall === 'N' ? -1 : h.wall === 'S' ? N : h.at;
    items.push({ y, order: 4.5, draw: () => kit(`hatch-${h.kind}-${FACE[h.wall]}`, hatchAt(h.wall, h.at)) });
  }
  items.sort((a, b) => a.y - b.y || a.order - b.order);
  for (const it of items) it.draw();
  // Warm lantern light spilling over the boardwalk and into the night.
  // Clipped to the street, so the room itself keeps its own lighting.
  ctx.save(); ctx.globalCompositeOperation = 'lighter';
  ctx.beginPath(); ctx.rect(0, origin.y + (N + 0.28) * cell, 390, 844); ctx.clip();
  for (const l of lanterns) {
    const g = ctx.createRadialGradient(l.x, l.y, 0, l.x, l.y, 1.3 * cell);
    g.addColorStop(0, 'rgba(255,160,60,.2)'); g.addColorStop(1, 'rgba(255,160,60,0)');
    ctx.fillStyle = g; ctx.fillRect(l.x - 1.3 * cell, l.y - 1.3 * cell, 2.6 * cell, 2.6 * cell);
  }
  ctx.restore();

  // Slot markers: every wall tile can be tapped; hatch slots reach the loop.
  if (els.slots.checked) {
    ctx.save(); ctx.lineWidth = 1.5; ctx.setLineDash([4, 3]); ctx.font = 'bold 10px system-ui'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    for (const wall of WALLS) for (let at = 0; at < N; at++) {
      const c = slotCenter(wall, at), ok = hatchSlot(wall, at);
      ctx.strokeStyle = ok ? 'rgba(255,255,255,.9)' : 'rgba(255,255,255,.4)';
      ctx.beginPath(); ctx.arc(c.x, c.y, ok ? 11 : 7, 0, Math.PI * 2); ctx.stroke();
      if (ok) { ctx.fillStyle = 'rgba(0,0,0,.55)'; ctx.fillText(`${wall}${at}`, c.x, c.y); }
    }
    ctx.restore();
  }

  // HUD cash pill, as in the game.
  ctx.fillStyle = '#fbf3df'; ctx.beginPath(); ctx.roundRect(14, 22, 118, 40, 20); ctx.fill();
  ctx.fillStyle = '#2f6b2f'; ctx.font = 'bold 18px system-ui'; ctx.textBaseline = 'middle'; ctx.textAlign = 'left'; ctx.fillText('$ 2000', 34, 43);
  requestAnimationFrame(frame);
}

function syncConcept() {
  const kind = els.preset.value.startsWith('busy') ? 'busy' : 'start';
  document.getElementById('conceptFig').hidden = !els.concept.checked;
  document.getElementById('conceptImg').src = concepts[kind];
}
els.concept.addEventListener('change', syncConcept);

const q = new URLSearchParams(location.search);
if (q.get('grid')) els.grid.checked = true;
if (q.get('slots')) els.slots.checked = true;
// Older links used room/mode; they map onto a preset.
const legacy = q.get('room') && `${q.get('room')}-${q.get('mode') || 'any'}`;
const preset = PRESETS[q.get('preset') || legacy] || PRESETS['start-any'];
setRoom(parse(q.get('door') ?? preset.door, q.get('hatches') ?? preset.hatches));
requestAnimationFrame(frame);
