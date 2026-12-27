import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/pipes-93-preview/engine.js';

const K = (dish = 'maguro', perMin = 30, n = 2) => ({ kind: 'kitchen', lines: Array.from({ length: n }, () => ({ dish, perMin })) });
const G = (seats = 2) => ({ kind: 'guest', seats });
const make = (more = {}) => E.create({ cash: 1000, rooms: { '2,2': K(), '2,3': G(), '1,2': G(), '3,3': G() }, ...more });

test('a pipe costs by distance, once; going back to it is free', () => {
  const s = make();
  assert.equal(E.link(s, '2,2', 0, '3,3').cost, 120); assert.equal(s.cash, 880);
  assert.equal(E.link(s, '2,2', 0, '2,3').cost, 60);
  assert.equal(E.link(s, '2,2', 0, '3,3').cost, 0);
  assert.equal(E.link(s, '2,2', 1, '2,3').cost, 0, 'paid per pair of rooms, whichever outlet');
  E.unlink(s, '2,2', 1);
  assert.equal(E.link(s, '2,2', 1, '2,3').cost, 0);
  assert.equal(s.cash, 820);
});
test('only a guest room with a free inlet and the cash for it can be linked', () => {
  const s = make({ rooms: { '2,2': K(), '0,3': K('seared', 30, 1), '2,3': G(), '1,2': G(), '3,3': G() }, pipes: [['0,3', 0, '2,3'], ['1,2', 0, '2,3']] });
  assert.equal(E.canLink(s, '2,2', 0, '2,3').reason, 'full');
  assert.equal(E.canLink(s, '2,2', 0, '0,3').reason, 'not_guest_room');
  assert.equal(E.canLink(s, '2,2', 0, '4,0').reason, 'not_guest_room');
  assert.equal(E.canLink(s, '2,3', 0, '2,3').reason, 'self');
  s.cash = 100;
  assert.equal(E.canLink(s, '2,2', 0, '3,3').reason, 'cash');
  assert.equal(E.link(s, '2,2', 0, '3,3').ok, false); assert.equal(s.cash, 100);
  assert.equal(E.canLink(s, '2,2', 0, '1,2').ok, true);
});
test('each pipe keeps its own inlet when another is taken out', () => {
  const s = make({ pipes: [['2,2', 0, '1,2'], ['2,2', 1, '1,2'], ['3,3', 0, '1,2']] });
  E.unlink(s, '2,2', 0);
  assert.deepEqual(E.inbound(s, '1,2').map((p) => p.inlet), [1, 2]);
  E.link(s, '2,3', 0, '1,2');
  assert.deepEqual(E.inbound(s, '1,2').map((p) => p.inlet), [0, 1, 2]);
});
test('a full room drops plates at its end; the kitchen never slows down', () => {
  const s = make({ pipes: [['2,2', 0, '2,3']] }), free = make({ pipes: [['2,2', 0, '2,3']] });
  free.rooms['2,3'].seats = Array(40).fill(0);
  E.run(s, 120); E.run(free, 120);
  assert.ok(s.dropped > 20); assert.equal(s.rooms['2,3'].drops, s.dropped); assert.ok(E.dropping(s, '2,3'));
  assert.equal(free.dropped, 0);
  assert.equal(s.sent, free.sent);
});
test('mastery counts each dish once, as it leaves a kitchen by a pipe', () => {
  const s = make({ pipes: [['2,2', 0, '1,2'], ['1,2', 0, '2,3'], ['2,3', 0, '3,3']] });
  E.run(s, 120);
  assert.ok(s.dropped + s.eaten + s.riding.length > 0);
  assert.ok(s.mastery >= 59 && s.mastery <= 61, `${s.mastery}`);        // not the unpiped outlet, not the passes between guest rooms
  assert.ok(s.cleared >= 59 && s.cleared <= 61);
});
test('no pipe or a ruined plate: nothing sent, no mastery', () => {
  const none = E.run(make(), 60); assert.equal(none.mastery, 0); assert.equal(none.riding.length, 0);
  const bad = E.run(make({ rooms: { '2,2': K('ruined'), '2,3': G() }, pipes: [['2,2', 0, '2,3']] }), 60);
  assert.equal(bad.mastery, 0); assert.equal(bad.riding.length, 0);
});
test('chained guest rooms: what one leaves, the next eats, and drops stop', () => {
  const rooms = { '2,2': K('maguro', 16), '2,3': G(2), '3,3': G(4) };
  const alone = E.run(make({ rooms, pipes: [['2,2', 0, '2,3']] }), 180), chained = E.run(make({ rooms, pipes: [['2,2', 0, '2,3'], ['2,3', 0, '3,3']] }), 180);
  assert.ok(alone.dropped > 5); assert.equal(chained.dropped, 0);
  assert.ok(chained.rooms['3,3'].sales.every(([, pay]) => pay === 16), 'the piped room no longer eats market plates');
});
test('market plates only while nothing is piped in', () => {
  const s = E.run(make(), 60);
  assert.ok(s.rooms['2,3'].sales.length > 0 && s.rooms['2,3'].sales.every(([, pay]) => pay === 4));
});
