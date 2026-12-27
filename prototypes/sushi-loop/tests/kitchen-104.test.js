import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/kitchen-104-preview/engine.js';
import { BALANCE as B } from '../design/kitchen-104-preview/balance.js';

const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const K = E.key;
const stroke = (s, ...pts) => pts.slice(1).forEach((p, i) => ok(E.draw(s, pts[i], p)));
const ticks = (s, n) => { const all = []; for (let i = 0; i < n; i++) all.push(...E.tick(s)); return all; };
const conn = (s, text) => s.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === text);
const kinds = (evs, kind) => evs.filter((e) => e.kind === kind);
const kitchen = (items, plot = 'W2in,N4in,E5in,S2out') => E.createKitchen(plot, { cash: 99999, items });

// One line of topping and one of rice into a Join, then out of S2. `before` stands on the
// topping's line at (1,2), `after` on the dish's line at (3,5) and (2,5).
function line(topping, { before, after = [] } = {}) {
  const s = kitchen({ 0: topping, 1: 'rice' });
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(2, 3));
  stroke(s, conn(s, 'N4in'), K(4, 0), K(4, 1), K(4, 2), K(4, 3));
  stroke(s, K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), conn(s, 'S2out'));
  if (before) ok(E.placeMachine(s, before, K(1, 2)));
  after.forEach((id, i) => ok(E.placeMachine(s, id, [K(3, 5), K(2, 5)][i])));
  return s;
}
const serves = (s) => { const v = kinds(ticks(s, 120), 'served'); assert.ok(v.length > 8, `served ${v.length}`); assert.equal(new Set(v.map((e) => e.on.join())).size, 1); return v.at(-1); };

test('every recipe with an add-on or a process can be built', () => {
  const lines = { spicy: ['salmon', { after: ['wasabi'] }], jewel: ['egg', { after: ['roe'] }], deluxe: ['salmon', { after: ['roe'] }], seared: ['salmon', { before: 'sear' }], oshi: ['tuna', { after: ['press'] }] };
  for (const [id, [topping, how]] of Object.entries(lines)) {
    const s = line(topping, how); assert.deepEqual(E.looseEnds(s), [], id);
    const e = serves(s);
    assert.equal(E.recipeOf(e.on), id); assert.equal(e.value, B.recipes[id].value);
  }
});

test('an add-on may go on before the Join: ingredients have no order', () => {
  assert.equal(E.recipeOf(serves(line('salmon', { before: 'wasabi' })).on), 'spicy');
});

test('a second station of the same kind has nothing to do and never stops the plate', () => {
  const s = line('salmon', { after: ['wasabi', 'wasabi'] });
  const evs = ticks(s, 120);
  assert.ok(kinds(evs, 'worked').length > 5 && kinds(evs, 'worked').every((e) => e.tile === K(3, 5)));
  assert.equal(E.recipeOf(kinds(evs, 'served').at(-1).on), 'spicy');
});

test('over-adding ruins the plate', () => {
  const e = serves(line('salmon', { after: ['wasabi', 'roe'] }));
  assert.deepEqual(e.on, ['rice', 'salmon', 'roe', 'wasabi']);
  assert.ok(E.ruined(e.on)); assert.equal(e.value, 0);
  assert.ok(E.ruined(serves(line('egg', { after: ['wasabi'] })).on));
});

test('searing after the Join sears the rice too and ruins it; so does pressing salmon', () => {
  const e = serves(line('salmon', { after: ['sear'] }));
  assert.deepEqual(e.on, ['rice.sear', 'salmon.sear']);
  assert.ok(E.ruined(e.on)); assert.equal(e.value, 0);
  assert.ok(E.ruined(serves(line('salmon', { after: ['press'] })).on));
});

test('processes cannot be undone: the wrong one ruins a single ingredient', () => {
  for (const on of [['rice.sear'], ['tuna.sear'], ['egg.press'], ['salmon.press.sear']]) assert.ok(E.ruined(on), on[0]);
  for (const on of [['salmon.sear'], ['tuna.press'], ['rice.press']]) assert.ok(!E.ruined(on), on[0]);
  assert.equal(E.recipeOf(['rice', 'tuna.press']), null, 'pressed only in part is not the dish');
  assert.deepEqual(E.plateOn(['salmon'], ['salmon.sear']), ['salmon.sear']);
});

test('a ruined plate goes straight through a station', () => {
  const s = line('salmon', { after: ['sear', 'wasabi'] });
  assert.ok(kinds(ticks(s, 100), 'worked').every((e) => e.by === 'sear'));
});

test('a station holds a plate for the shared work time and belt behind it backs up', () => {
  const s = kitchen({ 0: 'salmon' });
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(2, 3), K(2, 4), K(2, 5), K(2, 6), conn(s, 'S2out'));
  ok(E.placeMachine(s, 'sear', K(2, 3)));
  let held = 0; const id = () => s.plates[K(2, 3)]?.id;
  while (id() == null) E.tick(s);
  const first = id(); while (id() === first) { E.tick(s); held++; }
  assert.equal(held, B.workTicks + 1);
  ticks(s, 20);
  assert.equal(kinds(ticks(s, 40), 'served').length, 40 / (B.workTicks + 1));
});

test('a body takes its side: belt neither runs in nor out there, and none lies under it', () => {
  const s = kitchen({ 0: 'salmon' });
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(3, 2));
  ok(E.placeMachine(s, 'sear', K(3, 2), 'E'));
  assert.deepEqual(E.ghostsOf(s, K(3, 2)).map((g) => g.side), ['N', 'S']);
  assert.equal(E.draw(s, K(3, 2), K(4, 2)).ok, false);
  stroke(s, K(2, 2), K(2, 1), K(3, 1), K(4, 1));
  assert.ok(!E.ghostsOf(s, K(4, 1)).some((g) => g.to === K(4, 2)), 'belt cannot run into the body');
  assert.equal(E.draw(s, K(4, 1), K(4, 2)).ok, false);
  // Set down over belt, the body takes up what it covers and the links are cut on both sides.
  ok(E.moveMachine(s, K(3, 2), K(2, 2), 'N'));
  assert.equal(s.belts[K(2, 1)], undefined); assert.deepEqual(s.belts[K(3, 1)].ins, []);
  assert.deepEqual([s.belts[K(2, 2)].ins, s.belts[K(2, 2)].outs], [['W'], ['E']]);
});

test('one belt leaves a station; its last free side is kept for that', () => {
  const s = kitchen({});
  ok(E.placeMachine(s, 'wasabi', K(3, 3)));
  const feed = (from) => { s.belts[from] ||= { ins: [], outs: [], turn: 0, take: 0 }; return E.draw(s, from, K(3, 3)); };
  ok(feed(K(2, 3))); ok(feed(K(3, 2))); ok(feed(K(4, 3)));
  assert.equal(feed(K(3, 4)).ok, false);
  ok(E.draw(s, K(3, 3), K(3, 4)));
  assert.deepEqual(E.ghostsOf(s, K(3, 3)), []);
});

test('the Press covers two by two and leaves two sides at a right angle, so belt turns through it', () => {
  for (const axis of E.axesOf('press')) {
    const s = kitchen({});
    ok(E.placeMachine(s, 'press', K(3, 3), axis));
    const block = E.blockOf(K(3, 3), axis).map(E.xy), xs = new Set(block.map((p) => p[0])), ys = new Set(block.map((p) => p[1]));
    assert.deepEqual([block.length, xs.size, ys.size], [4, 2, 2]);
    const [a, b] = E.freeSides(axis);
    assert.notEqual(a, E.OPP[b], 'never straight through');
    s.belts[E.step(K(3, 3), a)] = { ins: [], outs: [], turn: 0, take: 0 };
    ok(E.draw(s, E.step(K(3, 3), a), K(3, 3)));
    assert.deepEqual(E.ghostsOf(s, K(3, 3)).map((g) => g.side), [b], 'one way on, round the corner');
    for (const side of E.SIDES.filter((x) => x !== b)) assert.equal(E.draw(s, K(3, 3), E.step(K(3, 3), side)).ok, false);
  }
});

test('a Press set on a straight belt cuts it; on a corner it turns to suit', () => {
  const s = kitchen({ 0: 'tuna' });
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(3, 3), K(3, 4));
  const r = ok(E.placeMachine(s, 'press', K(3, 2)));
  assert.equal(r.axis, 'NE'); assert.deepEqual([s.belts[K(3, 2)].ins, s.belts[K(3, 2)].outs], [['W'], ['S']]);
  assert.deepEqual(E.looseEnds(s), [K(3, 4)]);
  ok(E.moveMachine(s, K(3, 2), K(1, 2), 'NE'));
  assert.deepEqual([s.belts[K(1, 2)].ins, s.belts[K(1, 2)].outs], [['W'], []]);
});

test('blocks may not overlap or leave the room; Turn finds the next way that fits', () => {
  const s = kitchen({});
  ok(E.placeMachine(s, 'press', K(0, 0), 'ES'));
  assert.equal(E.turnMachine(s, K(0, 0)).ok, false, 'a corner of the room has one way round');
  assert.equal(E.placeMachine(s, 'wasabi', K(1, 1)).ok, false, 'on the Press');
  assert.equal(E.placeMachine(s, 'sear', K(6, 3), 'E').ok, false, 'through the wall');
  ok(E.placeMachine(s, 'roe', K(2, 0), 'E'));
  assert.equal(ok(E.turnMachine(s, K(2, 0))).axis, 'S');
  assert.equal(ok(E.turnMachine(s, K(2, 0))).axis, 'E', 'west is the Press, north the wall');
  assert.equal(ok(E.placeMachine(s, 'sear', K(1, 2))).axis, 'E');
  const cash = s.cash;
  assert.equal(ok(E.sellMachine(s, K(0, 0))).refund, B.machines.press.price);
  assert.equal(s.cash, cash + B.machines.press.price);
  assert.equal(s.belts[K(0, 0)], undefined);
});

test('moving a station leaves the plate it was working on, unfinished, on the belt', () => {
  const s = line('salmon', { before: 'sear' });
  while (!s.machines[K(1, 2)].work) E.tick(s);
  ok(E.moveMachine(s, K(1, 2), K(5, 5), 'N'));
  assert.deepEqual(s.plates[K(1, 2)].on, ['salmon']);
  assert.equal(s.machines[K(5, 5)].work, null);
});

test('add-ons never come from an inlet', () => {
  const s = kitchen({});
  for (const i of ['wasabi', 'roe']) assert.equal(E.setInlet(s, 0, i).ok, false);
});
