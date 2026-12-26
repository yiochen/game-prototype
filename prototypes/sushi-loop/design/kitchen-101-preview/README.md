# #101 Join preview

**Approved 2026-12-25, with the Mush ruined look;** in Godot since then (`godot/scripts/features/kitchen.gd`, `godot/scripts/kitchen/kitchen_screen.gd`).

Machine placement, the Join and ruined plates. It is the approved #100 kitchen (`../kitchen-100-preview/`, whose kit it reads) plus what is below. Rules: `engine.js` (pure; tests `tests/kitchen-101.test.js`); tuning: `balance.js`; browser check: `tests/kitchen-101-preview.spec.js` (real touches).

- **Placing.** Drag the Join ($200) from the build sheet onto the floor. It snaps to tiles, stays inside the walls and turns to suit belt already under it. The ghost is cyan where it fits and red over another machine: that is the only refusal.
- **On belt.** A machine may be set down on belt. Links that suit it stay (into an end, out of the middle); the rest are cut.
- **Editing.** Tap a Join to select it: Turn and Sell (full refund) float beside it, as in the guest room. Drag it to move it. Belt stays put, so its old line shows loose ends. Turn steps off a wall by a tile when it has to.
- **Belt.** Belt runs into either end from any side but the middle's (amber lit tile). One belt runs out of the middle, to either side (cyan lit tiles when the Join is selected). In Build, an end no belt feeds shows carets.
- **Working.** The Join waits for a plate at each end, slides both in, holds them for 3 ticks under its cover, and hands on one plate. Every machine will use the same `workTicks`.
- **Plates are sets** drawn in `z` order: rice, egg, salmon, tuna.
- **Ruined.** A set no recipe has room for is ruined: it earns nothing, and the first time a mix is ruined a tip names it. The look is **Mush**; the review bar still shows the rejected **Spoiled stack**.

Approved with it: `workTicks` 3, and a Tuna nigiri recipe ($16) so all three toppings have a dish.

## Art

`blender/join_kit.py` (`blender -b --python …`) writes `kit/`: the Join as per-tile pieces that look the same whichever way it is turned (steel block, amber rails on sides no belt uses, corner posts, a ring on four posts, the amber cover the game drops and lifts), ingredient layers for merged plates, and the ruined plate. Fumes, tints and the cover's motion are drawn by the game.

Captures: `review/` (390×844 at 2×).
