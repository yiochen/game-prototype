# #103 Bin preview

**Approved 2026-12-25;** in Godot since then (`godot/scripts/features/kitchen.gd`, `godot/scripts/kitchen/kitchen_screen.gd`).

The Bin on the approved #101 kitchen (`../kitchen-101-preview/`, whose kit it reads, with #100's). Rules: `engine.js` (pure; tests `tests/kitchen-103.test.js`); tuning: `balance.js`; browser check: `tests/kitchen-103-preview.spec.js` (real touches).

- **What it does.** One tile, $80 (the kitchen-line prototype's price). It ends a line and throws away whatever its belt brings, ruined or good, and pays nothing. It never fills up.
- **Never backs up.** It takes a plate from every side at once, every tick, with no work time. This is the one machine that doesn't hold a plate for `workTicks`.
- **Nothing sorts.** Only a branch whose belt runs into the Bin is cleared; a Bin beside a belt does nothing.
- **Placing.** Drag it from the build sheet, as with the Join. Dropped on a loose end it works at once: belt coming in stays linked, belt going on is cut, and a plate under it is thrown away. The only refusal is another machine's block.
- **Belt.** Belt runs in from any of the four sides (amber Bin when the tile beside it is active). None runs out.
- **Connected or not** (user, 2026-12-25, approved 2026-12-26). Each side a belt feeds has a chute clamped over the rim: a steel tray between amber cheeks that carry the belt's rails on. The chute belongs to the belt, so it stays still when the can bumps (user, 2026-12-25). A belt that only stops beside the Bin has none. The amber Bin a tap would run into shows the chute it would get.
- **Editing.** Tap it for Sell (full refund); drag to move it. No Turn: it is the same from every side. Belt stays put, so taking a Bin away leaves a loose end.
- **Look.** An open steel can with a dark bag under a red hoop (red is the kitchen's sign for throwing away, as on a clearing hatch), its rim just under the belt's deck. A plate slides over the rim, drops, and the can bumps.

## Art

`blender/bin_kit.py` (`blender -b --python …`) writes `kit/bin-S.png`, one can for every direction, and `kit/bin-chute-<D>.png`, a chute per side. The drop and the bump are drawn by the game.

Captures: `review/` (390×844 at 2×), from `review/capture.mjs`.
