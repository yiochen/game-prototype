# #100 kitchen preview

The kitchen's room, connectors and belt editing in the live view, for approval before Godot. Rules: `engine.js` (pure; tests `tests/kitchen-100.test.js`); tuning: `balance.js`.

- **Room.** 7×7 on a plot, drawn like the #89 guest room (7 tiles plus a 0.42-tile wall strip each side, boardwalk street fading into night), with no guest door. Connectors come from the plot (`?plot=3/1` · `3/2` · `4/1` · `3/3`, or `?conn=W2in,N4in,E5in,S2out`): `layoutErrors` refuses two on one floor tile and an inlet straight across from an outlet.
- **Belt.** Build opens the palette: **Belt** ($5 a tile) and **Erase** (refunds in full). With Belt, drag out of an inlet or along belt already laid; the belt flows the way it was drawn, and a stroke ends in an outlet. A stroke from bare floor, against the flow or into an inlet is refused with a tip.
- **Plates** move one tile per tick (0.45 s), one plate per tile. An inlet sends a plated ingredient every 2 ticks while its mouth is free.
- **Junctions** (3 or 4 links) take turns between their ways out and prefer a free tile; a tile two plates want takes them in turn. Nothing looks at the plate. A packed loop still turns.
- **Loose ends** (belt with no way out) show the red warning bubble; plates stack up against them.
- **Taps** (palette out or not): an inlet opens "This inlet sends" (unlocked ingredients or Nothing); an outlet switches **Serving** ↔ **Clearing the line**; a closed loop reverses.
- Review bar: plot picker, Starter line (inlet → belt → outlet), Junctions/loop/loose end showcase, Empty room. `?fresh` resets, `?empty` starts with no belt.

## Art (new, for approval)

- `blender/kitchen_kit.py` (Blender MCP) → `kit/`: pale ceramic **floor** tile; **walls** of gray stone blocks under the guest room's maple posts and rail (the grid view's kitchen is gray stone under a slate roof); a **back wall** of white tiles in a maple frame with a steel rail; steel **hatches** with the guest room's glass colours: blue inlet, green outlet serving, red outlet clearing (a dark chute inside). Hatches are empty: the inlet's ingredient is drawn inside. Plated ingredients (salmon, tuna, rice, egg) at the dish-salmon plate size.
- `blender/render_junctions.py` (`blender -b --python …`) → `kit/belt/junction-*.png`: junction tiles in the #109 belt family (same plinth, rail profile and colours) with a round steel turntable. The yellow pointer on it is drawn flat on the turntable's top face and swings to the way out the junction sends next.
- Straights, turns, loose-end caps and inlet starts reuse the approved #109 belt kit (`../seats-109-preview/kit/belt`). The roof is the game's backdrop.

Captures: `review/` (390×844 at 2×).
