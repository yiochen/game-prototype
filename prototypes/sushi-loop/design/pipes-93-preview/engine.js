// #93 pipes between rooms: the rules, with rooms in outline (a belt that holds a few plates, seats that eat).
// - An outlet sends to one inlet of a guest room; each inlet takes one pipe.
// - A pipe is paid for once per pair of rooms. Going back to a paid one is free.
// - Nothing backs up: a plate the far room has no space for is dropped there.
// - A dish counts towards mastery once, as it leaves a kitchen's piped outlet, dropped later or not.
// - An outlet with no pipe clears its plates for nothing. A ruined plate never enters a pipe.
// - A guest room with no pipe in eats market plates.
import { BALANCE as B } from './balance.js';

export const key = (c, r) => `${c},${r}`;
export const cr = (k) => k.split(',').map(Number);
export const shape = (k) => { const [c, r] = cr(k), [i, o] = B.shapes[r][c]; return { in: i, out: o }; };
export const distance = (a, b) => { const [ac, ar] = cr(a), [bc, br] = cr(b); return Math.abs(ac - bc) + Math.abs(ar - br); };

// rooms: { key: { kind: 'guest', seats } | { kind: 'kitchen', lines: [{ dish, perMin }] } }
// pipes: [[from, outlet, to]]; paid: extra [from, to] pairs already bought
export function create({ cash = 0, rooms, pipes = [], paid = [] }) {
  const s = { t: 0, cash, mastery: 0, sent: 0, dropped: 0, cleared: 0, eaten: 0, nextId: 1, rooms: {}, riding: [], events: [] };
  for (const [k, r] of Object.entries(rooms)) {
    const outs = Array.from({ length: shape(k).out }, () => ({ to: null, inlet: null }));
    s.rooms[k] = { kind: r.kind, outs, paid: [] };
    if (r.kind === 'guest') Object.assign(s.rooms[k], { belt: [], seats: Array.from({ length: r.seats }, (_, i) => i * 1.3), market: 0, outAt: 0, drops: 0, dropAt: null, dropFrom: null, sales: [] });
    else s.rooms[k].lines = outs.map((_, i) => ({ dish: r.lines[i].dish, perMin: r.lines[i].perMin, acc: 0.5 }));
  }
  for (const [from, to] of paid) s.rooms[from].paid.push(to);
  for (const [from, outlet, to] of pipes) attach(s, from, outlet, to);
  return s;
}

export const inbound = (s, to) => Object.entries(s.rooms).flatMap(([from, r]) => r.outs.flatMap((o, outlet) => o.to === to ? [{ from, outlet, inlet: o.inlet }] : [])).sort((a, b) => a.inlet - b.inlet);
export const freeInlets = (s, to) => shape(to).in - inbound(s, to).length;
export const pipePrice = (a, b) => B.pipePerPlot * distance(a, b);
export const linkCost = (s, from, to) => s.rooms[from].paid.includes(to) ? 0 : pipePrice(from, to);
export const dropping = (s, k) => { const r = s.rooms[k]; return r?.kind === 'guest' && r.dropAt != null && s.t - r.dropAt < B.dropSignal; };

const no = (reason, more) => ({ ok: false, reason, ...more });
// What link mode shows on a plot, and what a tap there does.
export function canLink(s, from, outlet, to) {
  const out = s.rooms[from]?.outs[outlet];
  if (!out) return no('no_outlet');
  if (to === from) return no('self');
  if (s.rooms[to]?.kind !== 'guest') return no('not_guest_room');
  if (out.to === to) return no('current');
  if (freeInlets(s, to) <= 0) return no('full');
  const cost = linkCost(s, from, to);
  return s.cash < cost ? no('cash', { cost }) : { ok: true, cost };
}
function attach(s, from, outlet, to) {
  const used = inbound(s, to).map((p) => p.inlet), out = s.rooms[from].outs[outlet];
  detach(s, from, outlet);
  out.to = to;
  out.inlet = Array.from({ length: shape(to).in }, (_, i) => i).find((i) => !used.includes(i));
  if (!s.rooms[from].paid.includes(to)) s.rooms[from].paid.push(to);
}
// Plates still in a pipe that is taken out are lost with it.
function detach(s, from, outlet) {
  s.riding = s.riding.filter((p) => p.from !== from || p.outlet !== outlet);
  Object.assign(s.rooms[from].outs[outlet], { to: null, inlet: null });
}
export function link(s, from, outlet, to) {
  const can = canLink(s, from, outlet, to);
  if (!can.ok) return can;
  s.cash -= can.cost;
  attach(s, from, outlet, to);
  return can;
}
export function unlink(s, from, outlet) { detach(s, from, outlet); return { ok: true }; }

function leave(s, from, outlet, dish) {
  const room = s.rooms[from], out = room.outs[outlet];
  if (!out.to || dish === 'ruined') { s.cleared++; return; }
  if (room.kind === 'kitchen') { s.mastery++; s.sent++; if (s.mastery === 1) s.events.push({ type: 'first_dish', at: from }); }
  s.riding.push({ id: s.nextId++, dish, from, outlet, to: out.to, inlet: out.inlet, left: s.t, due: s.t + B.ride.start + B.ride.perPlot * distance(from, out.to) });
}
export function step(s, dt) {
  s.t += dt;
  for (const [k, r] of Object.entries(s.rooms)) if (r.kind === 'kitchen') r.lines.forEach((line, i) => {
    line.acc += dt * line.perMin / 60;
    if (line.acc >= 1) { line.acc -= 1; leave(s, k, i, line.dish); }
  });
  const due = s.riding.filter((p) => p.due <= s.t);
  if (due.length) s.riding = s.riding.filter((p) => p.due > s.t);
  for (const p of due) {
    const r = s.rooms[p.to];
    if (r.belt.length < B.room.hold) { r.belt.push({ dish: p.dish, at: s.t }); continue; }
    r.drops++; r.dropAt = s.t; r.dropFrom = p.inlet; s.dropped++;
    s.events.push({ type: 'drop', at: p.to, from: p.from, outlet: p.outlet });
  }
  for (const [k, r] of Object.entries(s.rooms)) if (r.kind === 'guest') {
    r.market += dt;
    if (inbound(s, k).length) r.market = 0;
    else if (r.market >= B.room.marketEvery) { r.market = 0; if (r.belt.length < B.room.hold) r.belt.push({ dish: 'market', at: s.t }); }
    r.seats.forEach((freeAt, i) => {
      if (freeAt > s.t || !r.belt.length) return;
      const plate = r.belt.shift(), pay = B.dishes[plate.dish].value;
      s.cash += pay; s.eaten++; r.sales.push([s.t, pay]);
      r.seats[i] = s.t + B.room.eat + B.room.pause;
    });
    // a plate nobody took by the time it has been round goes out, once the outlet is free
    if (r.outs.some((o) => o.to) && r.belt.length && s.t - r.belt[0].at >= B.room.lap && s.t >= r.outAt) {
      const outs = r.outs.map((o, i) => i).filter((i) => r.outs[i].to), i = outs[s.nextId % outs.length];
      r.outAt = s.t + B.room.outletEvery; leave(s, k, i, r.belt.shift().dish);
    }
    while (r.sales.length && s.t - r.sales[0][0] > 60) r.sales.shift();
  }
}
export const perMinute = (s, k) => Math.round(s.rooms[k].sales.reduce((n, [, pay]) => n + pay, 0) * 60 / Math.max(20, Math.min(60, s.t)));
export function run(s, seconds, dt = 0.1) { for (let i = 0; i < Math.round(seconds / dt); i++) step(s, dt); return s; }
