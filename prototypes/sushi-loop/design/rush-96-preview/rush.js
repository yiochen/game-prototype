// #96 kitchen rush: the rules, one record per kitchen. No DOM. Tests: tests/rush-96.test.js.
// - The bar fills with the kitchen's delivered dishes, counted as for mastery: finished dishes sent down a pipe.
// - It holds at full until the player starts a rush. A rush starts only inside the kitchen, never from the pier.
// - A rush empties the bar and runs the whole kitchen faster for a while. Nothing it sends out meanwhile charges the bar.
// - It lasts the same time wherever the player is: leaving for the pier doesn't stop it.
import { RUSH } from './balance.js';

export const create = (energy = 0) => ({ energy: Math.min(energy, RUSH.dishes), left: 0 });
export const running = r => r.left > 0;
export const ready = r => !running(r) && r.energy >= RUSH.dishes;
// How full the bar looks, 0..1: charging up, then draining through the rush.
export const level = r => running(r) ? Math.min(1, r.left / RUSH.seconds) : Math.min(1, r.energy / RUSH.dishes);
export function deliver(r, dishes = 1) {
  if (running(r)) return false;
  const was = r.energy;
  r.energy = Math.min(RUSH.dishes, r.energy + dishes);
  return r.energy > was;
}
export function start(r, { inRoom }) {
  if (running(r)) return { ok: false, reason: 'running' };
  if (!ready(r)) return { ok: false, reason: 'charging' };
  if (!inRoom) return { ok: false, reason: 'not_in_room' };
  r.energy = 0; r.left = RUSH.seconds;
  return { ok: true };
}
// `dt` seconds pass: returns how many seconds of work the kitchen does in them. A rush that ends part way counts only its part.
export function advance(r, dt) {
  const fast = Math.min(r.left, dt);
  r.left = r.left - fast < 1e-9 ? 0 : r.left - fast;
  return fast * RUSH.speed + (dt - fast);
}
