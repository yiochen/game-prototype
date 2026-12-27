# #104 Wasabi and Roe, #105 Sear, #106 Press preview

**Approved by the user on 2026-12-26** and built in Godot the same day (`godot/scripts/features/kitchen.gd`, `godot/scripts/kitchen/kitchen_screen.gd`). One preview for the three tickets, since the machines share their rules.

The stations on the approved #103 kitchen (it reads the #100, #101 and #103 kits). Rules: `engine.js` (pure; tests `tests/kitchen-104.test.js`); tuning: `balance.js`; browser check: `tests/kitchen-104-preview.spec.js` (real touches).

- **Work tile and body.** A station works on the plate on one belt tile. Wasabi is only that tile; Roe and Sear have a body on one side of it; the Press is 2×2 and works on its corner tile, so its two open sides meet at a right angle and belt turns through it.
- **Belt.** Runs into the work tile from any open side; one belt leaves. The last open side is kept for the way out. No belt lies under a body: setting a station down takes up the belt it covers (belt is free). The only refusal is still another machine's block.
- **Work.** Holds a plate for the shared `workTicks` (3). A plate it has nothing to do to (it already has it, or it is ruined) goes straight through.
- **Add-ons** never come from inlets. Wasabi and Roe on one plate, or an add-on no recipe has room for, ruins it.
- **Processes** mark everything on the plate at that moment and can't be undone. A plate's `on` lists tokens: `salmon`, `salmon.sear`. Seared nigiri needs the Sear on the salmon line; after the Join it sears the rice too and ruins it. Pressed tuna needs the Press after the Join.
- **Recipes** (the kitchen-line prototype's prices): Wasabi nigiri $24, Seared nigiri $26, Roe tamago $30, Roe nigiri $34, Pressed tuna $48.
- **Machines** (same source): Wasabi $500, Sear $900, Roe $1,500, Press $2,200.
- **Editing.** As before. A station turns to suit the belt under it, new or moved, so its body doesn't take up belt it needn't. Turn goes to the next way round that fits, on the same work tile.
- **Build sheet.** Six machines no longer fit: Remove stays put and the machines scroll beside it. A sideways swipe scrolls, a drag up lifts one.

Approved with it: two Presses on the rice and tuna lines before the Join also make Pressed tuna (as in the kitchen-line prototype).

## Art

`blender/stations_kit.py` (`blender -b --python …`) writes `kit/`. The work tile reuses the Join's steel block, rails and posts. The flame, the falling roe and the tools' motion are drawn by the game.

Captures: `review/` (390×844 at 2×), from `review/capture.mjs`.
