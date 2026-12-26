import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/kitchen-101-preview/engine.js';
import { BALANCE as B } from '../design/kitchen-101-preview/balance.js';

const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const K = E.key;
const stroke = (s, ...pts) => pts.slice(1).forEach((p, i) => ok(E.draw(s, pts[i], p)));
const ticks = (s, n) => { const all = []; for (let i = 0; i < n; i++) all.push(...E.tick(s)); return all; };
const conn = (s, text) => s.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === text);
// Two inlets into a level Join at (3,3), its middle running down to an outlet.
function line(a, b) {
  const s = E.createKitchen('W3in,E3in,S3out', { items: { 0: a, 1: b } });
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(2, 3));
  stroke(s, conn(s, 'E3in'), K(6, 3), K(5, 3), K(4, 3));
  stroke(s, K(3, 3), K(3, 4), K(3, 5), K(3, 6), conn(s, 'S3out'));
  return s;
}

test('plates are sets drawn in one order', () => {
  assert.deepEqual(E.plateOn(['salmon'], ['rice']), ['rice', 'salmon']);
  assert.deepEqual(E.plateOn(['rice'], ['salmon']), ['rice', 'salmon']);
  assert.deepEqual(E.plateOn(['rice'], ['rice']), ['rice']);
});

test('two inlets and a Join serve nigiri, whichever side the rice comes from', () => {
  for (const [a, b] of [['salmon', 'rice'], ['rice', 'salmon']]) {
    const s = line(a, b);
    assert.deepEqual(E.looseEnds(s), []);
    const served = ticks(s, 60).filter((e) => e.kind === 'served');
    assert.ok(served.length >= 8, `served ${served.length}`);
    for (const e of served) { assert.deepEqual(e.on, ['rice', 'salmon']); assert.equal(e.value, B.recipes.nigiri.value); }
    assert.equal(s.ruined, 0);
  }
});

test('every pair that is no recipe comes out ruined and earns nothing', () => {
  for (const [a, b] of [['salmon', 'tuna'], ['egg', 'salmon'], ['egg', 'tuna']]) {
    const s = line(a, b), served = ticks(s, 40).filter((e) => e.kind === 'served');
    assert.ok(s.ruined > 0); assert.ok(served.length > 0);
    assert.ok(served.every((e) => e.value === 0 && E.ruined(e.on)));
  }
  assert.equal(E.ruined(['rice']), false);
  assert.equal(E.ruined(E.plateOn(['rice', 'salmon'], ['egg'])), true, 'a third ingredient ruins a nigiri');
});

test('the Join waits for both ends and holds its plate while it works', () => {
  const s = line('salmon', null);
  ticks(s, 20);
  assert.ok(s.plates[K(2, 3)], 'the salmon waits at its end');
  assert.equal(s.machines[K(3, 3)].work, null);
  assert.deepEqual(E.waitingFor(s, K(3, 3)), ['E']);
  assert.ok(s.plates[K(1, 3)] && s.plates[K(0, 3)], 'the belt behind backs up');
  E.setInlet(s, conn(s, 'E3in').id, 'rice');
  let began = 0;
  while (!s.machines[K(3, 3)].work) { E.tick(s); assert.ok(++began < 10); }
  assert.ok(!s.plates[K(2, 3)] && !s.plates[K(4, 3)], 'both ends are taken together');
  for (let i = 1; i < B.workTicks; i++) { E.tick(s); assert.ok(!s.plates[K(3, 3)]); }
  assert.equal(E.tick(s).filter((e) => e.kind === 'merged').length, 1);
  assert.deepEqual(s.plates[K(3, 3)].on, ['rice', 'salmon']);
});

test('a finished plate with nowhere to go stops the Join', () => {
  const s = line('salmon', 'rice');
  ok(E.erase(s, K(3, 4)));
  assert.deepEqual(E.looseEnds(s), [K(3, 3)]);
  assert.equal(ticks(s, 40).filter((e) => e.kind === 'merged').length, 1);
});

test('footprints stay on the floor and never overlap', () => {
  const s = E.createKitchen('W3in,S3out', { cash: 5000 });
  assert.equal(E.placeMachine(s, 'join', K(0, 2), 'h').ok, false, 'through the wall');
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  assert.equal(E.placeMachine(s, 'join', K(4, 4), 'v').ok, false, 'over its east end');
  assert.equal(E.placeMachine(s, 'join', K(6, 3), 'h').ok, false);
  ok(E.placeMachine(s, 'join', K(3, 4), 'h'));                     // touching is fine
  assert.equal(E.moveMachine(s, K(3, 4), K(3, 3)).ok, false);
  ok(E.moveMachine(s, K(3, 4), K(4, 4)));                          // over its own old block
  assert.equal(s.cash, 5000 - 2 * B.machines.join.price);
  s.cash = 0;
  assert.equal(E.placeMachine(s, 'join', K(3, 0), 'h').ok, false, 'not enough cash');
});

test('belt runs into the ends and out of the middle only', () => {
  const s = E.createKitchen('W3in,S3out');
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(1, 2), K(2, 2));
  assert.deepEqual(E.ghostsOf(s, K(2, 2)).map((g) => [g.to, g.kind]).sort(), [[K(2, 1), 'build'], [K(2, 3), 'joint'], [K(3, 2), 'build']]);
  ok(E.draw(s, K(2, 2), K(3, 2)));
  assert.equal(E.draw(s, K(3, 2), K(3, 3)).ok, false, 'not into the middle');
  assert.ok(!E.ghostsOf(s, K(3, 2)).some((g) => g.to === K(3, 3)));
  assert.equal(E.draw(s, K(2, 3), K(2, 4)).ok, false, 'not out of an end');
  assert.deepEqual(E.ghostsOf(s, K(2, 3)), []);
  assert.deepEqual(E.ghostsOf(s, K(3, 3)).map((g) => g.side), ['N', 'S']);
  ok(E.draw(s, K(3, 3), K(3, 4)));
  assert.deepEqual(E.ghostsOf(s, K(3, 3)), [], 'one way out');
  assert.equal(E.draw(s, K(3, 3), K(3, 2)).ok, false);
});

test('belt stays put when a Join is moved, leaving loose ends', () => {
  const s = line('salmon', 'rice');
  ok(E.moveMachine(s, K(3, 3), K(3, 1)));
  for (const k of [K(2, 3), K(3, 3), K(4, 3)]) assert.ok(s.belts[k], `${k} keeps its belt`);
  assert.deepEqual(E.looseEnds(s).sort(), [K(2, 3), K(4, 3), K(3, 1)].sort());
  ok(E.moveMachine(s, K(3, 1), K(3, 3)));                          // and back: the line runs again
  assert.deepEqual(E.looseEnds(s), []);
  assert.equal(s.belts[K(3, 1)], undefined, 'bare floor clears');
  ok(E.sellMachine(s, K(3, 3)));
  assert.equal(s.cash, B.startCash);
});

test('a Join set down on belt keeps the links that suit it and cuts the rest', () => {
  const s = E.createKitchen('W3in,E1out');
  stroke(s, conn(s, 'W3in'), ...[0, 1, 2, 3, 4, 5, 6].map((x) => K(x, 3)));
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  assert.deepEqual(s.belts[K(2, 3)], { ...s.belts[K(2, 3)], ins: ['W'], outs: [] });
  assert.deepEqual(E.linksOf(s.belts[K(3, 3)]), []);
  assert.deepEqual(E.linksOf(s.belts[K(4, 3)]), []);
  assert.deepEqual(s.belts[K(5, 3)].ins, []);
});

test('Turn swaps the way round, stepping off a wall when it must', () => {
  const s = E.createKitchen('W3in,S3out', { cash: 5000 });
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  assert.deepEqual(ok(E.turnMachine(s, K(3, 3))), { ok: true, mid: K(3, 3), axis: 'v' });
  ok(E.moveMachine(s, K(3, 3), K(0, 3)));
  assert.equal(ok(E.turnMachine(s, K(0, 3))).mid, K(1, 3));
  ok(E.moveMachine(s, K(1, 3), K(0, 1), 'v'));
  ok(E.placeMachine(s, 'join', K(1, 1), 'v'));
  assert.equal(E.turnMachine(s, K(0, 1)).ok, false, 'no room beside another machine');
  assert.equal(s.machines[K(0, 1)].axis, 'v');
});

test('a plate at work moves with its Join', () => {
  const s = line('salmon', 'rice');
  while (!s.machines[K(3, 3)].work) E.tick(s);
  ok(E.moveMachine(s, K(3, 3), K(3, 1)));
  assert.equal(ticks(s, B.workTicks).filter((e) => e.kind === 'merged').length, 1);
});
