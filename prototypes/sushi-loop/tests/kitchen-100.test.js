import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../design/kitchen-100-preview/engine.js';
import { BALANCE as B } from '../design/kitchen-100-preview/balance.js';

const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const K = E.key;
// Draw a stroke: a head (inlet or tile), then tiles, optionally ending in an outlet.
const stroke = (s, ...pts) => pts.slice(1).forEach((p, i) => ok(E.draw(s, pts[i], p)));
const ticks = (s, n) => { for (let i = 0; i < n; i++) E.tick(s); };
const conn = (s, text) => s.connectors.find((c) => `${c.wall}${c.at}${c.kind}` === text);

test('every plot layout is valid', () => {
  for (const [name, text] of Object.entries(B.layouts)) assert.deepEqual(E.layoutErrors(E.parseConnectors(text)), [], name);
  assert.match(E.layoutErrors(E.parseConnectors('W3in,E3out')).join(), /straight across/);
  assert.match(E.layoutErrors(E.parseConnectors('W0in,N0out')).join(), /shares its floor tile/);
});

test('a single-ingredient line runs from inlet to outlet and serves', () => {
  const s = E.createKitchen('W1in,S3out', { items: { 0: 'salmon' } });
  const inlet = conn(s, 'W1in'), outlet = conn(s, 'S3out');
  stroke(s, inlet, K(0, 1), K(1, 1), K(2, 1), K(3, 1), K(3, 2), K(3, 3), K(3, 4), K(3, 5), K(3, 6), outlet);
  assert.equal(s.cash, B.startCash - 9 * B.beltPrice);
  assert.deepEqual(E.looseEnds(s), []);
  ticks(s, 40);
  assert.ok(s.served >= 10, `served ${s.served}`);
  assert.equal(s.cash, B.startCash - 9 * B.beltPrice + s.served * B.ingredients.salmon.value);
});

test('belt is drawn only from a head', () => {
  const s = E.createKitchen('W1in,S3out');
  assert.equal(E.draw(s, K(3, 3), K(3, 4)).ok, false, 'not from bare floor');
  assert.equal(E.draw(s, conn(s, 'S3out'), K(3, 6)).ok, false, 'not out of an outlet');
  assert.equal(E.draw(s, conn(s, 'W1in'), K(1, 1)).ok, false, 'an inlet sends into its own mouth');
  stroke(s, conn(s, 'W1in'), K(0, 1), K(1, 1));
  ok(E.draw(s, K(1, 1), K(1, 2)));                       // on from belt already laid
  assert.equal(E.draw(s, K(1, 2), K(1, 1)).ok, false, 'not back against the flow');
  assert.equal(E.draw(s, K(1, 2), conn(s, 'W1in')).ok, false, 'not into an inlet');
});

test('plates follow the way the belt was drawn, one tile a tick, one plate a tile', () => {
  const s = E.createKitchen('E3in,W5out', { items: { 0: 'tuna' } });
  stroke(s, conn(s, 'E3in'), K(6, 3), K(5, 3), K(4, 3), K(4, 4), K(4, 5), K(3, 5));
  E.tick(s);
  assert.deepEqual(Object.keys(s.plates), [K(6, 3)]);
  E.tick(s);
  assert.deepEqual(Object.keys(s.plates), [K(5, 3)]);
  E.tick(s);
  assert.deepEqual(Object.keys(s.plates).sort(), [K(4, 3), K(6, 3)]);
  assert.equal(s.plates[K(4, 3)].from, K(5, 3));
});

test('a loose end is flagged and plates stack up against it', () => {
  const s = E.createKitchen('W1in,S3out', { items: { 0: 'rice' } });
  stroke(s, conn(s, 'W1in'), K(0, 1), K(1, 1), K(2, 1), K(3, 1));
  assert.deepEqual(E.looseEnds(s), [K(3, 1)]);
  ticks(s, 30);
  assert.deepEqual(Object.keys(s.plates).sort(), [K(0, 1), K(1, 1), K(2, 1), K(3, 1)].sort());
  assert.equal(s.served + s.cleared, 0);
  // Extending the loose end into the outlet clears it.
  stroke(s, K(3, 1), K(3, 2), K(3, 3), K(3, 4), K(3, 5), K(3, 6), conn(s, 'S3out'));
  assert.deepEqual(E.looseEnds(s), []);
  ticks(s, 20);
  assert.ok(s.served > 0);
});

test('a junction takes turns between its ways out', () => {
  const s = E.createKitchen('W3in,N1out,S1out', { items: { 0: 'salmon' } });
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(1, 2), K(1, 1), K(1, 0), conn(s, 'N1out'));
  stroke(s, K(1, 3), K(1, 4), K(1, 5), K(1, 6), conn(s, 'S1out'));
  assert.ok(E.isJunction(s, K(1, 3)));
  const sent = [];
  for (let i = 0; i < 60; i++) { E.tick(s); for (const ev of s.events) sent.push(ev.connector); }
  const north = sent.filter((c) => c === conn(s, 'N1out').id).length, south = sent.length - north;
  assert.ok(Math.abs(north - south) <= 1, `north ${north}, south ${south}`);
  for (let i = 1; i < sent.length; i++) assert.notEqual(sent[i], sent[i - 1], 'strictly alternating while both are free');
});

test('a junction prefers a free tile over a taken one', () => {
  const s = E.createKitchen('W3in,N1out', { items: { 0: 'egg' } });
  // North branch reaches the outlet; the south branch is a short loose end that fills up.
  stroke(s, conn(s, 'W3in'), K(0, 3), K(1, 3), K(1, 2), K(1, 1), K(1, 0), conn(s, 'N1out'));
  stroke(s, K(1, 3), K(1, 4), K(1, 5));
  ticks(s, 40);
  assert.ok(s.plates[K(1, 4)] && s.plates[K(1, 5)], 'the loose branch filled');
  const before = s.served;
  ticks(s, 20);
  assert.ok(s.served - before >= 8, `the junction keeps feeding the free way: ${s.served - before}`);
});

test('nothing sorts: a junction never looks at the plate', () => {
  const s = E.createKitchen('W2in,W4in,N3out,S3out', { items: { 0: 'salmon', 1: 'tuna' } });
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(3, 3));
  stroke(s, conn(s, 'W4in'), K(0, 4), K(1, 4), K(2, 4), K(3, 4), K(3, 3));
  stroke(s, K(3, 3), K(4, 3), K(4, 2), K(4, 1), K(3, 1), K(3, 0), conn(s, 'N3out'));
  stroke(s, K(3, 3), K(2, 3)); // a stub west: 3 in-or-out links plus this makes 4
  const got = { [conn(s, 'N3out').id]: new Set() };
  for (let i = 0; i < 80; i++) { E.tick(s); for (const ev of s.events) got[ev.connector]?.add(ev.item); }
  assert.deepEqual([...got[conn(s, 'N3out').id]].sort(), ['salmon', 'tuna']);
});

test('a merge takes turns between its ways in', () => {
  const s = E.createKitchen('W2in,W4in,S5out', { items: { 0: 'salmon', 1: 'tuna' } });
  stroke(s, conn(s, 'W2in'), K(0, 2), K(1, 2), K(2, 2), K(2, 3));
  stroke(s, conn(s, 'W4in'), K(0, 4), K(1, 4), K(2, 4), K(2, 3));
  stroke(s, K(2, 3), K(3, 3), K(4, 3), K(5, 3), K(5, 4), K(5, 5), K(5, 6), conn(s, 'S5out'));
  ticks(s, 30);
  const served = [];
  for (let i = 0; i < 40; i++) { E.tick(s); for (const ev of s.events) served.push(ev.item); }
  const salmon = served.filter((x) => x === 'salmon').length;
  assert.ok(Math.abs(salmon * 2 - served.length) <= 2, `salmon ${salmon} of ${served.length}`);
});

test('a closed loop keeps turning when packed, and tapping it reverses it', () => {
  const s = E.createKitchen('W1in,S5out', { items: { 0: 'rice' } });
  // A 2×3 ring fed from the inlet through a junction would not be a closed loop, so
  // build the ring on its own, then fill it by hand.
  const ring = [K(2, 2), K(3, 2), K(4, 2), K(4, 3), K(3, 3), K(2, 3)];
  stroke(s, conn(s, 'W1in'), K(0, 1), K(1, 1), K(2, 1), K(2, 2));
  ok(E.erase(s, K(2, 1)));                                // keep (2,2) and draw the ring on from it
  stroke(s, ...ring, K(2, 2));
  assert.deepEqual(E.loopAt(s, K(3, 3)).sort(), [...ring].sort());
  ring.forEach((k, i) => { s.plates[k] = { id: 100 + i, item: 'rice', from: k }; });
  const before = ring.map((k) => s.plates[k].id);
  E.tick(s);
  assert.deepEqual(ring.map((k) => s.plates[k].id), [before[5], ...before.slice(0, 5)], 'every plate moved one tile on');
  ok(E.reverseLoop(s, K(4, 3)));
  E.tick(s); E.tick(s);
  assert.deepEqual(ring.map((k) => s.plates[k].id), before.slice(1).concat(before[0]), 'now running the other way');
  assert.equal(E.reverseLoop(s, K(0, 1)).ok, false, 'belt from an inlet is not a loop');
});

test('erasing refunds in full and removes the links to the tile', () => {
  const s = E.createKitchen('W1in,S3out', { items: { 0: 'salmon' } });
  stroke(s, conn(s, 'W1in'), K(0, 1), K(1, 1), K(2, 1));
  const cash = s.cash;
  ok(E.erase(s, K(1, 1)));
  assert.equal(s.cash, cash + B.beltPrice);
  assert.deepEqual(s.belts[K(0, 1)].outs, []);
  assert.deepEqual(s.belts[K(2, 1)].ins, []);
  assert.deepEqual(E.looseEnds(s).sort(), [K(0, 1), K(2, 1)]);
});

test('inlets choose an ingredient or nothing; outlets switch between serving and clearing', () => {
  const s = E.createKitchen('W1in,W3out');
  stroke(s, conn(s, 'W1in'), K(0, 1), K(1, 1), K(1, 2), K(1, 3), K(0, 3), conn(s, 'W3out'));
  ticks(s, 10);
  assert.equal(Object.keys(s.plates).length, 0, 'an empty inlet sends nothing');
  ok(E.setInlet(s, conn(s, 'W1in').id, 'tuna'));
  ticks(s, 10);
  assert.ok(s.served > 0);
  assert.equal(E.toggleOutlet(s, conn(s, 'W3out').id).mode, 'clear');
  const cash = s.cash, served = s.served;
  ticks(s, 10);
  assert.equal(s.served, served); assert.equal(s.cash, cash); assert.ok(s.cleared > 0);
  ok(E.setInlet(s, conn(s, 'W1in').id, null));
  ticks(s, 12);
  assert.equal(Object.keys(s.plates).length, 0, 'the line empties out');
});

test('ghosts: forward, left and right of the active tile; a joint on belt; an outlet only when connected', () => {
  const s = E.createKitchen('W1in,S3out');
  const inlet = conn(s, 'W1in'), outlet = conn(s, 'S3out');
  const kinds = (head) => Object.fromEntries(E.ghostsOf(s, head).map((g) => [g.side, g.kind]));
  assert.deepEqual(E.ghostsOf(s, inlet), [{ to: K(0, 1), side: 'W', kind: 'build' }], 'an inlet lays its mouth tile');
  stroke(s, inlet, K(0, 1), K(1, 1));
  assert.deepEqual(E.ghostsOf(s, inlet), [], 'a connected inlet has no ghost');
  assert.deepEqual(kinds(K(1, 1)), { N: 'build', E: 'build', S: 'build' }, 'never back the way plates came');
  stroke(s, K(1, 1), K(1, 2), K(2, 2), K(2, 1));
  assert.deepEqual(kinds(K(2, 1)), { N: 'build', E: 'build', W: 'joint' }, 'belt beside is a joint');
  ok(E.draw(s, K(2, 1), K(1, 1)));
  assert.equal(E.isJunction(s, K(1, 1)), true, 'a joint makes a merge');
  // Passing an outlet's mouth does not connect to it; the outlet ghost does.
  const t = E.createKitchen('W1in,S3out');
  stroke(t, conn(t, 'W1in'), K(0, 1), K(1, 1), K(1, 2), K(1, 3), K(1, 4), K(1, 5), K(1, 6), K(2, 6), K(3, 6), K(4, 6));
  assert.deepEqual(E.exitsOf(t, K(3, 6)).map((e) => e.tile), [K(4, 6)], 'belt passing the outlet goes on by');
  const g = E.ghostsOf(t, K(3, 6)).find((x) => x.kind === 'outlet');
  assert.equal(g.to, conn(t, 'S3out'));
  ok(E.draw(t, K(3, 6), g.to));
  assert.equal(E.exitsOf(t, K(3, 6)).length, 2, 'now it also runs into the outlet');
  // An inlet whose mouth already has belt passing it: the ghost joins it.
  const u = E.createKitchen('W1in,N0in,S3out');
  stroke(u, conn(u, 'N0in'), K(0, 0), K(0, 1), K(0, 2));
  assert.deepEqual(E.ghostsOf(u, conn(u, 'W1in')), [{ to: K(0, 1), side: 'W', kind: 'joint' }]);
});

test('removing the active tile hands the selection back to what fed it', () => {
  const s = E.createKitchen('W1in,S3out');
  const inlet = conn(s, 'W1in');
  stroke(s, inlet, K(0, 1), K(1, 1));
  assert.equal(E.feederOf(s, K(1, 1)), K(0, 1));
  assert.equal(E.feederOf(s, K(0, 1)), inlet);
  ok(E.erase(s, K(1, 1)));
  assert.equal(E.ghostsOf(s, K(0, 1)).length, 3, 'the end is free to build again');
});
