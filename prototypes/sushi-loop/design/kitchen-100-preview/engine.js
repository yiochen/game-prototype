// #100 kitchen rules: a 7×7 room, wall connectors and the belt drawn between them. No DOM.
//
// - Connectors sit in the walls. An inlet sends plates into the floor tile in front of
//   it (its mouth); an outlet takes plates from its mouth. They come from the plot.
// - Belt is a set of links between neighbouring tiles. A link runs one way: the way it
//   was drawn. Belt is drawn only on from a head: an inlet, or belt already laid.
// - Each tick every plate moves one tile, one plate per tile. A tile with more than one
//   way out (a junction) takes turns between them and prefers a free tile over a
//   taken one. Nothing looks at a plate to decide where it goes.
// - A tile with no way out is a loose end: plates stack up against it.
// - Tapping a closed loop reverses it. Erasing refunds in full.
// The Godot port follows this file; tests: tests/kitchen-100.test.js.
import { BALANCE as B } from './balance.js';

export const N = 7;
export const SIDES = ['N', 'E', 'S', 'W'];
export const VEC = { N: [0, -1], E: [1, 0], S: [0, 1], W: [-1, 0] };   // screen axes: y grows south
export const OPP = { N: 'S', E: 'W', S: 'N', W: 'E' };
export const key = (x, y) => `${x},${y}`;
export const xy = (k) => k.split(',').map(Number);
export const inside = (x, y) => x >= 0 && y >= 0 && x < N && y < N;
export const step = (k, s) => { const [x, y] = xy(k); return key(x + VEC[s][0], y + VEC[s][1]); };
export const sideTo = (a, b) => SIDES.find((s) => step(a, s) === b);
const fail = (why) => ({ ok: false, why });

// ---------------------------------------------------------------- connectors
// A connector is `${wall}${at}${kind}`: "W2in" is an inlet in the west wall beside row 2,
// "N4out" an outlet in the north wall above column 4.
export function parseConnectors(text) {
  const out = [];
  for (const part of String(text).split(',').map((s) => s.trim()).filter(Boolean)) {
    const m = /^([NESW])(\d)(in|out)$/i.exec(part);
    if (!m) throw new Error(`Bad connector "${part}"`);
    out.push({ wall: m[1].toUpperCase(), at: +m[2], kind: m[3].toLowerCase() });
  }
  return out;
}
export const formatConnectors = (cs) => cs.map((c) => `${c.wall}${c.at}${c.kind}`).join(',');
// The floor tile a connector opens onto, and the side of that tile it is on.
export function mouthOf(c) {
  const last = N - 1;
  const k = c.wall === 'W' ? key(0, c.at) : c.wall === 'E' ? key(last, c.at) : c.wall === 'N' ? key(c.at, 0) : key(c.at, last);
  return { tile: k, side: c.wall };
}
// What the plot asks of its connectors: slots on the wall, no two on one mouth tile,
// and no inlet straight across the room from an outlet (so every line has to turn).
export function layoutErrors(cs) {
  const errors = [], mouths = new Set();
  for (const c of cs) {
    if (c.at < 0 || c.at >= N) errors.push(`${c.wall}${c.at}: off the wall.`);
    const m = mouthOf(c).tile;
    if (mouths.has(m)) errors.push(`${c.wall}${c.at}: shares its floor tile with another connector.`);
    mouths.add(m);
  }
  for (const a of cs) for (const b of cs) {
    if (a.kind === 'in' && b.kind === 'out' && a.wall === OPP[b.wall] && a.at === b.at) errors.push(`${a.wall}${a.at}in faces ${b.wall}${b.at}out straight across the room.`);
  }
  if (!cs.some((c) => c.kind === 'in')) errors.push('No inlet.');
  if (!cs.some((c) => c.kind === 'out')) errors.push('No outlet.');
  return errors;
}

// ---------------------------------------------------------------- state
export function createKitchen(connectorText, opts = {}) {
  const cs = typeof connectorText === 'string' ? parseConnectors(connectorText) : connectorText;
  return {
    tick: 0,
    cash: opts.cash ?? B.startCash,
    connectors: cs.map((c, i) => ({ id: i, ...c, item: c.kind === 'in' ? (opts.items?.[i] ?? null) : null, mode: c.kind === 'out' ? 'serve' : null, feed: 0 })),
    belts: {},          // tile -> { ins: [sides], outs: [sides], turn: next out index, take: next in index }
    plates: {},         // tile -> { id, item, from: tile or connector side, born: tick }
    nextPlate: 1,
    served: 0, cleared: 0, earned: 0,
    events: [],         // this tick's sales, clears, drops: { kind, tile, item, connector }
  };
}
export const connectorAt = (state, tile, side) => state.connectors.find((c) => { const m = mouthOf(c); return m.tile === tile && m.side === side; });
const belt = (state, k) => state.belts[k] || null;
const ensure = (state, k) => (state.belts[k] ||= { ins: [], outs: [], turn: 0, take: 0 });
const order = (sides) => SIDES.filter((s) => sides.includes(s));
// A connector link counts as a link: an inlet's mouth has it as an in, an outlet's as an out.
export const linksOf = (b) => (b ? [...b.ins, ...b.outs] : []);

// ---------------------------------------------------------------- drawing
// Heads: an inlet, or a tile of belt already laid.
export function canStartAt(state, from) {
  if (typeof from === 'object') return from.kind === 'in' ? { ok: true } : fail('Outlets only take plates. Start at an inlet or on belt you have laid.');
  return belt(state, from) ? { ok: true } : fail('Start at an inlet or on belt you have laid.');
}
// One step of a stroke: from a head (a tile or an inlet) to a neighbouring tile, or from
// a tile into an outlet. Returns { ok, laid } where laid says a new tile was paid for.
export function draw(state, from, to) {
  // Out of an inlet: onto its mouth tile.
  if (typeof from === 'object') {
    if (from.kind !== 'in') return fail('Outlets only take plates.');
    const m = mouthOf(from);
    if (to !== m.tile) return fail('Belt leaves an inlet straight into the room.');
    const b = belt(state, m.tile);
    if (b && b.ins.includes(m.side)) return { ok: true, laid: false };
    if (b && b.outs.includes(m.side)) return fail('That tile already runs into the wall.');
    if (!b && state.cash < B.beltPrice) return fail('Not enough cash.');
    const laid = !b;
    if (laid) state.cash -= B.beltPrice;
    const t = ensure(state, m.tile); t.ins = order([...t.ins, m.side]);
    return { ok: true, laid };
  }
  const a = belt(state, from);
  if (!a) return fail('Start at an inlet or on belt you have laid.');
  // Into a connector: only an outlet, and only from its mouth.
  if (typeof to === 'object') {
    const m = mouthOf(to);
    if (m.tile !== from) return fail('Not next to that connector.');
    if (to.kind !== 'out') return fail('Inlets only send plates.');
    if (a.outs.includes(m.side)) return { ok: true, laid: false };
    a.outs = order([...a.outs, m.side]);
    return { ok: true, laid: false };
  }
  const s = sideTo(from, to);
  if (!s) return fail('Belt goes one tile at a time.');
  const [tx, ty] = xy(to);
  if (!inside(tx, ty)) return fail('Belt stays on the kitchen floor.');
  if (a.outs.includes(s)) return { ok: true, laid: false };
  if (a.ins.includes(s)) return fail('The belt already runs the other way here.');
  const b = belt(state, to);
  if (!b && state.cash < B.beltPrice) return fail('Not enough cash.');
  const laid = !b;
  if (laid) state.cash -= B.beltPrice;
  a.outs = order([...a.outs, s]);
  const t = ensure(state, to); t.ins = order([...t.ins, OPP[s]]);
  return { ok: true, laid };
}
// Erasing a tile removes its belt and every link to it, drops the plate on it, and
// refunds the tile in full.
export function erase(state, k) {
  const b = belt(state, k);
  if (!b) return fail('No belt here.');
  for (const s of linksOf(b)) {
    const n = belt(state, step(k, s));
    if (!n) continue;
    n.ins = n.ins.filter((x) => x !== OPP[s]); n.outs = n.outs.filter((x) => x !== OPP[s]);
  }
  delete state.belts[k];
  delete state.plates[k];
  state.cash += B.beltPrice;
  return { ok: true, refund: B.beltPrice };
}

// ---------------------------------------------------------------- ghosts
// What the player can lay next from the active head: one ghost per way the belt can go.
// From an inlet: its mouth tile. From a tile: forward, left and right of the way plates
// arrive (every free side for belt nothing feeds). A ghost on floor lays a new tile
// ('build'); on belt it joins the two ('joint'); in an outlet's hatch it connects the
// belt to the outlet ('outlet'). Belt passing an inlet or outlet is not connected to it
// until one of these is tapped.
export function ghostsOf(state, head) {
  if (head == null) return [];
  if (typeof head === 'object') {
    if (head.kind !== 'in') return [];
    const m = mouthOf(head), b = belt(state, m.tile);
    if (b && linksOf(b).includes(m.side)) return [];
    return [{ to: m.tile, side: m.side, kind: b ? 'joint' : 'build' }];
  }
  const b = belt(state, head);
  if (!b) return [];
  const out = [];
  for (const s of SIDES) {
    if (b.ins.includes(s) || b.outs.includes(s)) continue;
    if (toWall(head, s)) {
      const c = connectorAt(state, head, s);
      if (c && c.kind === 'out') out.push({ to: c, side: s, kind: 'outlet' });
      continue;
    }
    const n = step(head, s);
    out.push({ to: n, side: s, kind: belt(state, n) ? 'joint' : 'build' });
  }
  return out;
}
// The head before a tile: the belt or inlet that feeds it, if one does. Removing the
// active tile hands the selection back to it.
export function feederOf(state, k) {
  const b = belt(state, k);
  if (!b || !b.ins.length) return null;
  const s = b.ins[0];
  if (toWall(k, s)) return connectorAt(state, k, s) || null;
  return belt(state, step(k, s)) ? step(k, s) : null;
}

// ---------------------------------------------------------------- reading the belt
// A link to a side counts as a connector link when that side is a wall with a connector.
const toWall = (k, s) => { const [x, y] = xy(step(k, s)); return !inside(x, y); };
// Ways out of a tile: neighbouring belt tiles, or the outlet in the wall beside it.
export function exitsOf(state, k) {
  const b = belt(state, k);
  if (!b) return [];
  return b.outs.map((s) => (toWall(k, s) ? { side: s, outlet: connectorAt(state, k, s) } : { side: s, tile: step(k, s) }))
    .filter((e) => e.tile ? !!belt(state, e.tile) : !!e.outlet);
}
// A loose end: belt with nowhere to go. Plates stack up against it.
export const looseEnds = (state) => Object.keys(state.belts).filter((k) => exitsOf(state, k).length === 0);
export const isJunction = (state, k) => linksOf(belt(state, k)).length >= 3;
// The closed loop through a tile, if the tile is on one: every tile one way in and one
// way out, linking only to each other. Returns the tiles in flow order or null.
export function loopAt(state, k) {
  const tiles = [], seen = new Set();
  let at = k;
  while (!seen.has(at)) {
    const b = belt(state, at);
    if (!b || b.ins.length !== 1 || b.outs.length !== 1 || toWall(at, b.outs[0]) || toWall(at, b.ins[0])) return null;
    seen.add(at); tiles.push(at);
    at = step(at, b.outs[0]);
  }
  return at === k ? tiles : null;
}
export function reverseLoop(state, k) {
  const tiles = loopAt(state, k);
  if (!tiles) return fail('Only a closed loop can be reversed.');
  for (const t of tiles) { const b = state.belts[t]; [b.ins, b.outs] = [b.outs, b.ins]; b.turn = 0; b.take = 0; }
  // Plates keep their tiles; their next step follows the new direction.
  for (const t of tiles) if (state.plates[t]) state.plates[t].from = t;
  return { ok: true, tiles };
}

// ---------------------------------------------------------------- connectors in play
export function setInlet(state, id, item) {
  const c = state.connectors[id];
  if (!c || c.kind !== 'in') return fail('Not an inlet.');
  if (item != null && !B.ingredients[item]) return fail('Unknown ingredient.');
  c.item = item; return { ok: true };
}
export function toggleOutlet(state, id) {
  const c = state.connectors[id];
  if (!c || c.kind !== 'out') return fail('Not an outlet.');
  c.mode = c.mode === 'serve' ? 'clear' : 'serve'; return { ok: true, mode: c.mode };
}

// ---------------------------------------------------------------- one tick
// Every plate wants to move one tile. A plate takes the first of its tile's ways out,
// starting from the tile's turn, that is free. Rounds: first only empty tiles and
// outlets are free, then tiles whose plate is leaving; a tile two plates want takes them
// in turn. Plates left waiting on each other in a ring all move together (a packed loop
// still turns). Then inlets put new plates on their free mouths.
export function tick(state) {
  state.tick++;
  state.events = [];
  const plates = state.plates, moving = new Map(), claimed = new Map();   // tile -> target / target tile -> source
  const waiting = new Set(Object.keys(plates));
  const candidates = (k) => {
    const b = state.belts[k], ex = exitsOf(state, k);
    if (!ex.length) return [];
    const outs = b.outs, start = b.turn % outs.length;
    const ordered = [...outs.slice(start), ...outs.slice(0, start)];
    return ordered.map((s) => ex.find((e) => e.side === s)).filter(Boolean);
  };
  const free = (e, k, vacatingOk) => {
    if (e.outlet) return true;
    if (claimed.has(e.tile)) return false;
    if (!plates[e.tile]) return true;
    return vacatingOk && moving.has(e.tile);
  };
  for (let pass = 0; pass < 2; pass++) {
    let changed = true;
    while (changed) {
      changed = false;
      const asks = new Map();          // target tile -> [{ k, e }]
      for (const k of waiting) {
        const e = candidates(k).find((c) => free(c, k, pass > 0));
        if (!e) continue;
        if (e.outlet) { moving.set(k, e); waiting.delete(k); changed = true; continue; }
        if (!asks.has(e.tile)) asks.set(e.tile, []);
        asks.get(e.tile).push({ k, e });
      }
      for (const [t, list] of asks) {
        // The target takes the asker on its next turn of ways in.
        const b = state.belts[t], ins = b.ins, start = b.take % Math.max(1, ins.length);
        const ranked = [...ins.slice(start), ...ins.slice(0, start)];
        list.sort((p, q) => ranked.indexOf(OPP[p.e.side]) - ranked.indexOf(OPP[q.e.side]));
        const win = list[0];
        moving.set(win.k, win.e); claimed.set(t, win.k); waiting.delete(win.k); changed = true;
      }
    }
  }
  // Rings: a waiting plate whose first way out holds a waiting plate, round and back.
  for (const k of [...waiting]) {
    if (!waiting.has(k)) continue;
    const ring = [], at = new Set();
    let cur = k;
    while (cur && waiting.has(cur) && !at.has(cur)) {
      const e = candidates(cur).find((c) => c.tile && plates[c.tile] && waiting.has(c.tile) && !claimed.has(c.tile));
      if (!e) { cur = null; break; }
      ring.push([cur, e]); at.add(cur); cur = e.tile;
    }
    if (cur && at.has(cur)) {
      const from = ring.findIndex(([t]) => t === cur);
      for (const [t, e] of ring.slice(from)) { moving.set(t, e); claimed.set(e.tile, t); waiting.delete(t); }
    }
  }
  // Apply every move at once.
  const next = {};
  for (const [k, p] of Object.entries(plates)) if (!moving.has(k)) { next[k] = { ...p, from: k }; }
  for (const [k, e] of moving) {
    const b = state.belts[k], p = plates[k];
    if (b.outs.length > 1) b.turn = (b.outs.indexOf(e.side) + 1) % b.outs.length;
    if (e.outlet) { arrive(state, e.outlet, p, k); continue; }
    const t = state.belts[e.tile];
    if (t.ins.length > 1) t.take = (t.ins.indexOf(OPP[e.side]) + 1) % t.ins.length;
    next[e.tile] = { ...p, from: k };
  }
  state.plates = next;
  // Inlets: one plate every `feed` ticks onto a free mouth that the belt starts from.
  for (const c of state.connectors) {
    if (c.kind !== 'in' || !c.item) continue;
    c.feed = Math.max(0, c.feed - 1);
    const m = mouthOf(c), b = state.belts[m.tile];
    if (c.feed > 0 || !b || !b.ins.includes(m.side) || state.plates[m.tile]) continue;
    state.plates[m.tile] = { id: state.nextPlate++, item: c.item, from: `wall:${m.side}`, born: state.tick };
    c.feed = B.feedTicks;
  }
  return state.events;
}
function arrive(state, outlet, plate, from) {
  if (outlet.mode === 'serve') {
    const value = B.ingredients[plate.item].value;
    state.served++; state.earned += value; state.cash += value;
    state.events.push({ kind: 'served', connector: outlet.id, tile: from, item: plate.item, value });
  } else {
    state.cleared++;
    state.events.push({ kind: 'cleared', connector: outlet.id, tile: from, item: plate.item });
  }
}
