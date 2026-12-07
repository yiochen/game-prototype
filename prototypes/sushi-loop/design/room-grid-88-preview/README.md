# #88 grid home preview

The room grid as the home screen, drawn from native Blender art, approved by the user and implemented in Godot (2026-12-05; `godot/scripts/grid/`). Features the game does not have yet (🏆, 📖, Reputation, Mastery, the quick trip, kitchen rush, upgrades, kitchen interiors) are left out of the native screen.

- **Look.** Follows the approved concept `../room-grid-ia/concept/grid-view.png`: the pier with streets between all plots, lamps at the crossings, a rope rail at the back and piles and life rings along the shore, and a detailed open sea below: lighter shoals and darker deep water, the pier's shadow and foam line, foam rings round the piles, drifting caustics, faint kelp under the surface, fish shadows (a school, loners, one big shape), wave crests and glints, a moored rowboat, a rocky islet with a gull, a bobbing buoy, a drifting crate and a gull flying over with its shadow. All motion stops under reduced motion.
- **Art.** `blender/grid_kit.py` models every piece with the shared prop builders and renders it with the game's catalog camera (square top-front oblique, 0.7 height ratio, faceted finish) into `kit/` (128 px per grid unit). A plot is 3 units and a street 1 unit. Every plot piece shares one frame (448×704, root 224,448 at the plot centre), so a piece placed at a plot centre lines up.
  - Buildings, roofs on: guest shop (cream walls, blue roof, sushi-plate ridge sign, fish-crest noren from #89, two red lanterns), kitchen (stone and timber, slate roof, steaming chimney, roll-up door, knife-and-fish sign), dock (boathouse with crane, the submarine in a water slip).
  - Lots: locked (`lot-locked`) and trash (`lot-trash-1`…`lot-trash-5`, one per pieces left) are ImageGen (user, 2026-12-05), stretched onto the 3×3 plot square. `imagegen/lots/build_trash_steps.py` cuts each piece out of `trash-5-v1.png` against a clean plate (`plate-v1.png`) and removes them one at a time (tyre, bag, crate, barrel, net), so the ground is identical across steps. Empty is planks with a build stake (Blender).
  - Pier: a tiling deck unit, street lamp, rail post, pile, life ring, buoy.
  - Sea: rowboat, islet (with a perched gull), flying gull, floating crate, kelp.
  - GPT image generation was unavailable (the Codex login no longer offers `image_gen`), and the user chose Blender.
- **UI layer** (code-drawn, not baked): pipes as glass strips along the street centrelines with plates riding them; cream bubbles 💵 ⚓ 🔥 ⚠, each its own 44 px target; HUD with cash notes, salvage, 🏆 with a red count, 📖 and ☰, below a top safe area (the device inset, at least 44 px; desktop review draws a mock status bar with a camera cutout). The goals are not on the home screen (user): ☰ opens the menu, which lists them in words: Variety as "N kinds of dish" with what the next plot needs, Reputation and Mastery as labelled bars with one line each, then Settings, Sound and Help (stubs). Buttons use the `GameButton` tones.
- **Taps.** One tap selects a plot and opens its sheet. A double tap on a room enters it through the shared iris (`../workshop-preview/transition.js`). ‹ Pier, system Back (browser Back) and Escape return with the room still selected. Tapping the sea closes the sheet. 💵 collects and ⚓ runs the quick trip at once. 🔥 enters the kitchen, since a rush starts only inside, and ⚠ selects the room and says why. Arrow keys move the selection.
- **Sheets.** Rooms have no names: a sheet shows the building, chips, pipe rows with a tiny pier map, Enter and the room's actions (Collect, upgrade, ⋯ demolish). A locked plot shows an animated thumbnail of its inlets (blue) and outlets (green), its trash count, the variety gate and Open.
- **Stand-ins.** Entering a guest room shows the native #89 capture. Kitchens and the dock show a placeholder. The numbers are mock data.
- **Review.** `?state=mid|new`, `?size=390x844|360x740|fill`, `?select=c,r`. Captures: `review/`. Test: `tests/room-grid-88-preview.spec.js` (real touches on a 360 px phone).

Rebuild the kit in Blender (Blender MCP):

```python
P = '<repo>/prototypes/sushi-loop/design/room-grid-88-preview/blender/grid_kit.py'
g = {'__file__': P}; exec(open(P).read(), g); g['build_and_render']()
```

**UI** (user, 2026-12-05: one consistent style across the game). Every widget comes from the shared kit, `../ui-kit/` (its README maps each one to its Godot owner): HUD capsules from the approved hud-cream art, GameButton tones, the maple sheet and cream catalog, chips, tips, the count badge, and world bubbles in the #62 tea bubble's style. Glyphs, bubble contents and the salvage icon (a golden bolt, user 2026-12-05) are ImageGen, matched to the game's own art. The header pictures on room sheets are ImageGen from each building's Blender render (`imagegen/header-*`). Earlier glossy experiments (`imagegen/family-v1.png`, `family-v2.png`, `sheet-v1.png`) are superseded and unused.
