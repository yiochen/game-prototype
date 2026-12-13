# #97 dock on the shore preview

The #88 grid home with the dock and the Workshop moved **off the plot grid onto the sea shore** (user, 2026-12-13: the dock shouldn't take a grid cell; same for the Workshop). Awaiting user approval before Godot.

- **Shore.** Both stand on piles in the sea in front of the pier, their back edge on the pier front. The dock is a U-shaped jetty round an open slip with the submarine moored under a crane; the Workshop is its own timber shed (red roof, gear sign, open doors on a workbench) on a deck to the right. All 20 plots are now ordinary plots: the old dock plot (3,3) gets a 2 in / 1 out shape.
- **Art.** `blender/shore_kit.py` reuses the #88 grid kit's builders, palette and catalog camera (`../room-grid-88-preview/blender/grid_kit.py`) and renders `kit/shore-dock.png` and `kit/shore-workshop.png` at the same 128 px per grid unit. Root: the middle of the back edge at deck height (448×704 frame, root 224,224). Run in Blender: `g = {'__file__': P}; exec(open(P).read(), g); g['build_and_render']()`.
- **One charge.** The quick trip (⚓ bubble or the dock sheet) pays 12 salvage only, no cash or catches. The dive goes through the iris to dive preparation; Start spends the charge, the results pay cash, full salvage and a catch, and Back to the pier returns to the grid with the dock selected. While charging, both are disabled and a timer tag hangs under the dock (20 s in the preview).
- **Workshop.** Tap selects (sheet: salvage, upgrades ready, Enter); double tap or Enter opens the #28 Workshop through the iris; ‹ Pier, system Back and Escape return.
- **Keys.** Arrow down from the shore row reaches the dock or Workshop; left/right moves between them; up returns to the row.
- **Not here.** The new game starts with the dock already open: trash on the dock is an open question (ask the user). Dive and Workshop scenes are stand-in pictures.
- **Review.** `?state=mid|new`, `?size=390x844|360x740|fill`, `?select=dock|workshop|c,r`, `?charge=N`. Captures: `review/`. Test: `tests/dock-97-preview.spec.js` (real touches on a 360 px phone).
