# #100 kitchen preview

The kitchen's room, connectors and belt editing in the live view, for approval before Godot. Rules: `engine.js` (pure; tests `tests/kitchen-100.test.js`); tuning: `balance.js`.

- **Room.** 7×7 on a plot, drawn like the #89 guest room (7 tiles plus a 0.42-tile wall strip each side, boardwalk street fading into night), with no guest door. Connectors come from the plot (`?plot=3/1` · `3/2` · `4/1` · `3/3`, or `?conn=W2in,N4in,E5in,S2out`): `layoutErrors` refuses two on one floor tile and an inlet straight across from an outlet.
- **Belt: tap to build** (user, 2026-12-19; replaces drag to paint). Build makes one head **active**: tap an inlet or a belt tile (one not under a ghost); tap empty floor to clear it, or the active one again. The active head shows tinted **ghosts** forward, left and right of the way plates arrive (`ghostsOf`): cyan on floor lays a tile (free, user 2026-12-19) and makes it active; amber on belt already there **joins** it (a merge or a junction) and ends the run; a cyan ring in an outlet's hatch, with a second ring closing in on it again and again, **runs into the outlet**. With nothing active, each unconnected inlet shows the ghost of its first tile. There is no turn control: the ghost you tap sets the way. A ghost or belt piece is tapped where it is drawn, its raised deck included (a point names the raised tile first, then the floor tile). The active piece has a cyan outline round its deck and front face, drawn over the scene. While building, everything but belt, ghosts and connectors fades back (floor, walls, street, plates).
- **Connectors.** White carets drift across every hatch the way plates go: out into the room from a blue inlet, into the wall at a green (or red) outlet.
- **Passing vs connecting.** Belt on an inlet's or outlet's mouth tile is not connected to it. An outlet is joined only through its hatch ghost; an inlet with belt already on its mouth joins it through its (amber) ghost after tapping the inlet.
- **Remove** (sheet) takes up the active tile, and the selection steps back to what fed it (`feederOf`), so repeated Remove walks the line back. **Reverse** (sheet) reverses the closed loop the active tile is on.
- **Plates** move one tile per tick (0.45 s), one plate per tile. An inlet sends a plated ingredient every 2 ticks while its mouth is free.
- **Junctions** (3 or 4 links) take turns between their ways out and prefer a free tile; a tile two plates want takes them in turn. Nothing looks at the plate. A packed loop still turns.
- **Loose ends** (belt with no way out) show the red warning bubble; plates stack up against them.
- **Taps outside Build**: an inlet opens "This inlet sends" (unlocked ingredients or Nothing); an outlet switches **Serving** ↔ **Clearing the line**; a closed loop reverses.
- Review bar: plot picker, Starter line (inlet → belt → outlet), Junctions/loop/loose end showcase, Empty room. `?fresh` resets, `?empty` starts with no belt.

## Art (new, for approval)

- `blender/kitchen_kit.py` (Blender MCP) → `kit/`: pale ceramic **floor** tile; **walls** of gray stone blocks under the guest room's maple posts and rail (the grid view's kitchen is gray stone under a slate roof); a **back wall** of white tiles in a maple frame with a steel rail; steel **hatches** with the guest room's glass colours: blue inlet, green outlet serving, red outlet clearing (a dark chute inside). Hatches are empty: the inlet's ingredient is drawn inside. Plated ingredients (salmon, tuna, rice, egg) at the dish-salmon plate size.
- `blender/render_junctions.py` (`blender -b --python …`) → `kit/belt/junction-*.png`: junction tiles in the #109 belt family (same plinth, rail profile and colours) with its deck split on the diagonals into four trapezoids round a small centre square (user sketch, 2026-12-19: not a round turntable); a linked side carries slats across its arm so that belt runs into the middle, a closed side is one plain plate. The yellow pointer is drawn flat on the deck's top face and swings to the way out the junction sends next.
- Straights, turns, loose-end caps and inlet starts reuse the approved #109 belt kit (`../seats-109-preview/kit/belt`). The roof is the game's backdrop.

Captures: `review/` (390×844 at 2×).
