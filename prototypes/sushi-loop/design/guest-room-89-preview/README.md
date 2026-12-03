# #89 guest room preview

Approved by the user on 2026-11-29 for Godot.

- **Room.** 7×7 floor, fixed clockwise 5×3 belt loop (columns 1–5, rows 2–4), walls on all four sides.
- **Layout is data, not code.** `door=S3` (wall N/E/S/W and tile along it) and `hatches=W3in,N3in,E3out` (wall, tile, in/out). Chutes, removed stools, wall gaps, lanterns and the arrival path all follow from them. Rules: a hatch's chute must reach the loop (side walls rows 2–4, north/south walls columns 1–5; north/south chutes are two tiles and cost a stool); at most 4 in and 2 out; at least one in (market plates); no shared slots. Set them in the URL, the header fields or by tapping wall slots.
- **Art.** Blender kit, `blender/room_kit.py` → `kit/` (2× catalog scale, catalog frame/root contract, catalog camera and finish): concept-style maple walls with no blue coping, posts that reach the floor, a shoji north wall under the game's blue backdrop roof, the street door with a fish-crest noren (`blender/noren-fish.png`) in four directions, glass hatches (blue = in, green = out) facing the room from any wall, and the street props.
- **Outside.** A 2.5-tile boardwalk street below the south wall (the grid view's streets, so it fits inner plots too), with post lanterns, planter, bench and doormat, fading into a navy night backdrop. No pier edge or water. UI may sit over the night area later.
- **History.** `concept/` holds the ImageGen room concepts (v2 locked the direction) and the street options (`room-street-a/b`, B chosen). `hatch/` holds the superseded ImageGen hatch sheets.
