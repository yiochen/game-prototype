// Room belts preview: the #109 guest room (door S3, hatches W2in,W3out,W4in) with its belt
// made editable. The belt follows the #100 kitchen's rules (../kitchen-100-preview/engine.js):
// one-way links drawn from a head (an inlet or belt already laid), one plate per tile per
// tick, junctions taking turns, loose ends stacking, closed loops reversing. Building is
// the kitchen's tap-ghost building, on a Belt tab of the #90 palette beside Layout.
//
// - The hatches stay where the room's data puts them. Inlets send plates on their own
//   (what comes is the kitchen's business); the outlet takes plates back to the kitchen.
// - Belt and pieces never share a tile: belt is not laid under a seat, a piece, the
//   doorstep or a standing guest, and pieces are not placed on belt. Guests never cross belt.
// - A seat takes plates from belt its chairs reach, as #109; a reached junction side opens
//   its rail. Junctions look as approved for #100 in Godot: each linked side's moving deck,
//   rounded inner corners, the straight belt's rail on a closed side.
// - Every guest comes alone (no parties, user 2026-12-16).
import manifest from '../../godot/assets/catalog/manifest.json';
import kitInfo from '../guest-room-89-preview/kit/kit.json';
import goodsManifest from '../../godot/assets/ui/editor-goods/manifest.json';
import beltInfo from '../seats-109-preview/kit/belt.json';
import seatInfo from '../seats-109-preview/kit/seats.json';
import * as E from '../kitchen-100-preview/engine.js';

const files = import.meta.glob('../../godot/assets/catalog/sprites/**/*.png', { eager: true, query: '?url', import: 'default' });
const kitFiles = import.meta.glob('../guest-room-89-preview/kit/*.png', { eager: true, query: '?url', import: 'default' });
const beltFiles = import.meta.glob(['../seats-109-preview/kit/belt/*.png', '../kitchen-100-preview/kit/belt/*.png'], { eager: true, query: '?url', import: 'default' });
const seatFiles = import.meta.glob('../seats-109-preview/kit/seats/*.png', { eager: true, query: '?url', import: 'default' });
const ATLAS = new URL('../../godot/assets/ui/editor-goods/atlas.png', import.meta.url).href;
const CASH = new URL('../ui-kit/currency/cash.png', import.meta.url).href;
const ALERT = new URL('../ui-kit/bubbles/bubble-alert.png', import.meta.url).href;
const WARN = new URL('../ui-kit/bubbles/warning.png', import.meta.url).href;

const $ = (s) => document.querySelector(s);
const loaded = new Map();
function img(url) { if (!loaded.has(url)) { const i = new Image(); i.src = url; loaded.set(url, i); } return loaded.get(url); }
const ready = (i) => i && i.complete && i.naturalWidth;
const byName = (glob) => { const out = {}; for (const [p, url] of Object.entries(glob)) out[p.split('/').pop().slice(0, -4)] = url; return out; };
const KIT = {}; for (const [n, url] of Object.entries(byName(kitFiles))) KIT[n] = img(url);
const BELT_ART = byName(beltFiles), SEAT_ART = byName(seatFiles);

// ---------------------------------------------------------------- pieces (preview balance)
// Sides are given for the authored S pose; Turn rotates the footprint and every side.
// `links` are chairs side by side on one bench: a guest can scoot from one to the next.
const PIECES = {
  stool: { name: 'Stool', price: 80, kind: 'seat', size: [1, 1],
    chairs: [{ t: [0, 0], faces: 'S', reach: ['S', 'E', 'W'], enter: ['E', 'W', 'S'] }], links: [] },
  booth: { name: 'Booth', price: 300, kind: 'seat', size: [3, 1],      // a bench on each end tile, the table between
    chairs: [{ t: [0, 0], faces: 'E', reach: ['N', 'S'], enter: ['N', 'S'] },
             { t: [2, 0], faces: 'W', reach: ['N', 'S'], enter: ['N', 'S'] }], links: [] },
  'glass-room': { name: 'Glass room', price: 420, kind: 'seat', size: [2, 1],
    chairs: [{ t: [0, 0], faces: 'S', reach: ['S'], enter: ['W'] }, { t: [1, 0], faces: 'S', reach: ['S'], enter: ['E'] }], links: [[0, 1]] },
  // A hanging brass cage for one: open on its front, so it reaches only the belt
  // tile right in front (user, 2026-12-16), and entered from either side or the
  // back (user, 2026-12-16).
  'bird-cage': { name: 'Bird cage', price: 900, kind: 'seat', size: [1, 1],
    chairs: [{ t: [0, 0], faces: 'S', reach: ['S'], enter: ['E', 'W', 'N'] }], links: [] },
  plant: { name: 'Plant', price: 180, kind: 'decor', size: [1, 1], art: 'plant-angular' },
  crate: { name: 'Crate', price: 90, kind: 'decor', size: [1, 1], art: 'crate-wood' },
};
const ORDER = ['stool', 'bird-cage', 'booth', 'glass-room', 'plant', 'crate'];
const money = (n) => n.toLocaleString('en-US');
const MEAL = 4.5, BILL = 14, SPEED = 1.8, ARRIVE_EVERY = 6, DOOR_WAIT = 5, PATIENCE = 30, BELT_SPEED = 0.9;

// ---------------------------------------------------------------- directions
const VEC = { N: [0, -1], E: [1, 0], S: [0, 1], W: [-1, 0] };            // screen: y grows south
const TURNS = { S: 0, E: 1, N: 2, W: 3 };                                // 90° steps anticlockwise, as the renders
const TURN_ORDER = ['S', 'W', 'N', 'E'];                                 // the Turn button (as #90)
const OPP = { N: 'S', S: 'N', E: 'W', W: 'E' };
const rot1 = ([x, y]) => [y, -x];                                        // a quarter turn anticlockwise on screen
function turnVec(v, dir) { for (let i = 0; i < TURNS[dir]; i++) v = rot1(v); return v; }
const sideOf = ([x, y]) => Object.keys(VEC).find((k) => VEC[k][0] === Math.round(x) && VEC[k][1] === Math.round(y));
const turnSide = (s, dir) => sideOf(turnVec(VEC[s], dir));

// ---------------------------------------------------------------- room geometry (from #89)
const N = 7, WALL = 0.42, STREET = 2.5, NIGHT = '#151b3c';
const canvas = $('#view'), screen = canvas.getContext('2d');
let ctx = screen;
const scale = devicePixelRatio || 1;
canvas.width = 390 * scale; canvas.height = 844 * scale;
const cell = 390 / (N + 2 * WALL);
const origin = { x: WALL * cell, y: 3.1 * cell };
const base = (x, y) => ({ x: origin.x + (x + 0.5) * cell, y: origin.y + (y + 0.5) * cell });
const SOUTH = N - 0.5 + 0.13;
const westX = origin.x - WALL * cell / 2, eastX = origin.x + N * cell + WALL * cell / 2;
const DOOR = { wall: 'S', at: 3 };
const HATCHES = [{ wall: 'W', at: 2, kind: 'in' }, { wall: 'W', at: 3, kind: 'out' }, { wall: 'W', at: 4, kind: 'in' }];

const CONNECTORS = 'W2in,W3out,W4in';
const key = (x, y) => `${x},${y}`;
const DOORSTEP = key(DOOR.at, N - 1);
const inside = (x, y) => x >= 0 && y >= 0 && x < N && y < N;
const STEPS = [[1, 0], [-1, 0], [0, 1], [0, -1]];
// The belt is the room's line (an engine state, saved with the room).
const BELTS = { has: (k) => !!S.line.belts[k] };
const TICK = 1.1;                                     // a plate moves a tile in this long (the room's belt speed)

// The starter room's belt as ordinary belt: one inlet (W2) feeding the 5x3 loop. The
// other inlet and the outlet are left for the player to connect (user 2026-12-24).
function starterLine() {
  const L = E.createKitchen(CONNECTORS, { cash: 0, items: { 0: 'salmon', 2: 'salmon' } });
  const [w2, w3] = L.connectors, K = E.key;
  w3.mode = 'clear';
  lay(L, w2, K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(4, 2), K(5, 2), K(5, 3), K(5, 4), K(4, 4), K(3, 4), K(2, 4), K(1, 4), K(1, 3), K(1, 2));
  return L;
}
function lay(L, ...pts) { for (let i = 1; i < pts.length; i++) { const r = E.draw(L, pts[i - 1], pts[i]); if (!r.ok) { console.warn(r.why, pts[i - 1], pts[i]); return false; } } return true; }

// ---------------------------------------------------------------- state
const SAVE = 'sushi-loop-room-belt-v2';
const START = () => ({
  cash: 2000,
  items: [
    { id: 'glass-room', x: 2, y: 1, dir: 'S' },
    { id: 'stool', x: 5, y: 1, dir: 'S' },
    { id: 'stool', x: 0, y: 1, dir: 'S' },
    { id: 'booth', x: 1, y: 5, dir: 'S' },
    { id: 'stool', x: 4, y: 5, dir: 'N' },
    { id: 'plant', x: 6, y: 6, dir: 'S' },
  ],
  line: starterLine(),
});
let S = (() => { if (new URLSearchParams(location.search).has('fresh')) return START(); try { return JSON.parse(localStorage.getItem(SAVE)) || START(); } catch { return START(); } })();
if (!S.line || !S.line.belts) S.line = starterLine();
const save = () => localStorage.setItem(SAVE, JSON.stringify(S, (k, v) => (k === 'born' ? undefined : v)));
const CALM = new URLSearchParams(location.search).has('calm');
let open = false, tab = 'layout', selected = null, drag = null, shownCash = S.cash, always = false;
let active = null;                                     // Belt tab: the head being built from (a tile, or an inlet)

// ---------------------------------------------------------------- piece geometry
const spec = (it) => PIECES[it.id];
const isSeat = (it) => spec(it).kind === 'seat';
const sizeOf = (id, dir) => { const [w, h] = PIECES[id].size; return dir === 'E' || dir === 'W' ? [h, w] : [w, h]; };
const centreOf = (it) => { const [w, h] = sizeOf(it.id, it.dir); return { x: it.x + (w - 1) / 2, y: it.y + (h - 1) / 2 }; };
function tilesOf(it) {
  const [w, h] = sizeOf(it.id, it.dir), out = [];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) out.push([it.x + x, it.y + y]);
  return out;
}
// A local point of the S pose (tile units from the footprint centre) in the room.
function place(it, [lx, ly]) { const c = centreOf(it), [dx, dy] = turnVec([lx, ly], it.dir); return { x: c.x + dx, y: c.y + dy }; }
function chairsOf(it) {
  const p = spec(it); if (!p.chairs) return [];
  const [w, h] = p.size;
  return p.chairs.map((c, i) => {
    const at = place(it, [c.t[0] - (w - 1) / 2, c.t[1] - (h - 1) / 2]);
    const sit = c.nudge ? place(it, [c.t[0] - (w - 1) / 2 + c.nudge[0], c.t[1] - (h - 1) / 2 + c.nudge[1]]) : at;
    return { i, x: Math.round(at.x), y: Math.round(at.y), sit, faces: turnSide(c.faces, it.dir),
      reach: c.reach.map((s) => turnSide(s, it.dir)), enter: c.enter.map((s) => turnSide(s, it.dir)) };
  });
}
const step = (x, y, s) => [x + VEC[s][0], y + VEC[s][1]];
const reachTiles = (ch) => ch.reach.map((s) => step(ch.x, ch.y, s)).filter(([x, y]) => BELTS.has(key(x, y)));
const itemAt = (x, y, skip) => S.items.find((it) => it !== skip && tilesOf(it).some(([tx, ty]) => tx === x && ty === y));

// Floor a guest can stand on, with an optional ghost (a piece being placed) in the way.
function walkable(x, y, ghost, skip) {
  if (!inside(x, y) || BELTS.has(key(x, y))) return false;
  if (ghost && tilesOf(ghost).some(([gx, gy]) => gx === x && gy === y)) return false;
  return !itemAt(x, y, skip);
}
// Floor reachable on foot from the doorstep.
function flood(ghost, skip) {
  const seen = new Set(), todo = [[DOOR.at, N - 1]];
  if (!walkable(DOOR.at, N - 1, ghost, skip)) return seen;
  seen.add(DOORSTEP);
  while (todo.length) {
    const [x, y] = todo.pop();
    for (const [dx, dy] of STEPS) { const nx = x + dx, ny = y + dy, k = key(nx, ny); if (!seen.has(k) && walkable(nx, ny, ghost, skip)) { seen.add(k); todo.push([nx, ny]); } }
  }
  return seen;
}
// Each chair's usable entrances: sides onto floor reachable from the door.
function entrances(it, reachable) {
  return chairsOf(it).map((ch) => ch.enter.map((s) => ({ side: s, tile: step(ch.x, ch.y, s) }))
    .filter(({ tile: [x, y] }) => reachable.has(key(x, y))));
}

// ---------------------------------------------------------------- placing
function refusal(id, x, y, dir, moving) {
  const ghost = { id, x, y, dir };
  for (const [tx, ty] of tilesOf(ghost)) {
    if (!inside(tx, ty)) return 'Place it on the floor';
    if (BELTS.has(key(tx, ty))) return 'The belt runs here';
    if (key(tx, ty) === DOORSTEP) return 'Keep the doorway clear';
    if (itemAt(tx, ty, moving)) return 'Something is already here';
    if (guests.some((q) => !['street', 'out', 'gone', 'scoot', 'scootOut'].includes(q.state) && !q.seated && Math.round(q.x) === tx && Math.round(q.y) === ty)) return 'A guest is standing here';
  }
  return '';
}
// A seat from the palette looks at the belt, else reaches the most belt, then lets most chairs in.
function bestDir(id, x, y) {
  if (PIECES[id].kind !== 'seat') return 'S';
  let best = 'S', score = -1;
  for (const dir of ['S', 'N', 'E', 'W']) {
    const ghost = { id, x, y, dir };
    if (refusal(id, x, y, dir)) continue;
    const reach = flood(ghost);
    // Looking at the belt first, then reaching it, then a way in.
    const s = chairsOf(ghost).reduce((n, ch) => n + (BELTS.has(key(...step(ch.x, ch.y, ch.faces))) ? 1000 : 0) + reachTiles(ch).length * 10, 0) + entrances(ghost, reach).filter((e) => e.length).length;
    if (s > score) { score = s; best = dir; }
  }
  return best;
}
// Rail edges a placed chair reaches: every belt tile's set of opened sides.
function openRails() {
  const out = new Map();
  for (const it of S.items) {
    if (!isSeat(it) || (drag && drag.item === it)) continue;
    for (const ch of chairsOf(it)) for (const s of ch.reach) {
      const [x, y] = step(ch.x, ch.y, s), k = key(x, y);
      if (!BELTS.has(k)) continue;
      if (!out.has(k)) out.set(k, new Set());
      out.get(k).add(OPP[s]);
    }
  }
  return out;
}

// ---------------------------------------------------------------- plates
// The line ticks: every plate moves one tile. A seated guest takes a plate only from a
// tile one of their chair's reach sides touches.
let acc = 0, departing = [], flights = [];
const DECK = 57.3 * cell / 128;
function wallPoint(k, side, f = 0.62) { const b = base(...E.xy(k)), [dx, dy] = E.VEC[side]; return { x: b.x + dx * f * cell, y: b.y + dy * f * cell }; }
function platePoint(k, p, q) {
  const to = base(...E.xy(k));
  const from = typeof p.from === 'string' && p.from.startsWith('wall:') ? wallPoint(k, p.from.slice(5)) : base(...E.xy(p.from || k));
  return { x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q };
}
const tickPhase = () => { const q = Math.min(1, acc / TICK); return q * q * (3 - 2 * q); };
function stepPlates(dt) {
  acc += dt;
  while (acc >= TICK) {
    acc -= TICK;
    departing = E.tick(S.line).map((ev) => ({ ...ev, side: S.line.connectors[ev.connector].wall }));
    if (S.line.tick % 10 === 0) save();
  }
}

// ---------------------------------------------------------------- parties
// A party picks a free seat its size with a way in for every member, walks there and
// sits. Members whose chair is entered through another chair go first, and leave last.
const ARTS = ['customer-rosa', 'customer-ellis', 'customer-samir', 'customer-june'];
const STREET_Y = N + 0.9;
let guests = [], parties = [], nextGuest = 1, clock = 0, arrivalAt = 1.2;
const takenBy = (it) => parties.find((p) => p.seat === it);
// Every way into chair `i`: its own entrances, or a linked chair's, scooting through it.
function waysIn(it, reachable) {
  const ents = entrances(it, reachable), links = spec(it).links || [];
  return chairsOf(it).map((ch, i) => {
    const ways = ents[i].map((e) => ({ tile: e.tile, via: [i] }));
    for (const [a, b] of links) {
      const j = a === i ? b : b === i ? a : -1;
      if (j >= 0) for (const e of ents[j]) ways.push({ tile: e.tile, via: [j, i] });
    }
    return ways;
  });
}
// A plan seats every member: chair, entrance tile and the chairs scooted through.
function planFor(party, it, reachable) {
  const ways = waysIn(it, reachable), chairs = chairsOf(it);
  if (chairs.length !== party.size || ways.some((w) => !w.length)) return null;
  const plan = chairs.map((ch, i) => { const own = ways[i].find((w) => w.via.length === 1); return own || ways[i][0]; });
  // Far chairs (entered through another) go first.
  return plan.map((w, i) => ({ chair: i, ...w })).sort((a, b) => b.via.length - a.via.length);
}
function chooseSeat(party) {
  const reachable = flood();
  const lead = party.members[0];
  let best = null, bd = 1e9;
  for (const it of S.items) {
    if (!isSeat(it) || takenBy(it)) continue;
    const plan = planFor(party, it, reachable); if (!plan) continue;
    const c = centreOf(it), d = Math.abs(c.x - lead.x) + Math.abs(c.y - lead.y);
    if (d < bd) { bd = d; best = { it, plan }; }
  }
  return best;
}
function addParty(size) {
  const party = { size, members: [], seat: null, state: 'arriving', waitLeft: DOOR_WAIT };
  for (let m = 0; m < size; m++) {
    const q = { n: nextGuest++, art: ARTS[(nextGuest + m) % ARTS.length], x: DOOR.at, y: STREET_Y + m * 0.7, dir: 'N', state: 'street', path: [[DOOR.at, N - 1]],
      party, task: null, seated: false, plates: 0, want: 2, eatLeft: 0, hungry: 0, bubble: null };
    party.members.push(q); guests.push(q);
  }
  parties.push(party);
  return party;
}
// Breadth-first path over open floor to a tile.
function pathTo(x, y, goal) {
  const from = key(x, y), prev = new Map([[from, null]]), todo = [[x, y]];
  if (goal(x, y)) return [];
  while (todo.length) {
    const [cx, cy] = todo.shift();
    for (const [dx, dy] of STEPS) {
      const nx = cx + dx, ny = cy + dy, k = key(nx, ny);
      if (prev.has(k) || !walkable(nx, ny)) continue;
      prev.set(k, key(cx, cy)); todo.push([nx, ny]);
      if (goal(nx, ny)) { const out = []; for (let s = k; s !== from; s = prev.get(s)) out.unshift(s.split(',').map(Number)); return out; }
    }
  }
  return null;
}
function seatParty(party) {
  const pick = chooseSeat(party);
  if (!pick) return false;
  party.seat = pick.it; party.state = 'seating'; party.waitLeft = DOOR_WAIT;
  pick.plan.forEach((w, order) => { const q = party.members[order]; q.task = { item: pick.it, ...w, order }; q.state = 'toEntrance'; q.path = null; q.bubble = null; });
  return true;
}
// The scoot: sit on the entrance edge, then slide chair to chair with a little bump.
const SIT = 0.9, SHUFFLE = 0.28;
function scootPoints(q) {
  const it = q.task.item, chairs = chairsOf(it), [ex, ey] = q.task.tile;
  const first = chairs[q.task.via[0]];
  const pts = [{ x: ex + (first.x - ex) * 0.38, y: ey + (first.y - ey) * 0.38 }];
  for (const i of q.task.via) { const ch = chairs[i], a = pts[pts.length - 1], b = ch.sit; pts.push({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }, { x: b.x, y: b.y }); }
  return { start: { x: ex, y: ey }, pts };
}
function leaveParty(party) {
  party.state = 'leaving';
  // The member nearest the way out leaves first; whoever scooted further waits.
  const order = [...party.members].sort((a, b) => (a.task?.via.length || 0) - (b.task?.via.length || 0));
  order.forEach((q, i) => { q.exitOrder = i; if (q.seated) q.state = 'waitOut'; });
}
function standGuest(q) { q.seated = false; q.state = 'leaving'; q.path = null; q.task = null; }
function stepGuests(dt) {
  clock += dt;
  if (!CALM && clock >= arrivalAt) {
    arrivalAt = clock + ARRIVE_EVERY;
    if (guests.length < S.items.filter(isSeat).reduce((n, it) => n + chairsOf(it).length, 0) + 2) addParty(1);
  }
  for (const party of [...parties]) {
    if (party.seat && !S.items.includes(party.seat)) {          // sold under them: stand up and look again
      for (const q of party.members) if (q.seated || q.state === 'scoot' || q.state === 'toEntrance' || q.state === 'queue') { q.seated = false; q.state = 'regroup'; q.task = null; q.path = null; }
      party.seat = null; party.state = party.members.some((q) => q.plates) ? 'leaving' : 'regroup';
      if (party.state === 'leaving') for (const q of party.members) standGuest(q);
    }
    if (party.state === 'arriving' && party.members.every((q) => q.state === 'atDoor')) party.state = 'choosing';
    if (party.state === 'choosing' || party.state === 'regroup') {
      if (!seatParty(party)) {
        party.waitLeft -= dt;
        for (const q of party.members) q.bubble = q.bubble || { kind: 'puzzled', at: clock };
        if (party.waitLeft <= 0) { party.state = 'leaving'; for (const q of party.members) { q.bubble = null; standGuest(q); } }
      }
    }
    if (party.state === 'seating' && party.members.every((q) => q.seated)) party.state = 'eating';
    if (party.state === 'eating' && party.members.every((q) => q.plates >= q.want || q.hungry >= PATIENCE)) leaveParty(party);
    if (party.state === 'leaving' && party.members.every((q) => q.state === 'gone')) {
      parties.splice(parties.indexOf(party), 1);
      for (const q of party.members) guests.splice(guests.indexOf(q), 1);
      if (selected && party.members.includes(selected)) selected = null;
    }
  }
  for (const q of guests) {
    const party = q.party;
    if (q.state === 'street') { if (walkTo(q, DOOR.at, N - 1, dt)) q.state = 'atDoor'; continue; }
    if (q.state === 'atDoor') continue;
    if (q.state === 'toEntrance') {
      const [ex, ey] = q.task.tile;
      if (!walkable(ex, ey)) { party.seat = null; party.state = 'regroup'; for (const m of party.members) { m.state = 'regroup'; m.task = null; } continue; }
      if (!q.path) q.path = pathTo(Math.round(q.x), Math.round(q.y), (x, y) => x === ex && y === ey);
      if (!q.path) { party.seat = null; party.state = 'regroup'; for (const m of party.members) { m.state = 'regroup'; m.task = null; } continue; }
      if (followPath(q, dt)) {
        // Wait until everyone who goes in before me is in.
        if (party.members.some((m) => m.task && m.task.order < q.task.order && !m.seated)) { q.state = 'queue'; continue; }
        beginScoot(q);
      }
      continue;
    }
    if (q.state === 'queue') { if (!party.members.some((m) => m.task && m.task.order < q.task.order && !m.seated)) beginScoot(q); continue; }
    if (q.state === 'scoot' || q.state === 'scootOut') { stepScoot(q, dt); continue; }
    if (q.seated && party.state === 'eating') { eat(q, dt); continue; }
    if (q.state === 'waitOut') {
      if (party.members.every((m) => m === q || m.exitOrder > q.exitOrder || m.state === 'leaving' || m.state === 'gone' || m.state === 'walkOut')) beginScootOut(q);
      continue;
    }
    if (q.state === 'leaving' || q.state === 'walkOut') {
      if (Math.round(q.x) === DOOR.at && Math.round(q.y) === N - 1 && Math.abs(q.x - DOOR.at) < 0.05 && Math.abs(q.y - (N - 1)) < 0.05) { q.state = 'out'; continue; }
      if (!q.path) q.path = pathTo(Math.round(q.x), Math.round(q.y), (x, y) => key(x, y) === DOORSTEP) || [];
      followPath(q, dt);
      if (!q.path.length) q.path = null;
      continue;
    }
    if (q.state === 'out') { q.y += SPEED * dt; q.dir = 'S'; if (q.y > STREET_Y + 0.4) q.state = 'gone'; continue; }
  }
}
function walkTo(q, x, y, dt) { const dx = x - q.x, dy = y - q.y, d = Math.hypot(dx, dy), go = SPEED * dt; face(q, dx, dy); if (d <= go) { q.x = x; q.y = y; return true; } q.x += dx / d * go; q.y += dy / d * go; return false; }
function face(q, dx, dy) { if (Math.abs(dx) > 0.01) q.dir = dx > 0 ? 'E' : 'W'; else if (Math.abs(dy) > 0.01) q.dir = dy > 0 ? 'S' : 'N'; }
function followPath(q, dt) {
  if (!q.path || !q.path.length) return true;
  const [nx, ny] = q.path[0];
  if (!walkable(nx, ny)) { q.path = null; return false; }
  if (walkTo(q, nx, ny, dt)) q.path.shift();
  return !q.path.length;
}
function beginScoot(q) {
  const s = scootPoints(q);
  Object.assign(q, { state: 'scoot', scoot: s, phase: 0, since: clock, x: s.start.x, y: s.start.y });
  q.dir = chairsOf(q.task.item)[q.task.via[q.task.via.length - 1]].faces;
}
// Going out runs the same points backwards: shuffles to the edge, then stand up onto the entrance.
function beginScootOut(q) {
  const s = scootPoints(q);
  Object.assign(q, { state: 'scootOut', scoot: { start: s.start, seq: [...s.pts].reverse().concat([s.start]) }, since: clock, seated: false });
}
const lerp = (a, b, k) => ({ x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k });
const easeOut = (f) => 1 - (1 - f) * (1 - f);
function stepScoot(q) {
  const t = clock - q.since, s = q.scoot;
  if (q.state === 'scoot') {
    // Sit down on the edge, then one shuffle per half tile, each with a little hop.
    if (t < SIT) { Object.assign(q, lerp(s.start, s.pts[0], t / SIT)); q.hop = 0; return; }
    const i = Math.floor((t - SIT) / SHUFFLE), f = ((t - SIT) % SHUFFLE) / SHUFFLE;
    if (i >= s.pts.length - 1) { Object.assign(q, s.pts[s.pts.length - 1], { hop: 0, seated: true, state: 'seatedWait', since: clock }); return; }
    Object.assign(q, lerp(s.pts[i], s.pts[i + 1], easeOut(f))); q.hop = Math.sin(Math.PI * f);
    return;
  }
  const shuffles = s.seq.length - 2;
  if (t < shuffles * SHUFFLE) {
    const i = Math.floor(t / SHUFFLE), f = (t % SHUFFLE) / SHUFFLE;
    Object.assign(q, lerp(s.seq[i], s.seq[i + 1], easeOut(f))); q.hop = Math.sin(Math.PI * f);
    return;
  }
  const k = Math.min(1, (t - shuffles * SHUFFLE) / SIT);
  Object.assign(q, lerp(s.seq[s.seq.length - 2], s.seq[s.seq.length - 1], k)); q.hop = 0;
  if (k >= 1) { q.state = 'walkOut'; q.path = null; }
}
// A seated guest takes a plate from a tile their chair reaches, then eats it.
function eat(q, dt) {
  if (q.eatLeft > 0) {
    q.eatLeft -= dt;
    if (q.eatLeft <= 0) { q.plates++; S.cash += BILL; save(); roll(); rise(base(q.x, q.y - 1.6), BILL); }
    return;
  }
  if (q.plates >= q.want) return;
  q.hungry += dt;
  const ch = chairsOf(q.task.item)[q.task.chair];
  const reach = new Set(reachTiles(ch).map(([x, y]) => key(x, y)));
  const tile = [...reach].find((k) => S.line.plates[k]);
  if (!tile) return;
  flights.push({ from: platePoint(tile, S.line.plates[tile], tickPhase()), q, at: clock });
  delete S.line.plates[tile];
  q.eatLeft = MEAL; q.hungry = 0; q.ateAt = clock + 0.35;
}

// ---------------------------------------------------------------- drawing
const k2 = () => cell / seatInfo.pxPerTile;
function sprite(id, at, { clip, dir = 'S', t = 0, alpha = 1, grow = 1 } = {}) {
  const o = manifest.objects[id], c = clip ? o.clips[clip] : Object.values(o.clips)[0], d = c.directions[dir] || Object.values(c.directions)[0];
  const im = img(files[`../../godot/assets/catalog/${d.image}`]); if (!ready(im)) return;
  const k = cell / manifest.cellSize, frameSize = d.frameSize || o.frameSize, root = d.root || o.root;
  const cols = d.columns || 1, rows = d.rows || 1, atlas = d.atlasSize || [im.naturalWidth, im.naturalHeight];
  const fw = atlas[0] / cols, fh = atlas[1] / rows;
  const frame = c.static || !c.frames ? 0 : c.loop === false ? Math.min(c.frames - 1, Math.floor(t * (c.fps || 12))) : Math.floor(t * (c.fps || 12)) % c.frames;
  ctx.save(); ctx.globalAlpha *= alpha; ctx.translate(at.x, at.y); ctx.scale(grow, grow);
  ctx.drawImage(im, (frame % cols) * fw, Math.floor(frame / cols) * fh, fw, fh, -root[0] * k, -root[1] * k, frameSize[0] * k, frameSize[1] * k);
  ctx.restore();
}
function kit(id, at) {
  const im = KIT[id]; if (!ready(im)) return;
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')];
  const k = cell / kitInfo.cellSize, [fw, fh] = piece.frameSize, [rx, ry] = piece.root;
  ctx.drawImage(im, at.x - rx * k, at.y - ry * k, fw * k, fh * k);
}
// A belt tile is three kinds of sprite: a static body (the plinth rising from the
// floor), the moving deck (the only animated part, cropped to the deck) and the
// static rails. A rail a chair reaches sinks into the plinth; going down it is
// masked by its own resting shape, so it slides out of sight behind the lip.
// A corner's outer arc draws whole while both halves are up.
const BELT_ROOT = beltInfo.root, BELT_FRAME = beltInfo.frameSize, SINK_TIME = 0.28;
const railSink = new Map();          // `${tile}|${part}` -> 0 (up) .. 1 (sunk)
let sinkCanvas = null;
function sinkStep(id, want, dt) {
  const h = railSink.get(id) ?? want, next = want > h ? Math.min(want, h + dt / SINK_TIME) : Math.max(want, h - dt / SINK_TIME);
  railSink.set(id, next); return next;
}
function drawRail(im, at, s, h) {
  const x = at.x - BELT_ROOT[0] * s, y = at.y - BELT_ROOT[1] * s, w = BELT_FRAME[0] * s, hh = BELT_FRAME[1] * s;
  if (h <= 0) { ctx.drawImage(im, x, y, w, hh); return; }
  if (h >= 1) return;
  if (!sinkCanvas) sinkCanvas = document.createElement('canvas');
  const c = sinkCanvas, px = Math.ceil(w * scale), py = Math.ceil(hh * scale);
  if (c.width !== px || c.height !== py) { c.width = px; c.height = py; }
  const g = c.getContext('2d'); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, px, py);
  g.globalCompositeOperation = 'source-over'; g.drawImage(im, 0, 0, px, py);
  g.globalCompositeOperation = 'source-in'; g.drawImage(im, 0, h * 0.16 * cell * scale, px, py);
  ctx.save(); ctx.globalAlpha *= 1 - Math.max(0, h - 0.7) / 0.3; ctx.drawImage(c, x, y, w, hh); ctx.restore();
}
// A belt tile a seat could take plates from, tinted cyan while that seat is placed or
// shown: the tile draws alone on a scratch canvas, the tint fills only its own pixels.
let tintCanvas = null;
function tintedBeltTile(k, at, t, opened, dt) {
  if (!tintCanvas) { tintCanvas = document.createElement('canvas'); tintCanvas.width = canvas.width; tintCanvas.height = canvas.height; }
  const g = tintCanvas.getContext('2d');
  g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = 'source-over'; g.clearRect(0, 0, tintCanvas.width, tintCanvas.height);
  g.setTransform(screen.getTransform());
  ctx = g; try { beltTile(k, at, t, opened, 1, dt); } finally { ctx = screen; }
  g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = 'source-atop';
  g.fillStyle = `rgba(70,214,255,${0.34 + 0.1 * Math.sin(t * 4)})`; g.fillRect(0, 0, tintCanvas.width, tintCanvas.height);
  screen.save(); screen.setTransform(1, 0, 0, 1, 0, 0); screen.drawImage(tintCanvas, 0, 0); screen.restore();
}
// Belt tiles reached by the seats whose overlay is showing.
function reachedBelts() {
  const out = new Set(), seats = [];
  if (drag && drag.cell) { if (PIECES[drag.id].kind === 'seat') seats.push({ id: drag.id, x: drag.cell.x, y: drag.cell.y, dir: drag.dir }); }
  else for (const it of S.items) if (isSeat(it) && (always || it === selected)) seats.push(it);
  for (const it of seats) for (const ch of chairsOf(it)) for (const s of ch.reach) {
    const [x, y] = step(ch.x, ch.y, s);
    if (BELTS.has(key(x, y))) out.add(key(x, y));
  }
  return out;
}
// A tile's drawing from the line: a kit shape and direction, or a junction; `still` when
// the belt has no flow (as the kitchen).
const RUN = { E: 'S', N: 'E', W: 'N', S: 'W' };
const NAME = { N: 'north', E: 'east', S: 'south', W: 'west' };
const CORNER = { 'south:east': ['belt-corner-n-e', 'S'], 'east:north': ['belt-corner-n-e', 'E'], 'north:west': ['belt-corner-n-e', 'N'], 'west:south': ['belt-corner-n-e', 'W'],
  'west:north': ['belt-corner-e-n', 'S'], 'south:west': ['belt-corner-e-n', 'E'], 'east:south': ['belt-corner-e-n', 'N'], 'north:east': ['belt-corner-e-n', 'W'] };
function shapeOf(k, st) {
  const b = st.belts[k], links = E.linksOf(b);
  if (links.length >= 3) return { junction: E.SIDES.filter((x) => links.includes(x)).join('') };
  let travelIn, travelOut, still = false;
  if (b.ins.length === 1 && b.outs.length === 1) { travelIn = E.OPP[b.ins[0]]; travelOut = b.outs[0]; }
  else if (links.length === 2) { travelIn = E.OPP[links[0]]; travelOut = links[1]; still = true; }
  else if (b.ins.length === 1) return { id: 'belt-end-e', dir: RUN[E.OPP[b.ins[0]]] };
  else if (b.outs.length === 1) return { id: 'belt-start-e', dir: RUN[b.outs[0]] };
  else return { id: 'belt-straight-e', dir: 'S', still: true };
  if (travelIn === travelOut) return { id: 'belt-straight-e', dir: RUN[travelOut], still };
  if (travelIn === E.OPP[travelOut]) return { id: 'belt-straight-e', dir: RUN[travelOut], still: true };
  const [id, dir] = CORNER[`${NAME[travelIn]}:${NAME[travelOut]}`];
  return { id, dir, still };
}
function deckFrame(d, t, still) {
  const i = still ? 0 : Math.floor(t * beltInfo.fps) % beltInfo.frames;
  return ((d.shift + (d.reverse ? -i : i)) % beltInfo.frames + beltInfo.frames) % beltInfo.frames;
}
function drawDeck(d, at, s, f) {
  const deck = img(BELT_ART[d.image.slice(0, -4)]); if (!ready(deck)) return;
  const [w, h] = d.size;
  ctx.drawImage(deck, (f % beltInfo.columns) * w, Math.floor(f / beltInfo.columns) * h, w, h, at.x + (d.at[0] - BELT_ROOT[0]) * s, at.y + (d.at[1] - BELT_ROOT[1]) * s, w * s, h * s);
}
const whole = (id, at, s) => { const im = img(BELT_ART[id.slice(0, -4)]); if (ready(im)) ctx.drawImage(im, at.x - BELT_ROOT[0] * s, at.y - BELT_ROOT[1] * s, BELT_FRAME[0] * s, BELT_FRAME[1] * s); };
function beltTile(k, at, t, opened, alpha, dt, st = S.line) {
  const sh = shapeOf(k, st), s = k2();
  ctx.save(); ctx.globalAlpha *= alpha;
  if (sh.junction) { junctionTile(k, sh.junction, at, t, opened || new Set(), dt, st); ctx.restore(); return; }
  const e = beltInfo.shapes[sh.id][sh.dir];
  whole(e.body, at, s);
  drawDeck(e.deck, at, s, deckFrame(e.deck, t, sh.still || st !== S.line));
  // A reached edge shows its notch; the lip over it sinks away. A turn's outer arc
  // draws whole while both its halves stand.
  const parts = Object.keys(e.lips), singles = new Set(parts.filter((p) => !p.includes('+')));
  const arc = parts.find((p) => p.includes('+') && p.split('+').every((x) => singles.has(x)));
  const halves = arc ? arc.split('+') : [];
  const open = opened || new Set();
  const sunk = {};
  for (const p of parts) if (p !== arc) sunk[p] = sinkStep(`${k}|${sh.id}|${p}`, e.notches[p] && open.has(p) ? 1 : 0, dt);
  for (const p of Object.keys(e.notches)) if (sunk[p] > 0) whole(e.notches[p], at, s);
  const all = arc && halves.every((x) => sunk[x] <= 0);
  for (const p of parts) {
    if (p === arc || (all && halves.includes(p))) continue;
    drawRail(img(BELT_ART[e.lips[p].slice(0, -4)]), at, s, sunk[p]);
  }
  if (all) drawRail(img(BELT_ART[e.lips[arc].slice(0, -4)]), at, s, 0);
  ctx.restore();
}
// A junction (approved for #100 in Godot, 2026-12-19): the body; each linked side's
// ordinary moving deck cut to its sector; at a corner between two links, the ordinary
// belt corner (base, deck and rounded inner rail) cut to that corner square; seams; and on
// a closed side the straight belt's rail, which sinks into a notch where a chair reaches.
const JQ = 0.35, JH = 0.63 * 0.7, CORNER_SEAM = 0.42;
const TURN = { N: (x, y) => [x, y], S: (x, y) => [-x, -y], E: (x, y) => [y, -x], W: (x, y) => [-y, x] };
const RIGHT = { N: 'E', E: 'S', S: 'W', W: 'N' }, LEFT = { N: 'W', E: 'N', S: 'E', W: 'S' };
// A corner piece by flow: [shape, direction, side in, side out].
const CORNERS = [['belt-corner-n-e', 'S', 'N', 'E'], ['belt-corner-n-e', 'E', 'W', 'N'], ['belt-corner-n-e', 'N', 'S', 'W'], ['belt-corner-n-e', 'W', 'E', 'S'],
  ['belt-corner-e-n', 'S', 'E', 'N'], ['belt-corner-e-n', 'E', 'N', 'W'], ['belt-corner-e-n', 'N', 'W', 'S'], ['belt-corner-e-n', 'W', 'S', 'E']];
function junctionTile(k, name, at, t, opened, dt, st) {
  const b = st.belts[k], links = E.linksOf(b), s = k2(), cy = at.y - JH * cell, still = st !== S.line;
  const P = (lx, ly) => [at.x + lx * cell, cy - ly * cell];
  const body = img(BELT_ART['junction-' + name]);
  if (ready(body)) ctx.drawImage(body, at.x - BELT_ROOT[0] * s, at.y - BELT_ROOT[1] * s, BELT_FRAME[0] * s, BELT_FRAME[1] * s);
  for (const e of links) {
    const travel = b.ins.includes(e) ? E.OPP[e] : e, d = beltInfo.shapes['belt-straight-e'][RUN[travel]].deck;
    const poly = [[0, 0], ...(links.includes(RIGHT[e]) ? [] : [[JQ, 0]]), [JQ, JQ], [JQ, 0.52], [-JQ, 0.52], [-JQ, JQ], ...(links.includes(LEFT[e]) ? [] : [[-JQ, 0]])];
    ctx.save(); ctx.beginPath();
    poly.forEach(([x, y], i) => { const [sx, sy] = P(...TURN[e](x, y)); i ? ctx.lineTo(sx, sy) : ctx.moveTo(sx, sy); });
    ctx.closePath(); ctx.clip(); drawDeck(d, at, s, deckFrame(d, t, still)); ctx.restore();
  }
  const corners = [];
  for (const [row, col] of [['N', 'E'], ['N', 'W'], ['S', 'E'], ['S', 'W']]) {
    if (!links.includes(row) || !links.includes(col)) continue;
    let piece = null;
    for (const c of CORNERS) if ((c[2] === row && c[3] === col) || (c[2] === col && c[3] === row)) if (!piece || b.ins.includes(c[2])) piece = c;
    const sx = col === 'E' ? 1 : -1, x0 = at.x + sx * JQ * cell, yCut = at.y + (row === 'N' ? -JQ : JQ) * cell - JH * cell, far = cell * 4;
    corners.push({ e: beltInfo.shapes[piece[0]][piece[1]], box: [Math.min(x0, x0 + sx * far), row === 'N' ? yCut - far : yCut, far, far] });
  }
  const clipped = (box, fn) => { ctx.save(); ctx.beginPath(); ctx.rect(...box); ctx.clip(); fn(); ctx.restore(); };
  for (const c of corners) clipped(c.box, () => { whole(c.e.body, at, s); drawDeck(c.e.deck, at, s, deckFrame(c.e.deck, t, still)); });
  const ends = [];
  for (const [v, hz] of [['N', 'E'], ['N', 'W'], ['S', 'E'], ['S', 'W']]) if (links.includes(v) && links.includes(hz)) ends.push([hz === 'E' ? CORNER_SEAM : -CORNER_SEAM, v === 'N' ? CORNER_SEAM : -CORNER_SEAM]);
  for (const e of E.SIDES) if (!links.includes(e)) ends.push(TURN[e](0, JQ));
  ctx.save(); ctx.strokeStyle = 'rgba(12,14,18,.85)'; ctx.lineWidth = 1.6; ctx.lineCap = 'round';
  for (const [x, y] of ends) { ctx.beginPath(); ctx.moveTo(...P(0, 0)); ctx.lineTo(...P(x, y)); ctx.stroke(); }
  ctx.restore();
  for (const e of E.SIDES) {
    if (links.includes(e)) continue;
    const sh = beltInfo.shapes['belt-straight-e'][e === 'N' || e === 'S' ? 'S' : 'E'];
    const h = sinkStep(`${k}|junction|${e}`, sh.notches[e] && opened.has(e) ? 1 : 0, dt);
    if (h > 0 && sh.notches[e]) whole(sh.notches[e], at, s);
    drawRail(img(BELT_ART[sh.lips[e].slice(0, -4)]), at, s, h);
  }
  for (const c of corners) {
    const lips = c.e.lips;
    for (const p of Object.keys(lips)) { const hv = p.split('+'); if (hv.length === 2 && !lips[hv[0]] && !lips[hv[1]]) clipped(c.box, () => whole(lips[p], at, s)); }
  }
}
// A seat's layers, each an item in the room's depth sort. A guest sorts just after their
// chair's seat layer. Each layer is cut where the piece's other layers cover it, so
// layers that tie stack correctly in either order.
function seatLayers(it, alpha, grow = 1) {
  const info = seatInfo.pieces[it.id], d = info.directions[it.dir], c = centreOf(it), at = base(c.x, c.y), s = k2();
  return d.layers.map((l) => {
    const y = l.layer === 'deck' ? c.y - 0.6 : c.y - (l.north + l.south) / 2;
    return { y, order: 1, layer: l, draw: () => {
      const im = img(SEAT_ART[l.image.slice(0, -4)]); if (!ready(im)) return;
      ctx.save(); ctx.globalAlpha *= alpha;
      ctx.translate(at.x, at.y + (1 - grow) * 0.3 * cell); ctx.scale(grow, grow);
      ctx.drawImage(im, -info.root[0] * s, -info.root[1] * s, info.frame[0] * s, info.frame[1] * s);
      ctx.restore();
    } };
  });
}
function chairDepth(it, chair) {
  const info = seatInfo.pieces[it.id], name = info.chairs[chair].layer, ch = chairsOf(it)[chair], c = centreOf(it);
  const ls = info.directions[it.dir].layers.filter((l) => l.layer === name);
  // The split layer holding the chair: the one whose middle is nearest the chair's row.
  const l = ls.reduce((a, b) => (Math.abs(c.y - (b.north + b.south) / 2 - ch.y) < Math.abs(c.y - (a.north + a.south) / 2 - ch.y) ? b : a));
  return c.y - (l.north + l.south) / 2;
}
function roundTile(x, y, fill, stroke, dash, inset = 3) {
  ctx.save(); ctx.fillStyle = fill; ctx.strokeStyle = stroke; ctx.lineWidth = 2.5; if (dash) ctx.setLineDash(dash);
  ctx.beginPath(); ctx.roundRect(origin.x + x * cell + inset, origin.y + y * cell + inset, cell - inset * 2, cell - inset * 2, 8);
  if (fill) ctx.fill(); if (stroke) ctx.stroke(); ctx.restore();
}
// The reach and entrance overlay for one seat (ghost or placed).
function overlay(it, reachable, valid = true) {
  const chairs = chairsOf(it), ents = entrances(it, reachable), ways = waysIn(it, reachable);
  for (const ch of chairs) for (const s of ch.reach) {
    const [x, y] = step(ch.x, ch.y, s);
    if (!inside(x, y) && !BELTS.has(key(x, y))) continue;
    if (BELTS.has(key(x, y))) {
      // The reached edge itself: a bright bar on the shared side.
      const b = base(x, y), [vx, vy] = VEC[OPP[s]];
      ctx.save(); ctx.strokeStyle = '#bff3ff'; ctx.lineWidth = 4; ctx.lineCap = 'round'; ctx.shadowColor = '#36d2ff'; ctx.shadowBlur = 8;
      const ex = b.x + vx * cell * 0.46, ey = b.y + vy * cell * 0.46, px = -vy * cell * 0.36, py = vx * cell * 0.36;
      ctx.beginPath(); ctx.moveTo(ex - px, ey - py); ctx.lineTo(ex + px, ey + py); ctx.stroke(); ctx.restore();
    } else roundTile(x, y, 'rgba(70,214,255,.08)', 'rgba(54,210,255,.75)', [5, 4]);
  }
  chairs.forEach((ch, i) => {
    for (const s of ch.enter) {
      const [x, y] = step(ch.x, ch.y, s);
      if (BELTS.has(key(x, y)) || !inside(x, y)) continue;                      // a belt side is reach, a wall is just a wall
      const usable = ents[i].some((e) => e.side === s);
      arrow(x, y, s, usable);
    }
    if (!ways[i].length) noEntry(ch.sit.x, ch.sit.y);
  });
  for (const [x, y] of tilesOf(it)) roundTile(x, y, valid ? 'rgba(255,241,211,.18)' : 'rgba(255,95,72,.34)', valid ? 'rgba(255,241,211,.9)' : '#b84432', null, 2);
}
// A cream chevron on an entrance tile, pointing into the chair; dim and crossed when blocked.
function arrow(x, y, side, usable) {
  const b = base(x, y), [vx, vy] = VEC[OPP[side]];
  const cx = b.x + vx * cell * 0.22, cy = b.y + vy * cell * 0.22, px = -vy, py = vx, r = cell * 0.16;
  ctx.save(); ctx.lineJoin = 'round'; ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(cx - vx * r + px * r, cy - vy * r + py * r); ctx.lineTo(cx + vx * r * 0.6, cy + vy * r * 0.6); ctx.lineTo(cx - vx * r - px * r, cy - vy * r - py * r);
  ctx.strokeStyle = '#592c10'; ctx.lineWidth = 8; ctx.globalAlpha = usable ? 1 : 0.45; ctx.stroke();
  ctx.strokeStyle = usable ? '#fff1d3' : '#e9c7b8'; ctx.lineWidth = 4.5; ctx.stroke();
  if (!usable) {
    ctx.globalAlpha = 1; ctx.strokeStyle = '#d94a35'; ctx.lineWidth = 3.5;
    ctx.beginPath(); ctx.moveTo(cx - r * 0.7, cy - r * 0.7); ctx.lineTo(cx + r * 0.7, cy + r * 0.7); ctx.moveTo(cx + r * 0.7, cy - r * 0.7); ctx.lineTo(cx - r * 0.7, cy + r * 0.7); ctx.stroke();
  }
  ctx.restore();
}
// A chair nobody can get into: a red no-entry badge above its seat.
function noEntry(x, y) {
  const b = base(x, y), cx = b.x, cy = b.y - 0.95 * cell, r = 0.2 * cell;
  ctx.save(); ctx.fillStyle = '#d94a35'; ctx.strokeStyle = '#fff1d3'; ctx.lineWidth = 2.5; ctx.shadowColor = '#0006'; ctx.shadowBlur = 4;
  ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.fill(); ctx.stroke(); ctx.shadowBlur = 0;
  ctx.fillStyle = '#fff1d3'; ctx.fillRect(cx - r * 0.6, cy - r * 0.18, r * 1.2, r * 0.36); ctx.restore();
}
const STREET_PROPS = [['street-lantern-S', 0.1, N + 0.25], ['street-lantern-S', 5.9, N + 0.25], ['street-lantern-S', 1.6, N + 1.45], ['street-lantern-S', 4.6, N + 1.45], ['planter-S', 0.15, N + 1.5], ['bench-S', 5.65, N + 1.5]];
function popScale(s) { if (s >= 0.32) return 1; const q = s / 0.32; return q < 0.6 ? 0.6 + 0.55 * (q / 0.6) : 1.15 - 0.15 * ((q - 0.6) / 0.4); }

// On the Belt tab everything but belt and hatches fades back (eased in and out), as the kitchen.
let dimNow = 1;
const DIM = 0.38;
const building = () => open && tab === 'belt';
function faded(fn) { ctx.save(); ctx.globalAlpha *= dimNow; fn(); ctx.restore(); }
const dim = (it) => ({ ...it, draw: () => faded(it.draw) });
let lastT = 0;
function frame(now) {
  requestAnimationFrame(frame);
  const t = now / 1000, dt = Math.min(0.1, lastT ? t - lastT : 0); lastT = t;
  stepPlates(dt); stepGuests(dt);
  dimNow += ((building() ? DIM : 1) - dimNow) * Math.min(1, dt * 10);
  const q = tickPhase();
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.fillStyle = NIGHT; ctx.fillRect(0, 0, 390, 844);
  faded(() => { for (let y = N - 1; y <= N + Math.ceil(STREET); y++) for (let x = -1; x <= N; x++) kit('boardwalk-S', base(x, y)); });
  const fadeTop = origin.y + (N + STREET - 1.1) * cell, fadeEnd = origin.y + (N + STREET + 0.2) * cell;
  const fade = ctx.createLinearGradient(0, fadeTop, 0, fadeEnd);
  fade.addColorStop(0, 'rgba(21,27,60,0)'); fade.addColorStop(1, NIGHT);
  ctx.fillStyle = fade; ctx.fillRect(0, fadeTop, 390, 844 - fadeTop);
  faded(() => {
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) sprite('floor-cream', base(x, y));
    for (let x = -1; x <= N; x++) { sprite('backdrop-wall', base(x, -0.5)); kit('north-wall-S', base(x, -0.5)); }
  });

  const items = [], opened = openRails(), tinted = building() ? new Set() : reachedBelts(), loose = new Set(E.looseEnds(S.line));
  const under = [];
  for (const k of Object.keys(S.line.belts)) { const [x, y] = E.xy(k); items.push({ y, order: 0, draw: () => (tinted.has(k) ? tintedBeltTile(k, base(x, y), t, opened.get(k), dt) : beltTile(k, base(x, y), t, opened.get(k), 1, dt)) }); }
  if (typeof active === 'string' && !S.line.belts[active]) active = null;
  for (const g of currentGhosts()) {
    if (g.kind === 'outlet') { const c = g.to; items.push({ y: c.at, order: 4.6, draw: () => beckon(hatchAt(c.wall, c.at), t) }); continue; }
    items.push({ y: E.xy(g.to)[1], order: 1.5, draw: () => ghost(g, t) });
  }
  for (const [k, p] of Object.entries(S.line.plates)) {
    const at = platePoint(k, p, q), row = (at.y - origin.y) / cell - 0.5, grow = p.born === S.line.tick ? Math.min(1, q * 1.6) : 1;
    items.push({ y: Math.round(row), order: 2, draw: () => sprite('dish-salmon', { x: at.x, y: at.y - DECK }, { grow }) });
  }
  for (const d of departing) {
    const from = base(...E.xy(d.tile)), to = wallPoint(d.tile, d.side, 0.75), at = { x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q };
    if (q < 1) items.push({ y: E.xy(d.tile)[1], order: 2, draw: () => sprite('dish-salmon', { x: at.x, y: at.y - DECK }, { grow: 1 - q * 0.6 }) });
  }
  const firstPiece = items.length;
  for (const it of S.items) {
    if (drag && drag.item === it) continue;
    const grow = it.born ? popScale((now - it.born) / 1000) : 1;
    if (isSeat(it)) items.push(...seatLayers(it, 1, grow));
    else { const c = centreOf(it); items.push({ y: c.y, order: 1, draw: () => sprite(spec(it).art, base(c.x, c.y), { t, grow }) }); }
  }
  for (const q of guests) {
    if (q.state === 'gone') continue;
    let y = q.y + 0.02;
    if ((q.seated || q.state === 'scoot' || q.state === 'scootOut') && q.task && S.items.includes(q.task.item)) {
      const near = q.seated || Math.hypot(q.x - chairsOf(q.task.item)[q.task.chair].sit.x, q.y - chairsOf(q.task.item)[q.task.chair].sit.y) < 0.6;
      if (near) y = chairDepth(q.task.item, q.task.chair) + 0.001;
    }
    const clip = guestClip(q), at = base(q.x, q.y);
    at.y -= (q.hop || 0) * 0.07 * cell;
    const ct = clip === 'sit-down' || clip === 'stand-up' ? clock - (q.state === 'scootOut' ? q.clipAt : q.since) : t + q.n * 0.37;
    items.push({ y, order: 3, draw: () => sprite(q.art, at, { clip, dir: q.dir, t: ct }) });
    if (q.bubble) items.push({ y: 98, order: 9, draw: () => sprite(`bubble-${q.bubble.kind}`, base(q.x, q.y), { clip: clock - q.bubble.at < 1 ? 'appear' : 'idle', t: clock - q.bubble.at < 1 ? clock - q.bubble.at : t }) });
  }
  for (const f of [...flights]) {   // a plate hops from the belt to the guest who took it
    const k = (clock - f.at) / 0.35;
    if (k >= 1 || !guests.includes(f.q)) { flights.splice(flights.indexOf(f), 1); continue; }
    const to = base(f.q.x, f.q.y - 0.55), p = { x: f.from.x + (to.x - f.from.x) * k, y: f.from.y + (to.y - f.from.y) * k - Math.sin(Math.PI * k) * 0.4 * cell };
    items.push({ y: 97, order: 9, draw: () => sprite('dish-salmon', { x: p.x, y: p.y - 57.3 * cell / 128 }) });
  }
  if (drag && drag.cell) {
    const ghost = { id: drag.id, x: drag.cell.x, y: drag.cell.y, dir: drag.dir };
    if (PIECES[drag.id].kind === 'seat') items.push(...seatLayers(ghost, drag.valid ? 0.85 : 0.45));
    else items.push({ y: ghost.y, order: 1.5, draw: () => sprite(PIECES[drag.id].art, base(ghost.x, ghost.y), { t, alpha: drag.valid ? 0.85 : 0.45 }) });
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
  // Everything after the belt and plates fades while building, but the hatches.
  for (let i = firstPiece; i < items.length; i++) items[i] = dim(items[i]);
  for (const c of S.line.connectors) {
    const at = hatchAt(c.wall, c.at), id = `hatch-${c.kind}-E`;
    items.push({ y: c.at, order: 4.5, draw: () => { kit(id, at); if (building()) carets(c, id, at, t); if (active === c) ring(at); } });
  }
  items.sort((a, b) => a.y - b.y || a.order - b.order);
  for (const it of items) it.draw();
  if (building() && typeof active === 'string') selected1(base(...E.xy(active)), t);
  // Loose ends: a red warning bubble over the tile, bobbing (while building).
  if (building()) for (const k of loose) {
    if (k === active) continue;
    const b = base(...E.xy(k)), bob = Math.sin(t * 3 + b.x) * 2, w = img(ALERT), g = img(WARN);
    if (ready(w)) ctx.drawImage(w, b.x - 15, b.y - 1.25 * cell + bob - 16, 30, 32);
    if (ready(g)) ctx.drawImage(g, b.x - 9, b.y - 1.25 * cell + bob - 12, 18, 18);
  }

  // The overlay sits over the room: on the piece being placed, the selected piece, or every seat.
  if (building()) { /* the belt tab shows no seat overlays */ }
  else if (drag && drag.cell && PIECES[drag.id].kind === 'seat') overlay({ id: drag.id, x: drag.cell.x, y: drag.cell.y, dir: drag.dir }, flood({ id: drag.id, x: drag.cell.x, y: drag.cell.y, dir: drag.dir }, drag.item), drag.valid);
  else if (drag && drag.cell) for (const [x, y] of tilesOf({ id: drag.id, x: drag.cell.x, y: drag.cell.y, dir: 'S' })) roundTile(x, y, drag.valid ? 'rgba(111,224,140,.42)' : 'rgba(255,95,72,.42)', drag.valid ? '#2c6b34' : '#b84432');
  else {
    const reach = flood();
    for (const it of S.items) if (isSeat(it) && (always || it === selected)) overlay(it, reach);
    if (selected && !isSeat(selected) && S.items.includes(selected)) for (const [x, y] of tilesOf(selected)) roundTile(x, y, 'rgba(255,241,211,.4)', '#fff1d3', null, 2);
  }

  ctx.save(); ctx.globalCompositeOperation = 'lighter';
  ctx.beginPath(); ctx.rect(0, origin.y + (N + 0.28) * cell, 390, 844); ctx.clip();
  for (const l of lanterns) {
    const g = ctx.createRadialGradient(l.x, l.y, 0, l.x, l.y, 1.3 * cell);
    g.addColorStop(0, 'rgba(255,160,60,.2)'); g.addColorStop(1, 'rgba(255,160,60,0)');
    ctx.fillStyle = g; ctx.fillRect(l.x - 1.3 * cell, l.y - 1.3 * cell, 2.6 * cell, 2.6 * cell);
  }
  ctx.restore();
  placeActions();
}

// ---------------------------------------------------------------- belt building (#100)
// The active head (a tile or an inlet) shows tinted ghosts of what it can lay next; with
// nothing active, every unconnected inlet shows its first tile. A ghost is refused where
// a piece, the doorstep or a guest stands.
const TINT = { build: '#6fe0ff', joint: '#ffc24a', outlet: '#6fe0ff' };
function hatchAt(wall, at) { return { x: wall === 'W' ? origin.x - 0.2 * cell : origin.x + N * cell + 0.2 * cell, y: base(0, at).y }; }
function blockedFor(k) {
  const [x, y] = E.xy(k);
  if (k === DOORSTEP) return 'Keep the doorway clear';
  if (itemAt(x, y)) return 'A piece stands here';
  if (guests.some((q) => q.state !== 'gone' && q.state !== 'out' && q.state !== 'street' && Math.round(q.x) === x && Math.round(q.y) === y)) return 'A guest is standing here';
  return null;
}
function currentGhosts() {
  if (!building()) return [];
  const ok = (g) => g.kind !== 'build' || !blockedFor(g.to);
  if (active != null) return E.ghostsOf(S.line, active).filter(ok).map((g) => ({ ...g, head: active }));
  return S.line.connectors.filter((c) => c.kind === 'in').flatMap((c) => E.ghostsOf(S.line, c).filter((g) => g.kind === 'build' && ok(g)).map((g) => ({ ...g, head: c })));
}
let gcv = null;
function ghost(g, t) {
  const H = { ...S.line, belts: structuredClone(S.line.belts) };
  if (!E.draw(H, g.head, g.to).ok) return;
  if (!gcv) { gcv = document.createElement('canvas'); gcv.width = 390 * scale; gcv.height = 844 * scale; }
  const gctx = gcv.getContext('2d'), at = base(...E.xy(g.to)), keep = ctx;
  gctx.setTransform(scale, 0, 0, scale, 0, 0); gctx.clearRect(0, 0, 390, 844);
  ctx = gctx; try { beltTile(g.to, at, 0, null, 1, 0, H); } finally { ctx = keep; }
  gctx.globalCompositeOperation = 'source-atop'; gctx.globalAlpha = 0.6; gctx.fillStyle = TINT[g.kind]; gctx.fillRect(0, 0, 390, 844);
  gctx.globalCompositeOperation = 'source-over'; gctx.globalAlpha = 1;
  ctx.save(); ctx.globalAlpha = 0.62 + 0.18 * Math.sin(t * 4); ctx.drawImage(gcv, 0, 0, 390, 844); ctx.restore();
}
function ring(at, color = '#6fe0ff') {
  ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = 3; ctx.shadowColor = color; ctx.shadowBlur = 8;
  ctx.beginPath(); ctx.ellipse(at.x, at.y - 0.25 * cell, 0.55 * cell, 0.42 * cell, 0, 0, Math.PI * 2); ctx.stroke(); ctx.restore();
}
// The active tile: a cyan outline round the whole belt piece.
function selected1(at, t) {
  const top = at.y - DECK - cell * 0.5, bottom = at.y + cell * 0.5;
  ctx.save(); ctx.strokeStyle = '#6fe0ff'; ctx.lineWidth = 3; ctx.shadowColor = '#6fe0ff'; ctx.shadowBlur = 10;
  ctx.globalAlpha = 0.8 + 0.2 * Math.sin(t * 4);
  ctx.beginPath(); ctx.roundRect(at.x - cell * 0.5, top, cell, bottom - top, 8); ctx.stroke(); ctx.restore();
}
// An outlet the active tile can run into: a steady ring and one closing in on it.
function beckon(at, t) {
  const f = (t * 0.9) % 1, cy = at.y - 0.25 * cell;
  ctx.save(); ctx.strokeStyle = TINT.outlet; ctx.shadowColor = TINT.outlet; ctx.shadowBlur = 8;
  ctx.lineWidth = 3; ctx.beginPath(); ctx.ellipse(at.x, cy, 0.55 * cell, 0.42 * cell, 0, 0, Math.PI * 2); ctx.stroke();
  const k = 1 + 1.1 * (1 - f) * (1 - f);
  ctx.globalAlpha = Math.min(1, f * 3) * (1 - f * 0.3); ctx.lineWidth = 2.5;
  ctx.beginPath(); ctx.ellipse(at.x, cy, 0.55 * cell * k, 0.42 * cell * k, 0, 0, Math.PI * 2); ctx.stroke();
  ctx.restore();
}
// The glass on a hatch's top, found once per sprite from its pixels.
const glassBoxes = {};
function glassOf(id) {
  if (id in glassBoxes) return glassBoxes[id];
  const im = KIT[id]; if (!ready(im)) return null;
  const c = document.createElement('canvas'); c.width = im.naturalWidth; c.height = im.naturalHeight;
  const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(im, 0, 0);
  const d = g.getImageData(0, 0, c.width, c.height).data;
  const glass = (x, y) => { const i = (y * c.width + x) * 4, hi = Math.max(d[i], d[i + 1], d[i + 2]), lo = Math.min(d[i], d[i + 1], d[i + 2]); return d[i + 3] > 200 && hi > 150 && hi - lo > 80; };
  let x0 = 1e9, y0 = -1, x1 = -1, y1 = -1;
  for (let y = 0; y < c.height; y++) {
    let n = 0, a = 1e9, b = -1;
    for (let x = 0; x < c.width; x++) if (glass(x, y)) { n++; a = Math.min(a, x); b = Math.max(b, x); }
    if (n > 3) { if (y0 < 0) y0 = y; y1 = y; x0 = Math.min(x0, a); x1 = Math.max(x1, b); }
    else if (y0 >= 0) break;
  }
  const piece = kitInfo.pieces[id.replace(/-[NESW]$/, '')], k = cell / kitInfo.cellSize, [rx, ry] = piece.root;
  const sx = piece.frameSize[0] / c.width, sy = piece.frameSize[1] / c.height;
  return (glassBoxes[id] = x1 < 0 ? null : { x0: (x0 * sx - rx) * k, y0: (y0 * sy - ry) * k, x1: ((x1 + 1) * sx - rx) * k, y1: ((y1 + 1) * sy - ry) * k });
}
// Carets drift across a hatch's top glass the way plates go.
const SCREEN = { N: [0, -1], S: [0, 1], E: [1, 0], W: [-1, 0] };
function carets(c, id, at, t) {
  const box = glassOf(id); if (!box) return;
  const into = OPP[c.wall], dir = c.kind === 'in' ? into : c.wall;
  const [dx, dy] = SCREEN[dir];
  const L = at.x + box.x0, T = at.y + box.y0, W = box.x1 - box.x0, H = box.y1 - box.y0;
  const cx = L + W / 2, cy = T + H / 2, along = dx ? W : H, across = dx ? H : W;
  const w = Math.min(across * 0.22, along * 0.28), span = along / 2 + w;
  ctx.save(); ctx.beginPath(); ctx.rect(L, T, W, H); ctx.clip();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (let i = 0; i < 2; i++) {
    const f = (t * 0.7 + i / 2) % 1, o = (f - 0.5) * span * 2, x = cx + dx * o, y = cy + dy * o;
    ctx.globalAlpha = 0.9 * Math.sin(f * Math.PI);
    ctx.beginPath();
    ctx.moveTo(x - dx * w - dy * w * 1.4, y - dy * w - dx * w * 1.4); ctx.lineTo(x + dx * w * 0.5, y + dy * w * 0.5); ctx.lineTo(x - dx * w + dy * w * 1.4, y - dy * w + dx * w * 1.4);
    ctx.strokeStyle = '#ffffff'; ctx.lineWidth = Math.max(2, w * 0.55); ctx.stroke();
  }
  ctx.restore();
}
function guestClip(q) {
  if (q.state === 'scoot') return clock - q.since < SIT ? 'sit-down' : 'seated-wait';
  if (q.state === 'scootOut') {
    const standFrom = (q.scoot.seq.length - 2) * SHUFFLE;
    if (clock - q.since >= standFrom) { q.clipAt = q.since + standFrom; return 'stand-up'; }
    return 'seated-wait';
  }
  if (q.seated) return q.eatLeft > 0 && clock >= (q.ateAt || 0) ? 'eat' : 'seated-wait';
  if (q.state === 'atDoor' || q.state === 'queue') return 'stand';
  return 'walk';
}

// ---------------------------------------------------------------- UI
const phone = $('#phone'), band = $('#band'), palette = $('#palette');
$('#cashIcon').src = CASH; $('#sell img').src = CASH;
const toPhone = (e) => { const r = phone.getBoundingClientRect(); return { x: (e.clientX - r.left) * 390 / r.width, y: (e.clientY - r.top) * 844 / r.height }; };
const cellAt = (p) => ({ x: Math.floor((p.x - origin.x) / cell), y: Math.floor((p.y - origin.y) / cell) });
const overPalette = (p) => !palette.hidden && p.y >= palette.offsetTop;

// Card pictures: seats are composed from their own layers (S pose); decor uses the goods atlas.
const THUMBS = {};
async function seatThumb(id) {
  const info = seatInfo.pieces[id], d = info.directions.S;
  const ims = await Promise.all(d.layers.map((l) => new Promise((res) => { const i = new Image(); i.onload = () => res(i); i.src = SEAT_ART[l.image.slice(0, -4)]; })));
  const c = document.createElement('canvas'); c.width = info.frame[0]; c.height = info.frame[1];
  const g = c.getContext('2d');
  [...d.layers.keys()].sort((a, b) => (d.layers[a].layer === 'deck' ? -9 : -(d.layers[a].north + d.layers[a].south)) - (d.layers[b].layer === 'deck' ? -9 : -(d.layers[b].north + d.layers[b].south))).forEach((i) => g.drawImage(ims[i], 0, 0));
  const px = g.getImageData(0, 0, c.width, c.height).data;
  let x0 = c.width, y0 = c.height, x1 = 0, y1 = 0;
  for (let y = 0; y < c.height; y++) for (let x = 0; x < c.width; x++) if (px[(y * c.width + x) * 4 + 3] > 8) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
  const side = Math.max(x1 - x0, y1 - y0) + 16, out = document.createElement('canvas'); out.width = out.height = 140;
  out.getContext('2d').drawImage(c, (x0 + x1) / 2 - side / 2, y1 + 8 - side, side, side, 0, 0, 140, 140);
  THUMBS[id] = out.toDataURL();
  renderBand();
}
for (const id of ORDER) if (PIECES[id].kind === 'seat') seatThumb(id);
function thumb(id) {
  if (THUMBS[id]) return `<span class="thumb art" style="background-image:url(${THUMBS[id]})"></span>`;
  const g = goodsManifest.sprites[PIECES[id].art]; if (!g) return '<span class="thumb"></span>';
  const [x, y, w] = g.region, s = 70 / w, [aw, ah] = goodsManifest.atlas_size;
  return `<span class="thumb" style="background-image:url(${ATLAS});background-size:${aw * s}px ${ah * s}px;background-position:${-x * s}px ${-y * s}px"></span>`;
}
function renderBand() {
  if (tab === 'belt') return renderBeltBand();
  const keep = band.scrollLeft;
  band.innerHTML = ORDER.map((id) => {
    const p = PIECES[id], short = p.price > S.cash;
    return `<button class="good${short ? ' short' : ''}" data-good="${id}" aria-label="${p.name}, $${p.price}. Drag up into the room to buy">${thumb(id)}<span class="name">${p.name}</span><span class="ui-chip${short ? ' short' : ''}"><img src="${CASH}" alt="">${money(p.price)}</span></button>`;
  }).join('');
  band.scrollLeft = keep;
}
// The Belt tab's sheet acts on the active tile: take it up.
function renderBeltBand() {
  const tile = typeof active === 'string' ? active : null;
  const tools = [
    { id: 'remove', name: 'Remove', inner: '<span class="ui-glyph g-trash"></span>', on: !!tile, label: 'Remove the selected belt tile' },
  ];
  band.innerHTML = tools.map((x) => `<button class="good tool" data-tool="${x.id}" ${x.on ? '' : 'disabled'} aria-label="${x.label}"><span class="thumb">${x.inner}</span><span class="name">${x.name}</span></button>`).join('');
}
function render() {
  palette.hidden = !open;
  $('#buildLabel').textContent = open ? 'Hide' : 'Build';
  $('#build').setAttribute('aria-expanded', open);
  for (const b of document.querySelectorAll('.tabs [data-tab]')) { const on = b.dataset.tab === tab; b.classList.toggle('selected', on); b.setAttribute('aria-selected', on); }
  const ins = $('#instruction');
  ins.hidden = !building();
  ins.textContent = active == null ? 'tap an inlet or your belt' : 'tap a lit tile to lay belt';
  renderBand();
}
document.querySelector('.tabs').addEventListener('click', (e) => {
  const b = e.target.closest('[data-tab]'); if (!b) return;
  tab = b.dataset.tab; active = null; selected = null; render();
});
band.addEventListener('click', (e) => {
  const b = e.target.closest('.tool'); if (!b || b.disabled) return;
  if (b.dataset.tool === 'remove') removeActive();
});
const pointFor = (h) => typeof h === 'object' ? hatchAt(h.wall, h.at) : base(...E.xy(h));
function selectHead(head) { active = head; render(); }
function connectorAtPoint(p) {
  let best = null, bd = 1e9;
  for (const c of S.line.connectors) {
    const at = hatchAt(c.wall, c.at), dx = p.x - at.x, dy = p.y - (at.y - 0.3 * cell);
    if (Math.abs(dx) < 0.5 * cell && Math.abs(dy) < 0.62 * cell) { const d = dx * dx + dy * dy; if (d < bd) { bd = d; best = c; } }
  }
  return best;
}
// A tile's raised piece reaches DECK above it: a point names the raised tile first.
const pieceTiles = (p) => [...new Set([cellAt({ x: p.x, y: p.y + DECK }), cellAt(p)].filter((c) => inside(c.x, c.y)).map((c) => key(c.x, c.y)))];
function ghostAt(p, hatch) {
  const gs = currentGhosts();
  for (const k of pieceTiles(p)) { const g = gs.find((x) => x.kind !== 'outlet' && x.to === k); if (g) return g; }
  return gs.find((x) => x.kind === 'outlet' && x.to === hatch) || null;
}
function beltTap(p) {
  const hatch = connectorAtPoint(p), g = ghostAt(p, hatch);
  if (g) {
    const why = g.kind === 'build' && blockedFor(g.to);
    if (why) return callout(why, pointFor(g.to));
    const r = E.draw(S.line, g.head, g.to);
    if (!r.ok) return callout(r.why, pointFor(g.to));
    if (g.kind === 'build') selectHead(g.to);
    else { selectHead(null); callout(g.kind === 'joint' ? 'Joined' : 'Runs into the outlet', pointFor(g.to), false); }
    return save();
  }
  if (hatch) {
    if (hatch.kind === 'in') return selectHead(active === hatch ? null : hatch);
    return callout('Plates here go back to the kitchen', pointFor(hatch), false);
  }
  const piece = pieceTiles(p).find((k) => S.line.belts[k]);
  if (piece) return selectHead(active === piece ? null : piece);
  // Tapping a seat or decor: say why belt cannot go there.
  const c = cellAt(p); if (inside(c.x, c.y) && itemAt(c.x, c.y)) return callout('Belt can’t go under pieces', base(c.x, c.y));
  selectHead(null);
}
function removeActive() {
  if (typeof active !== 'string') return;
  const back = E.feederOf(S.line, active); E.erase(S.line, active); save();
  selectHead(back);
}
function placeActions() {
  const a = $('#actions');
  if (building() || !selected || drag || !S.items.includes(selected)) { a.hidden = true; return; }
  a.hidden = false;
  const c = centreOf(selected), b = base(c.x, c.y), [, h] = sizeOf(selected.id, selected.dir);
  a.style.left = Math.max(110, Math.min(280, b.x)) + 'px';
  a.style.top = (b.y - (h / 2 + 1.05) * cell - 50) + 'px';
  const price = spec(selected).price;
  if (a.dataset.price !== String(price)) { $('#sell').innerHTML = `Sell&nbsp;<img src="${CASH}" alt="">${money(price)}`; a.dataset.price = price; }
  $('#sell').setAttribute('aria-label', `Sell for $${price}`);
}
function roll() {
  const from = shownCash, to = S.cash, t0 = performance.now(), el = $('#cash');
  shownCash = to;
  const go = (t) => { const q = Math.min(1, (t - t0) / 450); el.textContent = money(Math.round(from + (to - from) * q)); if (q < 1) requestAnimationFrame(go); };
  requestAnimationFrame(go);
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
  el.textContent = text; el.style.top = (at.y - 48) + 'px';
  phone.append(el); clampX(el, at.x); setTimeout(() => el.remove(), 2200);
}
function clampX(el, x) { const h = el.offsetWidth / 2 + 8; el.style.left = Math.max(h, Math.min(390 - h, x)) + 'px'; }
function commit() { save(); roll(); render(); }

$('#build').addEventListener('click', () => { open = !open; active = null; render(); });
$('#pier').addEventListener('click', (e) => { const r = e.currentTarget; callout('The pier is not in this preview', { x: r.offsetLeft + r.offsetWidth / 2 + 40, y: r.offsetTop + 104 }, false); });
// Turn keeps the seat over the same tiles where it can (a 2x1 piece pivots about its first tile).
$('#turn').addEventListener('click', () => {
  if (!selected) return;
  const dir = TURN_ORDER[(TURN_ORDER.indexOf(selected.dir) + 1) % 4];
  const why = refusal(selected.id, selected.x, selected.y, dir, selected);
  if (why) { const c = centreOf(selected), b = base(c.x, c.y); return callout(why, { x: b.x, y: b.y - 1.2 * cell }); }
  selected.dir = dir; selected.born = performance.now(); reseat(selected); save();
});
$('#sell').addEventListener('click', () => {
  if (!selected) return;
  const p = spec(selected), c = centreOf(selected);
  S.items = S.items.filter((it) => it !== selected);
  S.cash += p.price; rise(base(c.x, c.y - 1), p.price);
  selected = null; commit();
});
// Seated guests ride along when their seat turns or moves.
function reseat(it) {
  const party = takenBy(it); if (!party) return;
  for (const q of party.members) if (q.seated && q.task) { const ch = chairsOf(it)[q.task.chair]; q.x = ch.sit.x; q.y = ch.sit.y; q.dir = ch.faces; }
}

// Palette: a mostly upward drag lifts the piece; sideways scrolls the band.
const SLOP = 8;
let press = null, roomPress = null;
band.addEventListener('pointerdown', (e) => {
  const btn = e.target.closest('.good'); if (!btn) return;
  press = { btn, id: btn.dataset.good, x: e.clientX, y: e.clientY, scroll: band.scrollLeft, mode: null, mouse: e.pointerType === 'mouse' };
  btn.classList.add('pressed');
});
band.addEventListener('click', (e) => {
  const btn = e.target.closest('.good'); if (!btn) return;
  const p = PIECES[btn.dataset.good], r = btn.getBoundingClientRect(), at = toPhone({ clientX: r.left + r.width / 2, clientY: r.top });
  if (p.price > S.cash) return callout(`Need $${money(p.price - S.cash)} more`, at);
  callout('Drag it up into the room', at, false);
});
window.addEventListener('pointermove', (e) => {
  if (press && !press.mode) {
    const dx = e.clientX - press.x, dy = e.clientY - press.y;
    if (Math.hypot(dx, dy) < SLOP) return;
    press.btn.classList.remove('pressed');
    if (-dy > Math.abs(dx)) {
      const p = PIECES[press.id];
      if (p.price > S.cash) { press.mode = 'done'; return callout(`Need $${money(p.price - S.cash)} more`, toPhone(e)); }
      press.mode = 'lift'; selected = null;
      drag = { from: 'palette', id: press.id, dir: 'S', cell: null, valid: false };
      const lift = $('#lift');
      if (THUMBS[press.id]) { lift.src = THUMBS[press.id]; lift.style.cssText = ''; }
      else { const [x, y, w] = goodsManifest.sprites[p.art].region, s = 76 / w, [aw, ah] = goodsManifest.atlas_size; lift.src = 'data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw=='; lift.style.cssText = `background:url(${ATLAS}) ${-x * s}px ${-y * s}px/${aw * s}px ${ah * s}px no-repeat`; }
      lift.hidden = false;
    } else press.mode = 'scroll';
  }
  if (press && press.mode === 'scroll' && press.mouse) band.scrollLeft = press.scroll - (e.clientX - press.x);
  if (drag) moveDrag(toPhone(e));
});
function moveDrag(p) {
  const lift = $('#lift'), tag = $('#ghostTag');
  const [w, h] = sizeOf(drag.id, drag.from === 'room' ? drag.dir : 'S');
  // The piece lands a little above the finger; a wider piece centres on it.
  const aim = { x: p.x - (w - 1) / 2 * cell, y: p.y - 0.7 * cell - (h - 1) / 2 * cell };
  const c = cellAt(aim);
  if (overPalette(p) || !inside(c.x, c.y)) {
    drag.cell = null; drag.valid = false; tag.hidden = true;
    lift.hidden = drag.from !== 'palette'; lift.style.left = p.x + 'px'; lift.style.top = p.y + 'px';
    return;
  }
  lift.hidden = true;
  if (drag.from === 'palette') drag.dir = bestDir(drag.id, c.x, c.y);
  drag.cell = c;
  drag.reason = refusal(drag.id, c.x, c.y, drag.dir, drag.item);
  drag.valid = !drag.reason;
  const ghost = { id: drag.id, x: c.x, y: c.y, dir: drag.dir };
  let note = '';
  if (drag.valid && PIECES[drag.id].kind === 'seat') {
    const ways = waysIn(ghost, flood(ghost, drag.item)), stuck = ways.filter((wy) => !wy.length).length;
    if (stuck) note = stuck === ways.length ? 'Guests can’t get in' : 'One chair can’t be reached';
  }
  const cc = centreOf(ghost), b = base(cc.x, cc.y), [, gh] = sizeOf(drag.id, drag.dir);
  tag.hidden = false;
  tag.style.left = b.x + 'px'; tag.style.top = (b.y - (gh / 2 + 0.95) * cell) + 'px';
  tag.innerHTML = (drag.valid
    ? (drag.from === 'palette' ? `<span class="ui-chip"><img src="${CASH}" alt="">${money(PIECES[drag.id].price)}</span>` : '')
    : `<span class="ui-tip warn">${drag.reason}</span>`) + (note ? `<span class="ui-tip">${note}</span>` : '');
  clampX(tag, b.x);
}
window.addEventListener('pointerup', (e) => endPress(e, true));
window.addEventListener('pointercancel', (e) => endPress(e, false));
function endPress(e, drop) {
  if (press) { press.btn.classList.remove('pressed'); if (press.mode) suppressClick(); press = null; }
  if (roomPress && !drag) roomPress = null;
  if (!drag) return;
  const d = drag; drag = null; roomPress = null;
  $('#lift').hidden = true; $('#ghostTag').hidden = true;
  if (drop && d.valid && d.cell) {
    if (d.from === 'palette') {
      const it = { id: d.id, x: d.cell.x, y: d.cell.y, dir: d.dir, born: performance.now() };
      S.items.push(it); S.cash -= PIECES[d.id].price;
      const c = centreOf(it); rise(base(c.x, c.y - 1), -PIECES[d.id].price);
      selected = it;
    } else { Object.assign(d.item, { x: d.cell.x, y: d.cell.y, born: performance.now() }); reseat(d.item); selected = d.item; }
    commit();
  } else {
    if (d.from === 'room') selected = d.item;
    if (drop && d.cell && d.reason) { const b = base(d.cell.x, d.cell.y); callout(d.reason, { x: b.x, y: b.y - 1.2 * cell }); }
    render();
  }
}
function suppressClick() { const stop = (ev) => { ev.stopPropagation(); ev.preventDefault(); }; window.addEventListener('click', stop, { capture: true, once: true }); setTimeout(() => window.removeEventListener('click', stop, { capture: true }), 0); }
// The room: a press selects the piece under the finger (tall art reaches one row up); a drag moves it.
canvas.addEventListener('pointerdown', (e) => {
  if (building()) { beltPress = toPhone(e); return; }
  const p = toPhone(e), c = cellAt(p);
  const hit = itemAt(c.x, c.y) || itemAt(c.x, c.y + 1);
  selected = hit || null;
  if (hit) { roomPress = { target: hit, x: e.clientX, y: e.clientY }; canvas.setPointerCapture(e.pointerId); }
  render();
});
let beltPress = null;
canvas.addEventListener('pointerup', (e) => { if (!beltPress) return; const p = toPhone(e); if (Math.hypot(p.x - beltPress.x, p.y - beltPress.y) < 14) beltTap(p); beltPress = null; });
canvas.addEventListener('pointermove', (e) => {
  if (roomPress && !drag && Math.hypot(e.clientX - roomPress.x, e.clientY - roomPress.y) > SLOP) {
    const t = roomPress.target;
    drag = { from: 'room', id: t.id, dir: t.dir, item: t, cell: null, valid: false };
    selected = null; render();
  }
});

// ---------------------------------------------------------------- review bar
$('#solo').addEventListener('click', () => addParty(1));
$('#outlet').addEventListener('click', () => { const K = E.key, L = S.line; lay(L, K(1, 3), K(0, 3), L.connectors[1]); save(); });
$('#rich').addEventListener('click', () => { S.cash = 2000; commit(); });
$('#reset').addEventListener('click', () => { S = START(); guests = []; parties = []; selected = null; active = null; commit(); });
$('#clearBelt').addEventListener('click', () => { S.line = E.createKitchen(CONNECTORS, { cash: 0, items: { 0: 'salmon', 2: 'salmon' } }); S.line.connectors[1].mode = 'clear'; active = null; commit(); });
$('#always').addEventListener('change', (e) => { always = e.target.checked; });
window.preview = { addParty, guests: () => guests, items: () => S.items, line: () => S.line, E, openRails, chairsOf, flood, beltTap, ghosts: () => currentGhosts(), at: pointFor, active: () => active, tab: (v) => { open = true; tab = v; active = null; render(); } };
window.addEventListener('keydown', (e) => { if (e.key === 'Escape') { if (active != null) active = null; else if (selected) selected = null; else open = false; render(); } });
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
// Open with guests already seated at the first two seats, so the room reads at once.
if (!CALM) for (let i = 0; i < 2; i++) addParty(1);
requestAnimationFrame(frame);
