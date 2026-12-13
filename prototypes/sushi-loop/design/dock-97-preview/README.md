# #97 Workshop on the shore preview

The #88 grid home with the dock gone from the plot grid (user, 2026-12-13). Awaiting user approval before Godot.

- **Shore, not a plot.** There is no dock building. An open-air Workshop stands on piles in the sea, its deck centred under the rightmost column, its back edge on the pier front. The submarine floats beside it, at the foot of the Workshop's stairs into the water, with no structure of its own. All 20 plots are ordinary plots; the old dock plot (3,3) gets a 2 in / 1 out shape.
- **Look.** Unlike the roofed rooms, the Workshop has no roof: a timber gantry with a red cross beam, a chain hoist holding a hull plate, string lights, a tool chest, an anvil, a welding cart, a spare propeller and salvage crates, with stairs down to the water on its left. It's drawn at the plot scale (user, 2026-12-13: 1:1, not 1.25×), its deck as wide as the column's plot. The submarine is about two units wide, with a 48 px-plus target.
- **One unlock** (user: the Workshop and the submarine share it). New game: the Workshop is lights-off and the submarine is submerged (dim, blurred, bubbles rising) and can't be tapped. The Workshop's sheet offers Unlock · $100. Unlocking closes the sheet, flickers the lights on bulb by bulb (1.1 s), then the submarine surfaces with a splash (1.5 s) and bobs. After that the work loop runs: bulbs and lanterns glow and flicker, a welding arc sparks under the hanging plate and a hammer sparks on the anvil.
- **One charge.** The submarine's ⚓ bubble (over its periscope, clear of its target) or its sheet runs the quick trip: 12 salvage only, no cash or catches. Dive goes through the iris to dive preparation; Start spends the charge, the results pay cash, full salvage and a catch, and Back to the pier returns to the grid with the submarine selected. While charging, both are disabled and a timer hangs under the submarine (20 s in the preview).
- **Expedition sheet** (user): just the Charged chip, the charge note and two buttons, Dive (no expected earnings shown) and Quick trip · salvage 12. No mode cards comparing them.
- **Sheet titles.** The shore sheets are titled Workshop and Expedition (the submarine) (user).
- **Workshop.** Tap selects (sheet: salvage, upgrades ready, Enter); a double tap or Enter opens the #28 Workshop through the iris; ‹ Pier, system Back and Escape return.
- **Art.** ImageGen (`gpt-image-2.6-flare`, OpenAI Images API), from a Blender block-out:
  - `blender/shore_kit.py` builds the block-out with the #88 grid kit's builders and catalog camera (`kit/workshop-off.png`, `workshop-on.png`, `sub.png`).
  - `imagegen/workshop-off-v1.png`: the block-out (padded square, `blockout-off-square.png`) as composition reference and the #88 guest building as style reference; prompt `workshop-off-prompt.txt`.
  - `imagegen/workshop-on-v1.png`: an edit of the lights-off image that changes only the lights and removes the tarps (`workshop-on-prompt.txt`), so the two line up pixel for pixel.
  - `imagegen/sub-v1.png`: the Blender submarine plus the lit Workshop as style reference (`sub-prompt.txt`).
  - `art/` holds them at 512 px. `app.js` `ART` gives each one's px per grid unit and root, and `WS_FX` the bulb, lantern, weld and anvil points for the work loop.
- **Keys.** Arrow down from the shore row reaches the submarine (once surfaced) or the Workshop; left/right moves between them; up returns to the row.
- **No rowboat.** The #88 sea drops its moored rowboat, which read as tappable beside the submarine (user).
- **Not here.** Dive and Workshop scenes are stand-in pictures. The $100 unlock price stays until tuning (user). There is no trash on the Workshop: the unlock replaces the design doc's dock trash (user).
- **Built-site bubbles.** The build can load `ui-kit.css` after `style.css`, where `.ui-bubble` is `position:relative`; `.bubble.ui-bubble` pins it absolute. Without it every bubble drifts on GitHub Pages but not in the dev server.
- **Review.** `?state=mid|new`, `?size=390x844|360x740|fill`, `?select=sub|workshop|c,r`, `?charge=N`. Captures: `review/` (`locked-*`, `unlock-1..4` through the unlock, `home-390`, `sub-sheet-390`). Test: `tests/dock-97-preview.spec.js` (real touches on a 360 px phone).
