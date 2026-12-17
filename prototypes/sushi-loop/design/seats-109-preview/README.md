# #109 seats preview

The #89 guest room with the #90 build palette, for seats that keep a direction.

- **Stool**: reaches front, left and right; enter from any side that isn't belt.
- **Bird cage** (#108, 1×1, party of 1): a tall brass cage hanging from a walnut hook, open on its front. It reaches only the belt tile right in front (user, 2026-12-16); enter from either side of the opening (its back is barred). The bars split into front and back layers per direction, so a seated guest shows inside it.
- **Booth** (1×3, party of 2): a bench on each end tile faces the other across a table on the middle tile; each bench's two open sides are reach and entrance.
- **Glass room** (1×2, party of 2): both chairs face the belt; doors on the short ends. A guest can scoot through to the far chair.
- **Plant / Crate**: decor, for blocking entrances.

While a seat is dragged or selected, cyan marks reached belt tiles (faint where there is no belt), cream arrows mark entrances (crossed when cut off from the door) and a red badge marks a chair nobody can reach. A placed seat opens the belt's rail on each edge it reaches.

`?fresh` resets the room, `?calm` stops arrivals. Belt tiles have no legs: a panelled honey-wood counter (pale fascia under the rail, grooves every quarter tile, dark base) rises from the floor; a rounded steel rail runs one height all round, its inner face sloping to the deck; the deck is charcoal crescent plates on a dark bed, so tile seams don't show. Where a seat reaches, the rail gives way to a serving notch half a tile wide: a rimmed wooden tray jutting out toward the guest. On a turn the tray is still a rectangle, square to the middle of its half of the curve. Rail and counter pieces run a few pixels past each tile edge they share (rail 3 px, counter faces 1.5 px), so neighbouring tiles overlap instead of leaving a seam; the overlap only shows above the deck. Each tile is a static body, the moving deck (the only animated sprite, cropped to the deck), static lips and static notches; a reached lip sinks into the counter (masked by its own resting shape, no extra frames).

Art: `blender/render_belt_layers.py` (plinth, deck, lips and notches per edge, replacing the source rails; identical sprites written once) and `blender/seats_kit.py` (seats split into depth layers), both from the approved stool and belt sources.
