import test from 'node:test';
import assert from 'node:assert/strict';
import * as R from '../design/rush-96-preview/rush.js';
import { RUSH } from '../design/rush-96-preview/balance.js';
import * as P from '../design/rush-96-preview/pipes.js';

const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-6, `${a} is not ${b}`);

test('delivered dishes fill the bar, which holds at full', () => {
  const r = R.create();
  for (let i = 0; i < RUSH.dishes - 1; i++) assert.ok(R.deliver(r));
  assert.ok(!R.ready(r)); assert.ok(R.level(r) < 1);
  R.deliver(r); assert.ok(R.ready(r));
  assert.equal(R.deliver(r), false);
  R.advance(r, 3600);
  assert.equal(r.energy, RUSH.dishes); assert.ok(R.ready(r));
});

test('a rush needs a full bar and the player inside', () => {
  assert.equal(R.start(R.create(RUSH.dishes - 1), { inRoom: true }).reason, 'charging');
  const r = R.create(RUSH.dishes);
  assert.equal(R.start(r, { inRoom: false }).reason, 'not_in_room');
  assert.ok(R.ready(r));
  assert.ok(R.start(r, { inRoom: true }).ok);
  assert.equal(R.start(r, { inRoom: true }).reason, 'running');
});

test('a rush speeds the kitchen up for its time, then ends, whatever the step', () => {
  for (const dt of [0.05, 0.4, 7]) {
    const r = R.create(RUSH.dishes); R.start(r, { inRoom: true });
    let work = 0, t = 0;
    while (t < RUSH.seconds + 14 - 1e-9) { work += R.advance(r, dt); t += dt; }
    near(work, t + RUSH.seconds * (RUSH.speed - 1));
    assert.ok(!R.running(r)); assert.equal(R.level(r), 0);
  }
});

test('the bar does not fill during a rush, and starts empty after it', () => {
  const r = R.create(RUSH.dishes); R.start(r, { inRoom: true });
  assert.equal(R.deliver(r), false); assert.equal(r.energy, 0);
  R.advance(r, RUSH.seconds);
  assert.ok(R.deliver(r)); assert.equal(r.energy, 1);
});

test('a kitchen\'s dishes ride its pipe at their own price; loose ingredients are not dishes', () => {
  const s = P.create({ rooms: { '2,2': { kind: 'kitchen' }, '2,3': { kind: 'guest', seats: 1 } }, pipes: [['2,2', 0, '2,3']] });
  P.send(s, '2,2', 0, { value: 18, dish: true });
  P.send(s, '2,2', 0, { value: 1, dish: false });
  P.send(s, '2,2', 1, { value: 18, dish: true });          // no pipe there: thrown away
  assert.deepEqual([s.sent, s.riding.length, s.cleared], [1, 2, 1]);
  P.run(s, 10); assert.equal(s.cash, 18);
});
