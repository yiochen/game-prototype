// #104, #105 and #106 kitchen rules: the #103 kitchen plus the stations (Wasabi, Roe, Sear
// and Press). No DOM.
//
// New here:
// - A plate's `on` lists tokens: an ingredient and the processes it has had, "salmon" or
//   "salmon.sear". Ingredients are still a set. A process marks everything on the plate at
//   that moment and cannot be undone, so where a Sear or Press stands on the line matters.
// - A station stands on one belt tile, its work tile, and may cover floor beside it (its
//   body). Wasabi and Roe add their ingredient; Sear and Press run their process. It holds
//   a plate for the shared work time, then the plate goes on. A plate it has nothing to do
//   to (it already has it, or it is ruined) goes straight through without stopping.
// - Belt runs into the work tile from any side the body is not on, and one belt leaves. The
//   Press's body takes two sides that meet at a corner, so its belt has to turn.
// - No belt under a body: setting a station down takes up the belt its body covers.
// - Ruined now means: no recipe allows everything on the plate with the processes it has had.
//
// Still true from #103 (../kitchen-103-preview/engine.js), #101 and #100:
// - The Bin ends a line and takes a plate from every side, every tick.
// - Machines cover blocks of floor that may not overlap and stay inside the room: that is
//   the whole spacing rule. The Join takes a plate at each end and hands on one.
// - Belt stays where it was drawn. Setting a machine down on belt keeps every link that
//   suits it and cuts the rest.
// The Godot port follows this file; tests: tests/kitchen-104.test.js.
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
    plates: {},         // tile -> { id, on: [ingredients], from: tile or connector side, born: tick }
    machines: {},       // middle tile -> { id, axis: 'h' | 'v' ('o' for a Bin, which has no way round), work: null | { left, a, b, on } }
    nextPlate: 1,
    served: 0, cleared: 0, binned: 0, ruined: 0, earned: 0,
    events: [],         // this tick's sales, clears, drops: { kind, tile, on, connector }
  };
}
export const connectorAt = (state, tile, side) => state.connectors.find((c) => { const m = mouthOf(c); return m.tile === tile && m.side === side; });
const belt = (state, k) => state.belts[k] || null;
const ensure = (state, k) => (state.belts[k] ||= { ins: [], outs: [], turn: 0, take: 0 });
const order = (sides) => SIDES.filter((s) => sides.includes(s));
// A connector link counts as a link: an inlet's mouth has it as an in, an outlet's as an out.
export const linksOf = (b) => (b ? [...b.ins, ...b.outs] : []);

// ---------------------------------------------------------------- plates
// A token is an ingredient and what has been done to it: "salmon", "salmon.sear".
export const itemOf = (tok) => tok.split('.')[0];
export const procsOf = (tok) => tok.split('.').slice(1);
const token = (item, procs) => [item, ...[...new Set(procs)].sort()].join('.');
export const nameOf = (tok) => { const p = procsOf(tok).map((x) => B.processes[x].name), n = B.ingredients[itemOf(tok)].name; return p.length ? `${p.join(', ')} ${n.toLowerCase()}` : n; };
// Everything on both plates; an ingredient on both keeps every process either has had.
export function plateOn(...toks) {
  const has = {};
  for (const t of toks.flat()) has[itemOf(t)] = [...(has[itemOf(t)] || []), ...procsOf(t)];
  return Object.keys(has).sort((a, b) => B.ingredients[a].z - B.ingredients[b].z).map((i) => token(i, has[i]));
}
export const recipeOf = (on) => Object.keys(B.recipes).find((r) => { const has = B.recipes[r].has; return has.length === on.length && has.every((t) => on.includes(t)); }) || null;
// Still on its way to a recipe: everything on it is wanted, and nothing has had a process too many.
const viable = (on, r) => on.every((t) => { const want = r.has.find((w) => itemOf(w) === itemOf(t)); return want && procsOf(t).every((p) => procsOf(want).includes(p)); });
export const ruined = (on) => !Object.values(B.recipes).some((r) => viable(on, r));
export const valueOf = (on) => { const r = recipeOf(on); return r ? B.recipes[r].value : on.length === 1 && !ruined(on) ? B.ingredients[itemOf(on[0])].value : 0; };
// What a station makes of a plate; the same list back when it has nothing to do to it.
export function after(id, on) {
  const spec = B.machines[id];
  if (ruined(on)) return on;
  if (spec.adds) return on.some((t) => itemOf(t) === spec.adds) ? on : plateOn(on, spec.adds);
  if (spec.applies && on.some((t) => !procsOf(t).includes(spec.applies))) return on.map((t) => token(itemOf(t), [...procsOf(t), spec.applies]));
  return on;
}

// ---------------------------------------------------------------- machines
// `axis` is the way a machine stands. Join: 'h' or 'v'. 'o': one tile, no way round. A
// station with a body names the sides its body is on: 'E' (two tiles), 'ES' (the Press: both
// sides and the tile between them).
export const ENDS = { h: ['W', 'E'], v: ['N', 'S'] };      // a Join's ends, from its middle
export const endsOf = (axis) => ENDS[axis] || [];
const WAYS = { h: ['N', 'S'], v: ['W', 'E'] };             // the sides a Join's belt may leave by
const AXES = { 1: ['o'], 2: ['E', 'S', 'W', 'N'], 3: ['h', 'v'], 4: ['ES', 'SW', 'WN', 'NE'] };
export const axesOf = (id) => AXES[B.machines[id].size];
const bodySides = (axis) => (/^[NESW]+$/.test(axis) ? [...axis] : []);
export const bodyOf = (mid, axis) => { const s = bodySides(axis); return s.length === 2 ? [step(mid, s[0]), step(mid, s[1]), step(step(mid, s[0]), s[1])] : s.map((x) => step(mid, x)); };
// Sides belt may use at a machine's own tile.
export const freeSides = (axis) => SIDES.filter((s) => !bodySides(axis).includes(s));
export const blockOf = (mid, axis) => [mid, ...endsOf(axis).map((s) => step(mid, s)), ...bodyOf(mid, axis)];
export function machineAt(state, k) {
  for (const [mid, m] of Object.entries(state.machines)) if (blockOf(mid, m.axis).includes(k)) return mid;
  return null;
}
const isBody = (state, k) => { const m = machineAt(state, k); return m != null && bodyOf(m, state.machines[m].axis).includes(k); };
export const isEnd = (state, k) => { const m = machineAt(state, k); return m != null && m !== k && !isBody(state, k); };   // a Join's end
export const isBin = (state, k) => state.machines[k]?.id === 'bin';
export const isMiddle = (state, k) => state.machines[k]?.id === 'join';
export const isStation = (state, k) => !!state.machines[k] && !isBin(state, k) && !isMiddle(state, k);
// Whether belt may run into tile k through its side s. A station keeps one free side for the way out.
function takes(state, k, s) {
  if (isBody(state, k) || isMiddle(state, k)) return false;
  if (!isStation(state, k)) return true;
  const b = belt(state, k), free = freeSides(state.machines[k].axis);
  return free.includes(s) && (b.ins.includes(s) || b.outs.length > 0 || b.ins.length < free.length - 1);
}
const refusal = (state, k) => (isMiddle(state, k) ? 'Belt runs into a Join at its ends.' : isBody(state, k) ? `The ${B.machines[state.machines[machineAt(state, k)].id].name} is in the way.` : `Leave the ${B.machines[state.machines[k].id].name} a side for its belt to go on.`);
// The footprint rule: on the floor, and on no other machine's block.
export function fits(state, mid, axis, self = null) {
  return blockOf(mid, axis).every((k) => { const [x, y] = xy(k), m = machineAt(state, k); return inside(x, y) && (m == null || m === self); });
}
function unlink(state, k, s) {
  const b = belt(state, k), n = belt(state, step(k, s));
  b.ins = b.ins.filter((x) => x !== s); b.outs = b.outs.filter((x) => x !== s);
  if (n) { n.ins = n.ins.filter((x) => x !== OPP[s]); n.outs = n.outs.filter((x) => x !== OPP[s]); }
}
// Stand a machine on its block: links that suit it stay, the rest are cut.
function settle(state, mid, m) {
  for (const k of bodyOf(mid, m.axis)) {                            // no belt under a body
    for (const s of linksOf(belt(state, k))) unlink(state, k, s);
    delete state.belts[k]; delete state.plates[k];
  }
  for (const s of endsOf(m.axis)) {
    const k = step(mid, s), b = ensure(state, k);
    if (linksOf(b).includes(OPP[s])) unlink(state, k, OPP[s]);      // the side its own middle is on
    for (const o of [...b.outs]) unlink(state, k, o);               // ends only take plates
  }
  const b = ensure(state, mid);
  if (m.id === 'bin') for (const s of [...b.outs]) unlink(state, mid, s);   // a Bin only takes plates
  else {
    // A Join's middle only hands plates on; a station takes them from any side its body is not on.
    for (const s of linksOf(b)) if (m.id === 'join' ? b.ins.includes(s) : !freeSides(m.axis).includes(s)) unlink(state, mid, s);
    for (const s of b.outs.slice(1)) unlink(state, mid, s);         // one way out
  }
  b.turn = 0;
  if (m.id === 'bin') delete state.plates[mid];                    // a plate under it is thrown away
  state.machines[mid] = m.id === 'join' ? m : { ...m, work: null };
}
// Take a machine off its block. Belt linked to anything stays; its own bare floor clears.
function lift(state, mid) {
  const m = state.machines[mid];
  delete state.machines[mid];
  for (const k of blockOf(mid, m.axis)) if (belt(state, k) && !linksOf(belt(state, k)).length) { delete state.belts[k]; delete state.plates[k]; }
  return m;
}
// The way round that suits the belt already there best, among those that fit: it keeps the
// most links, then covers the least belt, then is the way it was asked for.
export function bestAxis(state, id, mid, prefer = null, self = null) {
  const score = (axis) => {
    const b = belt(state, mid);
    if (axis === 'o') return 0;
    if (ENDS[axis]) return (b?.outs.some((s) => WAYS[axis].includes(s)) ? 1 : 0) + ENDS[axis].filter((s) => belt(state, step(mid, s))?.ins.some((i) => i !== OPP[s])).length;
    return linksOf(b).filter((s) => freeSides(axis).includes(s)).length * 10 - bodyOf(mid, axis).filter((k) => belt(state, k)).length;
  };
  const axes = axesOf(id), can = [...axes].sort((a, b) => (b === prefer) - (a === prefer)).filter((a) => fits(state, mid, a, self));
  return can.sort((a, b) => score(b) - score(a))[0] || null;
}
export function placeMachine(state, id, mid, axis = null) {
  const spec = B.machines[id];
  if (!spec) return fail('Unknown machine.');
  axis ||= bestAxis(state, id, mid);
  if (!axis || !fits(state, mid, axis)) return fail('It needs clear floor.');
  if (state.cash < spec.price) return fail('Not enough cash.');
  state.cash -= spec.price;
  settle(state, mid, { id, axis, work: null });
  return { ok: true, mid, axis };
}
export function moveMachine(state, from, to, axis = state.machines[from]?.axis) {
  if (!state.machines[from]) return fail('No machine here.');
  if (!fits(state, to, axis, from)) return fail('It needs clear floor.');
  if (to === from && axis === state.machines[from].axis) return { ok: true, mid: to, axis };
  const m = lift(state, from);
  settle(state, to, { ...m, axis });
  return { ok: true, mid: to, axis };
}
// Turn on the spot, to the next way round that fits. A Join against a wall steps along by a
// tile so it fits; a station stays on its work tile.
export function turnMachine(state, mid) {
  const m = state.machines[mid];
  if (!m) return fail('No machine here.');
  if (m.axis === 'o') return fail('It is the same from every side.');
  const axes = axesOf(m.id), at = axes.indexOf(m.axis);
  for (let i = 1; i < axes.length; i++) {
    const axis = axes[(at + i) % axes.length], to = [mid, ...endsOf(axis).map((s) => step(mid, s))].find((k) => fits(state, k, axis, mid));
    if (to) return moveMachine(state, mid, to, axis);
  }
  return fail('No room to turn here.');
}
export function sellMachine(state, mid) {
  const m = state.machines[mid];
  if (!m) return fail('No machine here.');
  lift(state, mid);
  state.cash += B.machines[m.id].price;
  return { ok: true, refund: B.machines[m.id].price };
}
// What the Join is waiting for: the sides of its ends with no plate yet.
export const waitingFor = (state, mid) => endsOf(state.machines[mid].axis).filter((s) => !state.plates[step(mid, s)]);

// ---------------------------------------------------------------- drawing
// Heads: an inlet, or a tile of belt already laid.
export function canStartAt(state, from) {
  if (typeof from === 'object') return from.kind === 'in' ? { ok: true } : fail('Outlets only take plates. Start at an inlet or on belt you have laid.');
  return belt(state, from) ? { ok: true } : fail('Start at an inlet or on belt you have laid.');
}
const canLeave = (state, mid, s) => { const { axis } = state.machines[mid]; return (WAYS[axis] || freeSides(axis)).includes(s) && !belt(state, mid).outs.length; };
const oneOut = (state, k) => isMiddle(state, k) || isStation(state, k);
const noWay = (state, k) => (isMiddle(state, k) ? 'One belt leaves a Join, from its middle.' : `One belt leaves the ${B.machines[state.machines[k].id].name}, from an open side.`);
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
    if (!takes(state, m.tile, m.side)) return fail(refusal(state, m.tile));
    if (!b && state.cash < B.beltPrice) return fail('Not enough cash.');
    const laid = !b;
    if (laid) state.cash -= B.beltPrice;
    const t = ensure(state, m.tile); t.ins = order([...t.ins, m.side]);
    return { ok: true, laid };
  }
  const a = belt(state, from);
  if (!a) return fail('Start at an inlet or on belt you have laid.');
  if (isEnd(state, from)) return fail('Plates leave a Join from its middle.');
  if (isBin(state, from)) return fail('Nothing comes out of a Bin.');
  // Into a connector: only an outlet, and only from its mouth.
  if (typeof to === 'object') {
    const m = mouthOf(to);
    if (m.tile !== from) return fail('Not next to that connector.');
    if (to.kind !== 'out') return fail('Inlets only send plates.');
    if (a.outs.includes(m.side)) return { ok: true, laid: false };
    if (oneOut(state, from) && !canLeave(state, from, m.side)) return fail(noWay(state, from));
    a.outs = order([...a.outs, m.side]);
    return { ok: true, laid: false };
  }
  const s = sideTo(from, to);
  if (!s) return fail('Belt goes one tile at a time.');
  const [tx, ty] = xy(to);
  if (!inside(tx, ty)) return fail('Belt stays on the kitchen floor.');
  if (a.outs.includes(s)) return { ok: true, laid: false };
  if (a.ins.includes(s)) return fail('The belt already runs the other way here.');
  if (oneOut(state, from) && !canLeave(state, from, s)) return fail(noWay(state, from));
  if (!takes(state, to, OPP[s])) return fail(refusal(state, to));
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
  if (machineAt(state, k)) return fail('A machine stands here.');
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
    if (!takes(state, m.tile, m.side)) return [];
    return [{ to: m.tile, side: m.side, kind: b ? 'joint' : 'build' }];
  }
  const b = belt(state, head);
  if (!b || isEnd(state, head) || isBin(state, head)) return [];
  const out = [];
  for (const s of SIDES) {
    if (oneOut(state, head) && !canLeave(state, head, s)) continue;
    if (b.ins.includes(s) || b.outs.includes(s)) continue;
    if (toWall(head, s)) {
      const c = connectorAt(state, head, s);
      if (c && c.kind === 'out') out.push({ to: c, side: s, kind: 'outlet' });
      continue;
    }
    const n = step(head, s);
    if (!takes(state, n, OPP[s])) continue;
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
export const looseEnds = (state) => Object.keys(state.belts).filter((k) => !isEnd(state, k) && !isBin(state, k) && exitsOf(state, k).length === 0);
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

// ---------------------------------------------------------------- connectors in play
export function setInlet(state, id, item) {
  const c = state.connectors[id];
  if (!c || c.kind !== 'in') return fail('Not an inlet.');
  if (item != null && (!B.ingredients[item] || B.ingredients[item].addOn)) return fail('Unknown ingredient.');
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
  const waiting = new Set(Object.keys(plates).filter((k) => !isEnd(state, k) && !(isStation(state, k) && state.machines[k].work)));   // a Join's ends and a station at work hold their plates
  const candidates = (k) => {
    const b = state.belts[k], ex = exitsOf(state, k);
    if (!ex.length) return [];
    const outs = b.outs, start = b.turn % outs.length;
    const ordered = [...outs.slice(start), ...outs.slice(0, start)];
    return ordered.map((s) => ex.find((e) => e.side === s)).filter(Boolean);
  };
  const free = (e, k, vacatingOk) => {
    if (e.outlet || isBin(state, e.tile)) return true;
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
        if (e.outlet || isBin(state, e.tile)) { moving.set(k, e); waiting.delete(k); changed = true; continue; }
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
    if (isBin(state, e.tile)) { bin(state, e.tile, p, k); continue; }
    const t = state.belts[e.tile];
    if (t.ins.length > 1) t.take = (t.ins.indexOf(OPP[e.side]) + 1) % t.ins.length;
    next[e.tile] = { ...p, from: k };
  }
  state.plates = next;
  // Stations: finish the plate in hand. It moves on from the next tick.
  for (const [k, m] of Object.entries(state.machines)) {
    if (!isStation(state, k) || !m.work || --m.work.left > 0) continue;
    const on = m.work.on;
    if (state.plates[k]) state.plates[k].on = on;
    m.work = null;
    state.events.push({ kind: 'worked', tile: k, by: m.id, on, ruined: ruined(on) });
    if (ruined(on)) state.ruined++;
  }
  // Joins: finish the plate in hand, then start on the next pair once the middle is clear.
  for (const [mid, m] of Object.entries(state.machines)) {
    if (m.id !== 'join') continue;
    if (m.work && --m.work.left <= 0) {
      const on = m.work.on;
      state.plates[mid] = { id: state.nextPlate++, on, from: mid, born: state.tick, made: state.tick };
      state.events.push({ kind: 'merged', tile: mid, on, ruined: ruined(on) });
      if (ruined(on)) state.ruined++;
      m.work = null;
    } else if (!m.work && !state.plates[mid]) {
      const [a, b] = endsOf(m.axis).map((s) => step(mid, s)), pa = state.plates[a], pb = state.plates[b];
      if (!pa || !pb) continue;
      m.work = { left: B.workTicks, a: pa.on, b: pb.on, on: plateOn(pa.on, pb.on), began: state.tick };
      delete state.plates[a]; delete state.plates[b];
    }
  }
  // Inlets: one plate every `feed` ticks onto a free mouth that the belt starts from.
  for (const c of state.connectors) {
    if (c.kind !== 'in' || !c.item) continue;
    c.feed = Math.max(0, c.feed - 1);
    const m = mouthOf(c), b = state.belts[m.tile];
    if (c.feed > 0 || !b || !b.ins.includes(m.side) || state.plates[m.tile]) continue;
    const p = { id: state.nextPlate++, on: [c.item], from: `wall:${m.side}`, born: state.tick };
    if (isBin(state, m.tile)) bin(state, m.tile, p, p.from); else state.plates[m.tile] = p;
    c.feed = B.feedTicks;
  }
  // Stations: take hold of the plate that is there, if there is something to do to it.
  for (const [k, m] of Object.entries(state.machines)) {
    const p = state.plates[k];
    if (!isStation(state, k) || m.work || !p) continue;
    const on = after(m.id, p.on);
    if (on !== p.on) m.work = { left: B.workTicks, was: p.on, on, began: state.tick };
  }
  return state.events;
}
function bin(state, tile, plate, from) {
  state.binned++;
  state.events.push({ kind: 'binned', tile, from, on: plate.on });
}
function arrive(state, outlet, plate, from) {
  const on = plate.on;
  if (outlet.mode === 'serve') {
    const value = valueOf(on);
    state.served++; state.earned += value; state.cash += value;
    state.events.push({ kind: 'served', connector: outlet.id, tile: from, on, value });
  } else {
    state.cleared++;
    state.events.push({ kind: 'cleared', connector: outlet.id, tile: from, on });
  }
}
