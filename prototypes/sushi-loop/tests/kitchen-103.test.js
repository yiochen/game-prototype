import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/kitchen-103-preview/engine.js';
import { BALANCE as B } from '../design/kitchen-103-preview/balance.js';

const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const K = E.key;
const stroke = (s, ...pts) => pts.slice(1).forEach((p, i) => ok(E.draw(s, pts[i], p)));
const ticks = (s, n) => { const all = []; for (let i = 0; i < n; i++) all.push(...E.tick(s)); return all; };
const conn = (s, text) => s.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === text);
const kinds = (evs, kind) => evs.filter((e) => e.kind === kind);
// Nigiri splits: one way is served, the other meets tuna and is ruined at (4,4)'s Join.
function branch({ bin = true } = {}) {
  const s = E.createKitchen('W2in,N4in,E5in,S2out', { cash: 1000, items: { 0: 'salmon', 1: 'rice', 2: 'tuna' } });
  ok(E.placeMachine(s, 'join', K(3, 2), 'h')); ok(E.placeMachine(s, 'join', K(4, 4), 'h'));
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2));
  stroke(s, conn(s, 'N4in'), K(4, 0), K(4, 1), K(4, 2));
  stroke(s, K(3, 2), K(3, 3), K(3, 4));
  stroke(s, K(3, 3), K(2, 3), K(2, 4), K(2, 5), K(2, 6), conn(s, 'S2out'));
  stroke(s, conn(s, 'E5in'), K(6, 5), K(6, 4), K(5, 4));
  stroke(s, K(4, 4), K(4, 5), K(4, 6));
  if (bin) ok(E.placeMachine(s, 'bin', K(4, 6)));
  return s;
}

test('a Bin clears a ruined branch and the served line never sees it', () => {
  const s = branch();
  assert.deepEqual(E.looseEnds(s), []);
  const evs = ticks(s, 200), binned = kinds(evs, 'binned'), served = kinds(evs, 'served');
  assert.ok(binned.length >= 10, `binned ${binned.length}`);
  assert.ok(binned.every((e) => E.ruined(e.on) && e.tile === K(4, 6)));
  assert.ok(served.length >= 10 && served.every((e) => e.value === B.recipes.nigiri.value));
  assert.equal(s.binned, binned.length);
  assert.ok(s.ruined - s.binned <= 3, 'no ruined plate is left standing');
  assert.equal(s.earned, served.length * B.recipes.nigiri.value, 'a binned plate earns nothing');
});

test('with no Bin the branch stops; setting one on its end starts it again', () => {
  const s = branch({ bin: false });
  assert.deepEqual(E.looseEnds(s), [K(4, 6)]);
  ticks(s, 60);
  assert.equal(kinds(ticks(s, 40), 'merged').filter((e) => e.ruined).length, 0, 'backed up');
  ok(E.placeMachine(s, 'bin', K(4, 6)));
  assert.equal(s.plates[K(4, 6)], undefined, 'the plate under it is gone');
  assert.deepEqual(E.looseEnds(s), []);
  assert.ok(kinds(ticks(s, 40), 'binned').length >= 3);
});

test('a Bin takes good plates too, from all four sides at once', () => {
  const s = E.createKitchen('W3in,S3out', { cash: 1000 });
  ok(E.placeMachine(s, 'bin', K(3, 3)));
  for (const side of E.SIDES) {
    const k = E.step(K(3, 3), side);
    s.belts[k] = { ins: [], outs: [], turn: 0, take: 0 };
    ok(E.draw(s, k, K(3, 3)));
    s.plates[k] = { id: s.nextPlate++, on: ['rice', 'salmon'], from: k, born: 0 };
  }
  assert.equal(kinds(E.tick(s), 'binned').length, 4);
  assert.deepEqual(s.plates, {});
});

test('belt behind a Bin keeps running at full speed', () => {
  const s = E.createKitchen('W3in,S3out', { items: { 0: 'rice' } });
  ok(E.placeMachine(s, 'bin', K(3, 3)));
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(2, 3), K(3, 3));
  ticks(s, 10);
  assert.equal(kinds(ticks(s, 20 * B.feedTicks), 'binned').length, 20);
});

test('belt runs into a Bin, never out of it', () => {
  const s = E.createKitchen('W3in,S3out');
  ok(E.placeMachine(s, 'bin', K(3, 3)));
  assert.deepEqual(E.ghostsOf(s, K(3, 3)), []);
  assert.equal(E.draw(s, K(3, 3), K(3, 4)).ok, false);
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(2, 3));
  assert.deepEqual(E.ghostsOf(s, K(2, 3)).find((g) => g.to === K(3, 3)).kind, 'joint');
  // On a running belt it keeps what comes in and cuts what goes on.
  ok(E.placeMachine(s, 'bin', K(1, 3)));
  assert.deepEqual([s.belts[K(1, 3)].ins, s.belts[K(1, 3)].outs, s.belts[K(2, 3)].ins], [['W'], [], []]);
});

test('one tile, no overlap, no way round, full refund', () => {
  const s = E.createKitchen('W3in,S3out', { cash: 1000 });
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  assert.equal(E.placeMachine(s, 'bin', K(4, 3)).ok, false, 'on a Join');
  ok(E.placeMachine(s, 'bin', K(5, 3)));
  assert.equal(E.moveMachine(s, K(3, 3), K(4, 4)).ok, true);
  assert.equal(E.moveMachine(s, K(4, 4), K(4, 3)).ok, false, 'a Join on the Bin');
  assert.equal(E.turnMachine(s, K(5, 3)).ok, false);
  ok(E.moveMachine(s, K(5, 3), K(0, 0)));
  assert.equal(s.belts[K(5, 3)], undefined);
  assert.equal(ok(E.sellMachine(s, K(0, 0))).refund, B.machines.bin.price);
  assert.equal(s.cash, 1000 - B.machines.join.price);
  s.cash = B.machines.bin.price - 1;
  assert.equal(E.placeMachine(s, 'bin', K(0, 0)).ok, false);
});

test('taking a Bin off its belt leaves a loose end', () => {
  const s = branch();
  ok(E.sellMachine(s, K(4, 6)));
  assert.deepEqual(E.looseEnds(s), [K(4, 6)]);
});
