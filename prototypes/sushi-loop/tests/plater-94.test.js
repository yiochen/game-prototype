import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/plater-94-preview/engine.js';
import { BALANCE as B } from '../design/plater-94-preview/balance.js';

const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const K = E.key;
const stroke = (s, ...pts) => pts.slice(1).forEach((p, i) => ok(E.draw(s, pts[i], p)));
const ticks = (s, n) => { const all = []; for (let i = 0; i < n; i++) all.push(...E.tick(s)); return all; };
const conn = (s, text) => s.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === text);
// Topping and rice into a Join, then out of S2, with machines on the dish's line at (3,5) and (2,5).
function line(topping, { before, after = [], caught = [] } = {}) {
  const s = E.createKitchen('W2in,N4in,E5in,S2out', { cash: 99999, caught, items: { 0: topping, 1: 'rice' } });
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(2, 3));
  stroke(s, conn(s, 'N4in'), K(4, 0), K(4, 1), K(4, 2), K(4, 3));
  stroke(s, K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), conn(s, 'S2out'));
  if (before) ok(E.placeMachine(s, before, K(1, 2)));
  after.forEach((id, i) => ok(E.placeMachine(s, id, [K(3, 5), K(2, 5)][i])));
  return s;
}
const sale = (s) => { const v = ticks(s, 120).filter((e) => e.kind === 'served'); assert.ok(v.length > 8); return v.at(-1); };

test('every plate multiplies the price, and paper sells for far less', () => {
  for (const r of Object.keys(B.recipes)) {
    const ladder = [null, 0, 1, 2, 3, 4].map((p) => E.priceOf(r, p));
    ladder.slice(1).forEach((v, i) => assert.ok(v > ladder[i], `${r} ${ladder}`));
    assert.equal(ladder[1], B.recipes[r].value);
    assert.ok(ladder[0] <= ladder[1] / 3, `${r} on paper`);
  }
  assert.deepEqual([null, 0, 1, 2, 3, 4].map((p) => E.priceOf('nigiri', p)), [3, 12, 18, 27, 39, 60]);
});

test('the same line earns a little on paper and the full price through a Plater', () => {
  const bare = sale(line('salmon')), plated = sale(line('salmon', { after: ['plater'] }));
  assert.deepEqual([bare.plate, bare.value], [null, 3]);
  assert.deepEqual([plated.plate, plated.value], [0, 12]);
});

test('it plates finished dishes only: ingredients, half dishes and ruined plates go straight through', () => {
  for (const on of [['salmon'], ['rice', 'tuna.press'], ['rice', 'eel'], ['rice.sear', 'salmon.sear']]) assert.equal(E.workOn({ id: 'plater', level: 0 }, { on }), null, on.join());
  const s = line('salmon', { before: 'plater' });
  assert.ok(ticks(s, 100).every((e) => e.by !== 'plater'));
});

test('it is the final touch: a station after it does nothing', () => {
  const early = sale(line('salmon', { after: ['plater', 'wasabi'] })), last = sale(line('salmon', { after: ['wasabi', 'plater'] }));
  assert.deepEqual([E.recipeOf(early.on), early.value], ['nigiri', 12]);
  assert.deepEqual([E.recipeOf(last.on), last.value], ['spicy', 24]);
});

test('a Join puts a plated dish back on paper', () => {
  const s = E.createKitchen('W2in', {});
  ok(E.placeMachine(s, 'join', K(3, 3), 'h'));
  s.plates[K(2, 3)] = { id: 1, on: ['rice', 'salmon'], plate: 4 }; s.plates[K(4, 3)] = { id: 2, on: ['rice'] };
  ticks(s, B.workTicks + 1);
  assert.deepEqual([s.plates[K(3, 3)].on, s.plates[K(3, 3)].plate], [['rice', 'salmon'], undefined]);
});

test('levels need mastery, then cash; each Plater has its own; selling refunds them', () => {
  const s = line('salmon', { after: ['plater', 'plater'] }), mid = K(3, 5), cash = s.cash;
  assert.equal(E.upgradePlater(s, mid).needs, 1);
  s.sent = B.masteryStep; s.cash = B.plates[1].price - 1;
  assert.equal(E.upgradePlater(s, mid).ok, false);
  s.cash = cash; ok(E.upgradePlater(s, mid));
  assert.equal(s.cash, cash - B.plates[1].price);
  assert.deepEqual([s.machines[mid].level, s.machines[K(2, 5)].level], [1, 0]);
  assert.equal(sale(s).value, 18);
  ok(E.moveMachine(s, mid, K(6, 0))); assert.equal(s.machines[K(6, 0)].level, 1, 'moving keeps the level');
  const before = s.cash; ok(E.sellMachine(s, K(6, 0)));
  assert.equal(s.cash - before, B.machines.plater.price + B.plates[1].price);
  s.sent = 4 * B.masteryStep; s.cash = 1e6;
  for (let i = 0; i < 4; i++) ok(E.upgradePlater(s, K(2, 5)));
  assert.equal(E.upgradePlater(s, K(2, 5)).ok, false, 'Black is the last');
});

test('only dishes count for mastery', () => {
  const s = line('salmon'); s.connectors[1].item = null; ticks(s, 60); assert.equal(s.sent, 0);
  const d = line('salmon'); const v = ticks(d, 60).filter((e) => e.kind === 'served'); assert.equal(d.sent, v.length);
});

test('a dish is discovered once, the first time a Plater finishes it; the log keeps the best plate', () => {
  const bare = line('salmon'); ticks(bare, 80); assert.deepEqual(bare.book, {});
  const s = line('salmon', { after: ['plater'] });
  assert.equal(ticks(s, 120).filter((e) => e.first).length, 1); assert.deepEqual(s.book, { nigiri: 0 });
  s.machines[K(3, 5)].level = 3; assert.equal(ticks(s, 60).filter((e) => e.first).length, 0); assert.deepEqual(s.book, { nigiri: 3 });
  s.machines[K(3, 5)].level = 0; ticks(s, 60); assert.deepEqual(s.book, { nigiri: 3 });
});

test('a first catch unlocks its ingredient at the inlets', () => {
  const s = E.createKitchen('W2in,S3out', {});
  for (const i of ['eel', 'squid', 'budai']) {
    assert.equal(E.setInlet(s, 0, i).ok, false);
    assert.equal(E.catchCreature(s, i).first, true); assert.equal(E.catchCreature(s, i).first, false);
    ok(E.setInlet(s, 0, i));
  }
  assert.equal(E.catchCreature(s, 'salmon').first, false);
  assert.deepEqual(s.caught, ['eel', 'squid', 'budai']);
});

test('every catch dish can be built and plated', () => {
  const caught = ['eel', 'squid', 'budai'];
  for (const [id, item, before] of [['unagi', 'eel', 'sear'], ['ika', 'squid'], ['budai', 'budai']]) {
    const e = sale(line(item, { before, after: ['plater'], caught }));
    assert.deepEqual([E.recipeOf(e.on), e.value], [id, B.recipes[id].value]);
  }
});
