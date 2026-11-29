// Rules for the room grid prototype. Tuning is in balance.js; design in docs/room-grid-design.md. No DOM.
// Plots are named "c,r". A plot that has never been opened has no entry in state.plots, but its inlet and
// outlet counts are always known (shape()).
import { BALANCE as B } from './balance.js';

export const key = (c, r) => `${c},${r}`;
export const xy = (k) => k.split(',').map(Number);
export const SHORE = B.rows - 1;
const ok = (extra) => ({ ok: true, ...extra });
const no = (why) => ({ ok: false, why });

function rand(state) { // mulberry32, so a seed always plays out the same
  let t = (state.rng = (state.rng + 0x6d2b79f5) | 0);
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}
const between = (state, [a, b]) => a + rand(state) * (b - a);
const whole = (state, [a, b]) => a + Math.floor(rand(state) * (b - a + 1));

// --- geometry: plots, walkways and the paths along them -----------------------------------------------------
const g = B.gap;
export const plotX = (c) => g + c * (1 + g);
export const plotY = (r) => g + r * (1 + g);
export const laneX = (c) => g / 2 + c * (1 + g);
export const laneY = (r) => g / 2 + r * (1 + g);
export const WORLD = { w: plotX(B.cols), h: plotY(B.rows) };
export const GATE = [0, laneY(B.rows)];
// A guest room's door is the middle of its bottom wall, on the walkway below it.
export const door = (c, r) => [plotX(c) + 0.5, laneY(r + 1)];
// From the gate along the promenade, up the walkway west of the room, and along to its door. Only a picture:
// each room makes its own guests.
export function guestPath(c, r) {
  return [GATE, [laneX(c), laneY(B.rows)], [laneX(c), laneY(r + 1)], door(c, r)];
}
export const pathLength = (p) => p.slice(1).reduce((s, q, i) => s + Math.abs(q[0] - p[i][0]) + Math.abs(q[1] - p[i][1]), 0);
export function along(p, d) { // the point d plots along a path
  for (let i = 1; i < p.length; i++) {
    const [a, b] = [p[i - 1], p[i]], len = Math.abs(b[0] - a[0]) + Math.abs(b[1] - a[1]);
    if (d <= len || i === p.length - 1) { const f = len ? Math.min(1, d / len) : 1; return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]; }
    d -= len;
  }
  return p[p.length - 1];
}
// A pipe runs under the walkways, from one room's bottom wall to the other's.
export function pipePath(from, to, lane = 0) {
  const [kc, kr] = xy(from), [gc, gr] = xy(to), o = (lane - 0.5) * 0.12;
  const side = gc > kc ? laneX(kc + 1) : gc < kc ? laneX(kc) : laneX(kc + 1);
  return [[plotX(kc) + 0.5 + o, laneY(kr + 1)], [side + o * 0.3, laneY(kr + 1)], [side + o * 0.3, laneY(gr + 1)], [plotX(gc) + 0.5 - o, laneY(gr + 1)]];
}
export const distance = (a, b) => { const [p, q] = xy(a), [s, t] = xy(b); return Math.abs(p - s) + Math.abs(q - t); };
export const pipeCost = (a, b) => B.pipe * distance(a, b);

// --- the game -----------------------------------------------------------------------------------------------
export function createGame(seed = 1) {
  const state = {
    v: 2, rng: seed | 0, t: 0, coins: B.start.coins, salvage: 0, nextId: 1, opened: 0,
    plots: {}, walkers: [], served: {}, caught: {}, names: { guest: 0, kitchen: 0 },
    charge: B.dock.recharge, sub: 1,
    stats: { guests: 0, dishes: 0, earned: 0, market: 0, dropped: 0, tips: 0, left: 0 },
    stars: 0, mastery: 0, events: [],
  };
  const [gc, gr] = B.start.guest, [dc, dr] = B.start.dock;
  state.plots[key(gc, gr)] = room(state, 'guest', gc, gr, B.build.guest.price);
  state.plots[key(dc, dr)] = { c: dc, r: dr, st: 'trash', becomes: 'dock', trash: B.start.dockTrash.map((price) => ({ id: state.nextId++, price })) };
  return state;
}

export const shape = (c, r) => { const [i, o] = B.plots[r][c]; return { in: i, out: o }; };
function room(state, kind, c, r, spent = 0) {
  const sh = shape(c, r);
  const p = { c, r, st: 'room', kind, level: 1, spent, earned: 0, name: kind === 'dock' ? 'Dock' : `${B.build[kind].name} ${++state.names[kind]}` };
  if (kind === 'dock') return p;
  // Every outlet sends down at most one pipe; a kitchen's outlet also has the dish its line makes.
  p.outs = Array.from({ length: sh.out }, () => (kind === 'kitchen' ? { to: null, recipe: 'nigiri' } : { to: null }));
  p.paid = []; p.next = 0; p.held = [];
  if (kind === 'guest') Object.assign(p, { seated: [], acc: 0, ask: 'nigiri', askAt: state.t + B.guest.askEvery, notes: [], dropped: 0, dropAt: -1e9 });
  if (kind === 'kitchen') Object.assign(p, { acc: 0, made: 0, plater: 0, energy: 0, rush: 0 });
  return p;
}

export const plot = (state, c, r) => state.plots[key(c, r)] || null;
export const inGrid = (c, r) => c >= 0 && r >= 0 && c < B.cols && r < B.rows;
const near = (c, r) => [[c + 1, r], [c - 1, r], [c, r + 1], [c, r - 1]];
export const rooms = (state, kind) => Object.entries(state.plots).filter(([, p]) => p.st === 'room' && (!kind || p.kind === kind));

// --- variety: kinds of dish being served right now ---------------------------------------------------------------
export const varietyNow = (state) => Object.values(state.served).filter((t) => state.t - t <= B.varietyWindow).length;
export const varietyNeeded = (state) => B.variety[Math.min(state.opened, B.variety.length - 1)];

// --- opening, clearing, building, demolishing ---------------------------------------------------------------------
export const openPrice = (state) => {
  const n = state.opened, list = B.open;
  return n < list.length ? list[n] : Math.round(list[list.length - 1] * 1.4 ** (n - list.length + 1));
};
// A plot may be opened when it borders one already opened, and enough kinds of dish are being served.
export function canOpen(state, c, r) {
  if (!inGrid(c, r)) return no('Off the pier');
  if (plot(state, c, r)) return no('Already open');
  if (!near(c, r).some(([a, b]) => plot(state, a, b))) return no('Open a plot next to the restaurant first');
  const need = varietyNeeded(state);
  if (varietyNow(state) < need) return no(`Needs ${need} kind${need > 1 ? 's' : ''} of dish being served (now ${varietyNow(state)})`);
  if (state.coins < openPrice(state)) return no(`Opening costs ${openPrice(state)}`);
  return ok();
}
export function open(state, c, r) {
  const can = canOpen(state, c, r);
  if (!can.ok) return can;
  const price = openPrice(state), grow = 1 + B.trash.grow * state.opened;
  state.coins -= price; state.opened++;
  const n = whole(state, [B.trash.min, B.trash.max]);
  const trash = Array.from({ length: n }, () => ({ id: state.nextId++, price: Math.round(between(state, B.trash.price) * grow / 5) * 5 }));
  state.plots[key(c, r)] = { c, r, st: 'trash', trash };
  return ok({ price });
}
// Trash is cleared a piece at a time. The last piece reveals the plot: bare floor, or the starting dock.
export function clear(state, c, r) {
  const p = plot(state, c, r);
  if (!p || p.st !== 'trash') return no('Nothing to clear');
  const piece = p.trash[0];
  if (state.coins < piece.price) return no(`Clearing this costs ${piece.price}`);
  state.coins -= piece.price; p.trash.shift();
  if (p.trash.length) return ok({ left: p.trash.length });
  if (p.becomes) { state.plots[key(c, r)] = room(state, p.becomes, c, r); state.events.push({ type: 'reveal', at: key(c, r), kind: p.becomes }); }
  else { p.st = 'empty'; delete p.trash; }
  return ok({ left: 0 });
}
export function canBuild(state, c, r, kind) {
  const p = plot(state, c, r), K = B.build[kind];
  if (!K) return no('Not a room you can build');
  if (!p || p.st !== 'empty') return no('Clear the plot first');
  if (state.coins < K.price) return no(`A ${K.name.toLowerCase()} costs ${K.price}`);
  return ok();
}
export function build(state, c, r, kind) {
  const can = canBuild(state, c, r, kind);
  if (!can.ok) return can;
  state.coins -= B.build[kind].price;
  state.plots[key(c, r)] = room(state, kind, c, r, B.build[kind].price);
  return ok();
}
export const refund = (p) => Math.round(p.spent * B.demolishRefund);
// Demolishing gives back half of what the room cost, leaves bare floor (no trash), and takes out its pipes.
export function demolish(state, c, r) {
  const k = key(c, r), p = state.plots[k];
  if (!p || p.st !== 'room') return no('Nothing to demolish');
  if (p.kind === 'dock') return no('The dock stays: it holds the submarine');
  const coins = refund(p);
  for (const [, q] of rooms(state)) for (const o of q.outs || []) if (o.to === k) o.to = null;
  state.coins += coins;
  state.plots[k] = { c, r, st: 'empty' };
  return ok({ coins });
}

// --- growth -----------------------------------------------------------------------------------------------------
const table = { guest: B.guest.upgrade, kitchen: B.kitchen.upgrade };
export function upgradeCost(p) { return p.kind === 'dock' ? B.dock.upgrade[p.level] ?? null : table[p.kind][p.level] ?? null; }
export function canUpgrade(state, p) {
  const cost = upgradeCost(p);
  if (cost == null) return no('Fully upgraded');
  if (p.kind === 'guest' && state.stars < p.level) return no(`Needs ${p.level}★ reputation: serve more guests`);
  if (p.kind === 'kitchen' && state.mastery < p.level) return no(`Needs mastery ${p.level}: send more dishes`);
  if (p.kind === 'dock') return state.salvage < cost ? no(`Costs ${cost} salvage`) : ok({ cost });
  if (state.coins < cost) return no(`Costs ${cost}`);
  return ok({ cost });
}
export function upgrade(state, c, r) {
  const p = plot(state, c, r);
  if (!p || p.st !== 'room') return no('Nothing to upgrade');
  const can = canUpgrade(state, p);
  if (!can.ok) return can;
  if (p.kind === 'dock') { state.salvage -= can.cost; state.sub = p.level + 1; }
  else { state.coins -= can.cost; p.spent += can.cost; }
  p.level++;
  return ok();
}
export const seats = (p) => B.guest.seats[p.level - 1];
export const arrivals = (p) => B.guest.arrivals[p.level - 1];
export const perMin = (p) => B.kitchen.perMin[p.level - 1] * (p.rush > 0 ? B.rush.mult : 1);

// The Plater sets the colour of every plate the kitchen sends.
export const platerCost = (p) => B.plater.upgrade[p.plater] ?? null;
export function canPlater(state, p) {
  const cost = platerCost(p);
  if (cost == null) return no('Top colour already');
  if (state.mastery < p.plater + 1) return no(`Needs mastery ${p.plater + 1}`);
  if (state.coins < cost) return no(`Costs ${cost}`);
  return ok({ cost });
}
export function plater(state, c, r) {
  const p = plot(state, c, r);
  if (p?.kind !== 'kitchen') return no('Not a kitchen');
  const can = canPlater(state, p);
  if (!can.ok) return can;
  state.coins -= can.cost; p.spent += can.cost; p.plater++;
  return ok();
}
export const plateValue = (dish, tier) => B.recipes[dish].value * B.plater.mult[tier];

// --- recipes: mastery opens the machines, a first catch opens its ingredient ------------------------------------
export function recipeOpen(state, id, p) {
  const R = B.recipes[id];
  if (R.catch && !state.caught[R.catch]) return no(`Dive and catch a ${B.catches[R.catch].name} first`);
  if (!R.catch && state.mastery < R.mastery) return no(`Needs mastery ${R.mastery}`);
  if (p && shape(p.c, p.r).in < R.parts) return no(`Needs ${R.parts} inlets; this kitchen has ${shape(p.c, p.r).in}`);
  return ok();
}
export const recipesOpen = (state) => Object.keys(B.recipes).filter((id) => recipeOpen(state, id).ok);
export function setRecipe(state, c, r, out, id) {
  const p = plot(state, c, r);
  if (p?.kind !== 'kitchen' || !p.outs[out]) return no('Not a kitchen outlet');
  const can = recipeOpen(state, id, p);
  if (!can.ok) return can;
  p.outs[out].recipe = id;
  return ok();
}

// --- pipes: one outlet to one inlet ----------------------------------------------------------------------------
export const inbound = (state, to) => rooms(state).flatMap(([fk, q]) => (q.outs || []).map((o, i) => [fk, i, o]).filter(([, , o]) => o.to === to));
export const freeInlets = (state, to) => { const p = state.plots[to]; return shape(p.c, p.r).in - inbound(state, to).length; };
export function linkCost(state, from, to) {
  if (!to || state.plots[from].paid.includes(to)) return 0;
  return pipeCost(from, to);
}
export function canLink(state, from, out, to) {
  const p = state.plots[from];
  if (!p?.outs?.[out]) return no('No such outlet');
  if (to == null) return ok({ cost: 0 });
  if (to === from) return no('A room can’t pipe to itself');
  const q = state.plots[to];
  if (q?.kind !== 'guest') return no('Pipes run into guest rooms');
  if (p.outs[out].to !== to && freeInlets(state, to) <= 0) return no(`${q.name} has no free inlet`);
  const cost = linkCost(state, from, to);
  if (state.coins < cost) return no(`The pipe costs ${cost}`);
  return ok({ cost });
}
export function link(state, c, r, out, to) {
  const from = key(c, r), can = canLink(state, from, out, to);
  if (!can.ok) return can;
  const p = state.plots[from];
  state.coins -= can.cost;
  if (can.cost) { p.paid.push(to); p.spent += can.cost; }
  p.outs[out].to = to;
  return ok({ cost: can.cost });
}
const linked = (p) => (p.outs || []).filter((o) => o.to);

// --- tips -------------------------------------------------------------------------------------------------------
export const notesValue = (p) => (p.notes || []).reduce((a, b) => a + b, 0);
// The grid tap: every note in the room, at full value.
export function collect(state, c, r) {
  const p = plot(state, c, r);
  if (!p?.notes?.length) return no('No tips to collect');
  const coins = notesValue(p);
  p.notes = []; state.coins += coins; state.stats.earned += coins; state.stats.tips += coins; p.earned += coins;
  return ok({ coins });
}

// --- rush: started from the kitchen's own view ------------------------------------------------------------------
export const rushReady = (p) => p.kind === 'kitchen' && p.energy >= B.rush.energy && p.rush <= 0;
export function rush(state, c, r) {
  const p = plot(state, c, r);
  if (p?.kind !== 'kitchen') return no('Not a kitchen');
  if (p.rush > 0) return no('Already rushing');
  if (p.energy < B.rush.energy) return no('The rush bar isn’t full yet');
  p.energy = 0; p.rush = B.rush.ticks;
  state.events.push({ type: 'rush', at: key(c, r) });
  return ok();
}

// --- the dock: one submarine, one charge --------------------------------------------------------------------------
const dockAt = (state) => rooms(state, 'dock')[0];
export const charged = (state) => state.charge >= B.dock.recharge;
// From the grid: a quick trip for a little salvage. No coins, no new ingredient.
export function tapTrip(state) {
  if (!dockAt(state)) return no('Clear the dock first');
  if (!charged(state)) return no('The submarine is still charging');
  const salvage = B.dock.tap[state.sub - 1];
  state.charge = 0; state.salvage += salvage;
  state.events.push({ type: 'trip', salvage, at: dockAt(state)[0] });
  return ok({ salvage });
}
// Stands in for the dive (the dock's active view): coins, full salvage, and a creature, new ones first.
export function dive(state) {
  const d = dockAt(state);
  if (!d) return no('Clear the dock first');
  if (!charged(state)) return no('The submarine is still charging');
  state.charge = 0;
  const ids = Object.keys(B.catches), fresh = ids.filter((id) => !state.caught[id]);
  const pool = fresh.length ? fresh : ids, id = pool[Math.floor(rand(state) * pool.length)];
  const first = !state.caught[id];
  state.caught[id] = (state.caught[id] || 0) + 1;
  const coins = B.dock.dive.coins[state.sub - 1], salvage = B.dock.dive.salvage[state.sub - 1];
  state.coins += coins; state.salvage += salvage; state.stats.earned += coins;
  state.events.push({ type: 'catch', id, first, coins, salvage, at: d[0] });
  return ok({ id, first, coins, salvage });
}

// --- reward tracks ---------------------------------------------------------------------------------------------
function levelUp(state) {
  for (const [track, n] of [['stars', state.stats.guests], ['mastery', state.stats.dishes]]) {
    const T = B[track];
    while (state[track] + 1 < T.at.length && n >= T.at[state[track] + 1]) {
      state[track]++;
      const coins = T.reward[state[track]];
      state.coins += coins;
      state.events.push({ type: track, level: state[track], coins });
    }
  }
}
export const progress = (state, track) => {
  const T = B[track], n = track === 'stars' ? state.stats.guests : state.stats.dishes, lv = state[track];
  if (lv + 1 >= T.at.length) return { lv, n, next: null, f: 1 };
  return { lv, n, next: T.at[lv + 1], f: (n - T.at[lv]) / (T.at[lv + 1] - T.at[lv]) };
};

// --- one tick -------------------------------------------------------------------------------------------------
function pay(state, p, coins) { state.coins += coins; state.stats.earned += coins; p.earned += coins; }

// A plate arrives at a guest room. If its belt is full, it goes on out of the room's own outlet if that has a
// pipe; otherwise it is dropped, and the room shows it.
function deliver(state, plate, to, hops = 0) {
  const p = state.plots[to];
  if (p.held.length < B.guest.hold) { p.held.push(plate); return; }
  const outs = linked(p);
  if (outs.length && hops < 6) {
    const o = outs[p.next++ % outs.length];
    state.events.push({ type: 'pipe', from: to, to: o.to });
    deliver(state, plate, o.to, hops + 1);
    return;
  }
  p.dropped++; p.dropAt = state.t; state.stats.dropped++;
  state.events.push({ type: 'drop', at: to });
}

function runKitchen(state, k, kk) {
  if (k.rush > 0) k.rush--;
  const outs = linked(k);
  if (!outs.length) { k.acc = 0; return; } // nowhere to send: the line stands idle
  k.acc += perMin(k) / 60;
  while (k.acc >= 1) {
    k.acc -= 1;
    const o = outs[k.next++ % outs.length];
    deliver(state, { dish: o.recipe, tier: k.plater }, o.to);
    state.events.push({ type: 'pipe', from: kk, to: o.to, dish: o.recipe });
    k.made++; state.stats.dishes++;
    if (k.rush <= 0) k.energy = Math.min(B.rush.energy, k.energy + 1);
  }
}

function runGuests(state, p, pk) {
  if (state.t >= p.askAt) {
    const open = recipesOpen(state);
    p.ask = open[Math.floor(rand(state) * open.length)]; p.askAt = state.t + B.guest.askEvery;
  }
  p.acc += arrivals(p) / 60;
  while (p.acc >= 1) {
    p.acc -= 1;
    const path = guestPath(p.c, p.r);
    state.walkers.push({ id: state.nextId++, to: pk, d: 0, len: pathLength(path), hue: Math.floor(rand(state) * 360) });
  }
  const market = !inbound(state, pk).length;
  for (const s of p.seated) {
    if (--s.wait > 0) continue;
    let coins, dish;
    if (p.held.length) {
      const plate = p.held.shift(); dish = plate.dish;
      coins = plateValue(dish, plate.tier) * (dish === p.ask ? B.guest.askBonus : 1);
      state.served[dish] = state.t;
    } else if (market) {
      dish = 'market'; coins = B.market.value - B.market.cost; state.stats.market++;
    } else { // piped in, but nothing on the belt: wait a little, then give up
      s.wait = 1;
      if (++s.hungry > B.guest.patience) s.left = 0;
      continue;
    }
    coins = Math.round(coins);
    pay(state, p, coins); s.bill += coins;
    state.events.push({ type: 'eat', at: pk, coins, dish });
    s.left--; s.wait = B.guest.eat; s.hungry = 0;
  }
  const leaving = p.seated.filter((s) => s.left <= 0);
  if (!leaving.length) return;
  p.seated = p.seated.filter((s) => s.left > 0);
  for (const s of leaving) {
    if (!s.bill) { state.stats.left++; continue; }
    state.stats.guests++;
    // A guest who ate may leave a note on the floor, if the room has space for another.
    if (rand(state) < B.tips.chance && p.notes.length < B.tips.cap) p.notes.push(Math.max(1, Math.round(s.bill * B.tips.share)));
  }
}

export function tick(state) {
  state.t++;
  for (const [kk, k] of rooms(state, 'kitchen')) runKitchen(state, k, kk);
  for (const [pk, p] of rooms(state, 'guest')) runGuests(state, p, pk);
  // Guests walking the pier. One who reaches a full room turns round and goes home.
  for (const w of state.walkers) {
    w.d += B.walk;
    if (w.d < w.len) continue;
    const p = state.plots[w.to];
    if (p?.kind === 'guest' && p.seated.length < seats(p)) {
      p.seated.push({ id: w.id, left: whole(state, B.guest.appetite), wait: B.guest.eat, hue: w.hue, bill: 0, hungry: 0 });
    } else { state.stats.left++; state.events.push({ type: 'full', at: w.to }); }
    w.gone = true;
  }
  state.walkers = state.walkers.filter((w) => !w.gone);
  if (dockAt(state) && state.charge < B.dock.recharge) state.charge++;
  levelUp(state);
}

// Is the room dropping plates right now?
export const dropping = (state, p) => p.kind === 'guest' && state.t - p.dropAt <= 10;

// What to do next, for the line under the HUD.
export function hint(state) {
  const dock = Object.values(state.plots).find((p) => p.becomes === 'dock' || p.kind === 'dock');
  if (dock?.st === 'trash') return { text: 'Clear the trash off the dock to reach the sea', at: key(dock.c, dock.r) };
  if (!Object.keys(state.caught).length) return { text: charged(state) ? 'Dive from the dock: only a dive brings back new ingredients' : 'The submarine is charging for its first dive', at: dock && key(dock.c, dock.r) };
  if (!rooms(state, 'kitchen').length) {
    const empty = Object.values(state.plots).find((p) => p.st === 'empty');
    if (empty) return { text: 'Build a kitchen on the cleared plot: no new plot opens without dishes the market can’t make', at: key(empty.c, empty.r) };
    if (Object.values(state.plots).some((p) => p.st === 'trash')) return { text: 'Clear the new plot to build on it' };
    return { text: 'Open a plot beside the restaurant for your first kitchen' };
  }
  const idle = rooms(state, 'kitchen').find(([, k]) => !linked(k).length);
  if (idle) return { text: `${idle[1].name} has nowhere to send dishes: pipe an outlet to a guest room`, at: idle[0] };
  const drop = rooms(state, 'guest').find(([, p]) => dropping(state, p));
  if (drop) return { text: `${drop[1].name} is dropping plates: give it more seats, or pipe its outlet on`, at: drop[0] };
  const ready = rooms(state, 'kitchen').find(([, k]) => rushReady(k));
  if (ready) return { text: `Rush ready in ${ready[1].name}`, at: ready[0] };
  const need = varietyNeeded(state);
  if (varietyNow(state) < need) return { text: `Serve ${need} kinds of dish to open the next plot (now ${varietyNow(state)})` };
  return { text: 'Grow the way you like: more guest rooms raise reputation, more kitchens raise mastery' };
}
