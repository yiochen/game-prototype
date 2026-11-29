import { test } from 'node:test';
import assert from 'node:assert/strict';
import { BALANCE as B } from '../design/room-grid-preview/balance.js';
import * as E from '../design/room-grid-preview/engine.js';

const run = (s, n) => { for (let i = 0; i < n; i++) { E.tick(s); s.events.length = 0; } };
const ok = (r) => { assert.ok(r.ok, r.why); return r; };
const rich = (seed = 3) => { const s = E.createGame(seed); s.coins = 1e6; return s; };
function clearAll(s, c, r) { while (E.plot(s, c, r).st === 'trash') ok(E.clear(s, c, r)); }
// Opens and builds a room, skipping the variety gate (tests that check the gate do so on their own).
function room(s, c, r, kind) { s.opened = 0; ok(E.open(s, c, r)); clearAll(s, c, r); ok(E.build(s, c, r, kind)); }

test('the game starts with one guest room and, beside it on the shore, a dock under trash', () => {
  const s = E.createGame(1);
  const [gc, gr] = B.start.guest, [dc, dr] = B.start.dock;
  assert.equal(E.plot(s, gc, gr).kind, 'guest');
  assert.equal(E.plot(s, dc, dr).st, 'trash');
  assert.equal(gr, E.SHORE); assert.equal(dr, E.SHORE);
  assert.equal(E.distance(E.key(gc, gr), E.key(dc, dr)), 1);
  assert.equal(Object.keys(s.plots).length, 2);
});

test('every plot has a fixed, authored count of inlets and outlets, known before it opens', () => {
  assert.deepEqual(E.shape(2, 2), { in: B.plots[2][2][0], out: B.plots[2][2][1] });
  assert.deepEqual(E.shape(4, 0), E.shape(4, 0));
  for (const [c, r] of [[1, 3], [2, 2]]) { // beside the start room: good for either kind
    assert.ok(E.shape(c, r).in >= 2 && E.shape(c, r).out >= 1, `${c},${r}`);
  }
  const s = rich(1), t = rich(99);
  room(s, 2, 2, 'kitchen'); room(t, 2, 2, 'kitchen');
  assert.equal(E.plot(s, 2, 2).outs.length, E.plot(t, 2, 2).outs.length); // the same pier in every game
});

test('clearing the dock trash reveals the dock itself', () => {
  const s = E.createGame(1), [c, r] = B.start.dock;
  for (let i = 0; i < B.start.dockTrash.length - 1; i++) assert.equal(ok(E.clear(s, c, r)).left, B.start.dockTrash.length - 1 - i);
  ok(E.clear(s, c, r));
  assert.equal(E.plot(s, c, r).kind, 'dock');
  assert.equal(s.coins, B.start.coins - B.start.dockTrash.reduce((a, b) => a + b, 0));
});

test('a plot opens only beside one already open, and each one opened costs more', () => {
  const s = rich();
  assert.match(E.canOpen(s, 0, 0).why, /next to/);
  const before = s.coins;
  ok(E.open(s, 2, 2));
  assert.equal(before - s.coins, B.open[0]);
  assert.equal(E.openPrice(s), B.open[1]);
});

test('only guest rooms and kitchens can be built, on any plot; there is just the one dock', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen');
  s.opened = 0; ok(E.open(s, 1, 3)); clearAll(s, 1, 3);
  assert.equal(E.canBuild(s, 1, 3, 'dock').ok, false);
  ok(E.canBuild(s, 1, 3, 'guest'));
});

test('variety gates new plots: guest rooms on market plates alone cannot grow', () => {
  const s = rich(2);
  ok(E.open(s, 2, 2)); clearAll(s, 2, 2); ok(E.build(s, 2, 2, 'guest')); // the first plot needs no variety
  run(s, 600);
  assert.ok(s.stats.market > 0);
  assert.equal(E.varietyNow(s), 0, 'market plates don’t count');
  assert.match(E.canOpen(s, 1, 3).why, /1 kind of dish/);
  // Turn the new room into a kitchen piped to the start room, and the pier can grow again.
  ok(E.demolish(s, 2, 2)); ok(E.build(s, 2, 2, 'kitchen')); ok(E.link(s, 2, 2, 0, '2,3'));
  run(s, 120);
  assert.equal(E.varietyNow(s), 1);
  ok(E.canOpen(s, 1, 3));
});

test('variety is counted live: a dish no longer served stops counting', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3'));
  run(s, 200);
  assert.equal(E.varietyNow(s), 1);
  ok(E.link(s, 2, 2, 0, null));
  run(s, B.varietyWindow + 30);
  assert.equal(E.varietyNow(s), 0);
});

test('a guest room with no pipe in eats market plates; once piped, only what arrives', () => {
  const s = E.createGame(2);
  run(s, 600);
  assert.ok(s.stats.guests > 10 && s.stats.market > 0 && s.coins > B.start.coins);
  assert.ok(s.stars >= 1, 'serving guests earns reputation');
  const t = rich(2);
  room(t, 2, 2, 'kitchen'); ok(E.link(t, 2, 2, 0, '2,3'));
  run(t, 600);
  assert.equal(t.stats.market, 0);
});

test('a kitchen piped to a guest room earns far more than the market, and a kitchen with no pipe makes nothing', () => {
  const plain = rich(4), piped = rich(4);
  room(piped, 2, 2, 'kitchen'); room(plain, 2, 2, 'kitchen');
  const before = piped.coins;
  ok(E.link(piped, 2, 2, 0, '2,3'));
  assert.equal(before - piped.coins, E.pipeCost('2,2', '2,3'));
  run(plain, 900); run(piped, 900);
  const own = E.plot(piped, 2, 3).earned, market = E.plot(plain, 2, 3).earned;
  console.log(`guest room over 900 ticks: market only ${market}, piped kitchen ${own}`);
  assert.ok(own > market * 1.8);
  assert.equal(E.plot(plain, 2, 2).made, 0);
  assert.equal(plain.stats.dishes, 0, 'no mastery without a pipe');
});

test('an outlet sends down one pipe into one free inlet; pipes cost by distance and are paid once', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen'); room(s, 1, 2, 'guest'); room(s, 0, 2, 'guest');
  assert.equal(E.linkCost(s, '2,2', '0,2'), 2 * B.pipe);
  ok(E.link(s, 2, 2, 0, '0,2')); ok(E.link(s, 2, 2, 0, '2,3'));
  assert.equal(E.linkCost(s, '2,2', '0,2'), 0);
  assert.match(E.link(s, 2, 2, 0, '3,3').why, /guest rooms/);
  // [0,2] has 2 inlets: fill them, and a third pipe is refused.
  room(s, 1, 1, 'kitchen'); room(s, 2, 1, 'kitchen'); room(s, 0, 1, 'kitchen');
  ok(E.link(s, 1, 1, 0, '0,2')); ok(E.link(s, 2, 1, 0, '0,2'));
  assert.equal(E.freeInlets(s, '0,2'), 0);
  assert.match(E.link(s, 0, 1, 0, '0,2').why, /no free inlet/);
});

test('a kitchen needs as many inlets as the dish has ingredients', () => {
  const s = rich();
  s.mastery = 3;
  room(s, 2, 2, 'kitchen'); // 3 inlets
  room(s, 1, 3, 'kitchen'); // 2 inlets
  assert.match(E.setRecipe(s, 1, 3, 0, 'maki').why, /3 inlets/);
  ok(E.setRecipe(s, 1, 3, 0, 'seared'));
  ok(E.setRecipe(s, 2, 2, 0, 'maki'));
});

test('a full guest room never backs up its kitchen: it passes plates on through its outlet, or drops them', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3')); ok(E.link(s, 2, 2, 1, '2,3'));
  s.plots['2,3'].acc = -1e9; // no guests come
  run(s, 300);
  const k = E.plot(s, 2, 2), g = E.plot(s, 2, 3);
  assert.equal(g.held.length, B.guest.hold);
  assert.ok(k.made > B.guest.hold * 3, 'the kitchen kept going');
  assert.ok(g.dropped > 0 && E.dropping(s, g), 'the congested room shows it');
  assert.equal(s.stats.dishes, k.made, 'dropped dishes still count for mastery');
  // Pipe the full room's outlet on to another guest room, and the plates go there instead.
  room(s, 1, 3, 'guest');
  ok(E.link(s, 2, 3, 0, '1,3'));
  const dropped = g.dropped;
  run(s, 30);
  assert.equal(g.dropped, dropped);
  assert.ok(E.plot(s, 1, 3).held.length > 0);
});

test('the Plater sets the plate colour, gated by mastery, and raises what each plate pays', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen');
  assert.match(E.plater(s, 2, 2).why, /mastery 1/);
  s.mastery = 2;
  ok(E.plater(s, 2, 2)); ok(E.plater(s, 2, 2));
  assert.match(E.plater(s, 2, 2).why, /mastery 3/);
  assert.equal(E.plateValue('nigiri', 2), B.recipes.nigiri.value * B.plater.mult[2]);
  ok(E.link(s, 2, 2, 0, '2,3'));
  run(s, 200);
  assert.ok(E.plot(s, 2, 3).held.every((p) => p.tier === 2));
});

test('rush: delivered dishes fill the bar; a full bar doubles the kitchen for a while and then empties', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3'));
  const k = E.plot(s, 2, 2);
  assert.match(E.rush(s, 2, 2).why, /isn’t full/);
  run(s, 600);
  assert.equal(k.energy, B.rush.energy, 'it holds at full');
  assert.ok(E.rushReady(k));
  const made = k.made;
  ok(E.rush(s, 2, 2));
  assert.equal(k.energy, 0);
  run(s, B.rush.ticks);
  assert.ok(k.made - made >= Math.floor(E.perMin({ ...k, rush: 0 }) / 60 * B.rush.ticks * B.rush.mult) - 1);
  assert.equal(k.energy, 0, 'no energy during a rush');
  run(s, 60);
  assert.ok(k.energy > 0);
});

test('tips are notes on the floor, capped per room, and the grid tap collects them all at full value', () => {
  const s = rich(8);
  room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3'));
  run(s, 1200);
  const g = E.plot(s, 2, 3);
  assert.equal(g.notes.length, B.tips.cap);
  const coins = s.coins, value = E.notesValue(g);
  assert.equal(ok(E.collect(s, 2, 3)).coins, value);
  assert.equal(s.coins, coins + value);
  assert.equal(g.notes.length, 0);
  assert.match(E.collect(s, 2, 3).why, /No tips/);
});

test('demolishing refunds half, leaves bare floor and takes out its pipes; the dock stays', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3'));
  const spent = E.plot(s, 2, 2).spent, coins = s.coins;
  assert.equal(spent, B.build.kitchen.price + E.pipeCost('2,2', '2,3'));
  ok(E.demolish(s, 2, 3)); // the guest room the kitchen pipes into
  assert.equal(s.coins, coins + Math.round(B.build.guest.price * B.demolishRefund));
  assert.equal(E.plot(s, 2, 3).st, 'empty');
  assert.equal(E.plot(s, 2, 2).outs[0].to, null, 'its pipe is gone');
  clearAll(s, ...B.start.dock);
  assert.match(E.demolish(s, ...B.start.dock).why, /dock stays/);
});

test('the dock: a tap pays a little salvage, a dive pays coins, salvage and new ingredients; both use the one charge', () => {
  const s = rich(6), [c, r] = B.start.dock;
  clearAll(s, c, r);
  const coins = s.coins;
  assert.equal(ok(E.tapTrip(s)).salvage, B.dock.tap[0]);
  assert.equal(s.coins, coins, 'no coins from a tap');
  assert.equal(Object.keys(s.caught).length, 0, 'no ingredient from a tap');
  assert.match(E.dive(s).why, /charging/);
  run(s, B.dock.recharge);
  const seen = new Set();
  for (let i = 0; i < 3; i++) {
    const d = ok(E.dive(s));
    assert.ok(d.first); seen.add(d.id);
    assert.match(E.tapTrip(s).why, /charging/);
    run(s, B.dock.recharge);
  }
  assert.equal(seen.size, 3);
  assert.ok(E.recipeOpen(s, 'tekka').ok && E.recipeOpen(s, 'ika').ok && E.recipeOpen(s, 'unagi').ok);
  assert.ok(s.salvage >= B.dock.tap[0] + 3 * B.dock.dive.salvage[0]);
  ok(E.upgrade(s, c, r)); // the workshop spends salvage
  assert.equal(s.sub, 2);
});

test('reputation gates guest room upgrades, and mastery gates kitchens and recipes', () => {
  const s = rich();
  room(s, 2, 2, 'kitchen');
  assert.match(E.upgrade(s, 2, 3).why, /1★ reputation/);
  assert.match(E.upgrade(s, 2, 2).why, /mastery 1/);
  assert.match(E.setRecipe(s, 2, 2, 0, 'seared').why, /mastery 1/);
  assert.match(E.setRecipe(s, 2, 2, 0, 'ika').why, /Inkfin/);
  s.stats.dishes = B.mastery.at[1]; s.stats.guests = B.stars.at[2];
  const coins = s.coins;
  E.tick(s);
  assert.equal(s.mastery, 1); assert.equal(s.stars, 2);
  assert.ok(s.coins >= coins + B.mastery.reward[1] + B.stars.reward[1] + B.stars.reward[2]);
  ok(E.setRecipe(s, 2, 2, 0, 'seared'));
  ok(E.upgrade(s, 2, 3)); ok(E.upgrade(s, 2, 3));
  assert.match(E.upgrade(s, 2, 3).why, /3★/);
  ok(E.upgrade(s, 2, 2));
  assert.match(E.upgrade(s, 2, 2).why, /mastery 2/);
});

test('guest-heavy and kitchen-heavy plans grow different tracks, and both out-earn a lone pair', () => {
  const play = (plan) => {
    const s = rich(9); clearAll(s, ...B.start.dock);
    room(s, 2, 2, 'kitchen'); ok(E.link(s, 2, 2, 0, '2,3'));
    plan(s);
    const t0 = s.stats.earned;
    run(s, 1800);
    return { earned: s.stats.earned - t0, stars: s.stars, mastery: s.mastery, dropped: s.stats.dropped };
  };
  const pair = play(() => {});
  // Guest-heavy: the kitchen's second outlet feeds a second room, and a market room besides.
  const guests = play((s) => { room(s, 1, 3, 'guest'); ok(E.link(s, 2, 2, 1, '1,3')); room(s, 1, 2, 'guest'); });
  // Kitchen-heavy: three kitchens pour into the start room, which passes its overflow on to a second room.
  const kitchens = play((s) => {
    room(s, 2, 1, 'kitchen'); ok(E.link(s, 2, 1, 0, '2,3'));
    room(s, 1, 3, 'guest'); ok(E.link(s, 2, 3, 0, '1,3'));
    room(s, 1, 2, 'kitchen'); ok(E.link(s, 1, 2, 0, '1,3'));
  });
  console.log('30 minutes:', JSON.stringify({ pair, guests, kitchens }));
  assert.ok(guests.stars >= kitchens.stars);
  assert.ok(kitchens.mastery > guests.mastery);
  assert.ok(guests.earned > pair.earned && kitchens.earned > pair.earned);
});

test('the same seed plays out the same', () => {
  const a = E.createGame(11), b = E.createGame(11);
  run(a, 500); run(b, 500);
  assert.deepEqual(a, b);
});
