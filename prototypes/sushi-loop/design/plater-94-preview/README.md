# #94 Plater, plates, dish log and catch ingredients preview

**Approved by the user on 2026-12-27** (the look and its five rules), built in Godot the same day. The approved #104 kitchen plus the Plater. Rules: `engine.js` (pure; tests `tests/plater-94.test.js`); tuning: `balance.js`; browser check: `tests/plater-94-preview.spec.js` (real touches).

- **Paper and plates** (user, 2026-12-27: the Plater is the final touch; a dish without a plate sells for much less). Food rides the belt on kraft paper. A dish on paper sells for a quarter of its recipe's price; on a White plate for all of it, then 1.5×, 2.25×, 3.25× and 5× for Yellow, Red, Blue and Black. Salmon nigiri: $3, then $12, 18, 27, 39, 60. A single ingredient earns $1.
- **The Plater** ($300, one tile, no Turn). Its silver dome drops over the dish and lifts off a coloured plate in a burst of stars. It plates finished dishes only; anything else goes straight through. Plated dishes are bigger and glint, and their sale shows larger.
- **Last on the line.** No station does anything to a plated dish, so a Plater before the Wasabi leaves a plain nigiri. A plated dish run into a Join goes back on paper.
- **Levels** belong to each Plater: Yellow $900, Red $2,200, Blue $5,000, Black $12,000, at 1, 2, 3 and 4 mastery bars (60 dishes each). Tap the Plater for its sheet: its last dish priced on paper and on every plate. Selling refunds the levels too.
- **Dish log.** A dish is discovered the first time a Plater finishes it: a short card shows the price jump and tucks itself into the log. The log shows each dish on the best plate it has had, silhouettes for the rest, and an anchor on those that need a catch.
- **Catches.** A creature's first catch unlocks Eel, Ika or Budai at every inlet, with the new dot in the picker. New dishes (prices from the game's recipe catalogue): Eel nigiri $48 (sear the eel before the Join), Ika nigiri $54, Budai nigiri $58.

Art: `blender/plater_kit.py` (`blender -b --python …`) writes `kit/`. Stars, rays and motion are code. Captures: `review/` (390×844 at 2×), from `review/capture.mjs`.
