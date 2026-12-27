# Kitchen line design

Status: prototype the user approved, including the seared-nigiri fix. Not yet built in Godot. The room grid ([room-grid-design.md](room-grid-design.md), agreed 2026-11-27) changes some rules; they are marked below and summed up in [In the room grid](#in-the-room-grid).

- Prototype: [`design/kitchen-line-preview/`](../design/kitchen-line-preview/). Rules live in `engine.js` and tuning lives in `balance.js`.
- Tests:
  - [`tests/kitchen-line.test.js`](../tests/kitchen-line.test.js) covers the engine.
  - [`tests/kitchen-line-preview.spec.js`](../tests/kitchen-line-preview.spec.js) covers the browser.
- Live: https://yiochen.github.io/game-prototype/prototypes/sushi-loop/design/kitchen-line-preview/

## Why

In the current game the only reason to build a bigger belt is to seat more guests, so building the belt is not much fun. The goal was to make belt building the core puzzle: a growing assembly line the player keeps revising and enjoys watching run.

The user steered the design toward these principles:

- Constraints that appear one at a time, like Mini Motorways. New demands force the player to revise an earlier layout.
- A line that builds up to something great, with no decay or upkeep.
- Rules simple enough that nothing has to be memorised. No plate ordering, no smart machines and no hidden routing.
- Tidy, predictable layouts. A messy belt is ugly, and the restaurant is also something to decorate.

## The split: kitchens make, guest rooms serve

- Chefs and stations leave the dining room. A **kitchen** is a room of its own that builds dishes on an assembly line.
- **There are no chefs at all.** A kitchen is machines only. Staff hiring, chef development and the recipe picker are removed from the game.
- The kitchen sends dishes through wall connectors to the **guest rooms** (see [guest-room-design.md](guest-room-design.md)).
- Every room is **7×7**, the size the final graphics will draw. A tile of wall separates rooms, and belt never crosses it.

## Rules

### Wall connectors are fixed

- **Inlets** are the only source of ingredients and the only place a line can start.
  - Tap an inlet to choose what it delivers: any ingredient the kitchen has unlocked, or nothing.
  - A creature's first catch on an expedition unlocks it as an ingredient at the inlets of every kitchen.
  - Each plate arrives already plated, with a single ingredient on it. There is no empty-plate station.
- **Outlets** are where a line ends. Tap an outlet to switch it between **serving** its room and **clearing** the line (throwing everything away).
  - An outlet never puts anything back on the belt.
- Connectors are scattered over all four walls, and two may share a wall. An inlet never faces an outlet straight across the room, so every line has to turn.
- Rooms deliberately have different counts of inlets and outlets (3/1, 3/2, 4/1, 3/3). In the room grid the counts belong to the plot, are authored, and are visible before the plot is opened.

### Belt carries the direction

- Belt flows in the direction it was drawn. Machines have no direction of their own.
- A line may be drawn only out of an inlet, out of a Join's middle, or on from belt already laid. Nothing starts in the middle of the floor.
- A line runs from a **head** to a **tail**:
  - Heads: an inlet, a Join's middle.
  - Tails: an outlet, a Bin, a Join's end.
- A closed loop needs neither. Tapping a loop reverses it.
- A dead end is flagged as a **loose end**, and plates stack up against it.
- A tile with three or four links is a junction. A junction **takes turns** between its ways out without looking at the plate or down the line, and prefers a free tile over an occupied one. **Nothing sorts:** a dish ends up wherever the belt shape takes it.
- Dishes move one tile per tick, one plate per tile. A packed loop still turns.

### Plates are sets; processes are ordered

- A plate holds a **set** of ingredients, so salmon-then-rice and rice-then-salmon are the same nigiri. Each ingredient has a fixed draw order (`z`) so it stacks the same way whichever went on first.
- A **process** (sear, press) marks everything on the plate at that moment. Order matters for processes and nothing else.
- A plate carrying anything no recipe allows, or anything over-processed, is **ruined** and shown clearly. A process cannot be undone.

### Equipment is dumb, the same speed, and covers floor

- Every machine but the Bin takes the same time over a plate and holds it while it works, so the belt behind it backs up. Faster equipment is a possible later upgrade.
- A machine does its one thing to whatever arrives and passes straight through any plate it has nothing to do to.
- Every machine stands on a belt tile and covers a block of floor. Blocks may not overlap, and that is the whole spacing rule.

The machines:

| Machine | Size | What it does |
|---|---|---|
| **Join** | 3 tiles in a line | Takes a plate in at each end, waits for both, merges them into one plate and hands it on from the middle. Untyped: it merges whatever arrives. Belt may reach an end from any side but the middle's; one belt leaves the middle, to either side. In the game since #101 (2026-12-25). |
| **Bin** | 1 tile | Ends a line and takes anything off the belt, ruined plates included, from every side at once and with no work time. In the game since #103 (2026-12-25). |
| **Add-on station** (Wasabi 1 tile, Roe 2 tiles) | — | Adds its ingredient. Add-ons never come from inlets. In the game since #104 (2026-12-26). |
| **Sear** | 2 tiles | Sears everything already on the plate. In the game since #105 (2026-12-26). |
| **Press** | 2×2 | Stands on a corner of its own block, so the only two free faces are at right angles. The belt has to turn through it. In the game since #106 (2026-12-26). |
| **Plater** | 1 tile | Placed last, just before an outlet. Sets the plate color: no Plater gives a plain plate, and each Plater level gives the next color. Levels cost coins and are gated by mastery. (Room grid; not in the prototype yet.) |

- Select a machine to **turn** it with the Turn button or **drag** it somewhere else. Belt stays where it was drawn, so moving a machine can leave loose ends.
- Erasing refunds a piece in full.

### Recipes

A dish made of *n* ingredients from inlets needs *n* inlets and *n − 1* Joins in series.

Seared nigiri and Pressed tuna teach the process rule from opposite sides:

- **Seared nigiri** is seared salmon on plain rice. The Sear must stand on the salmon line *before* the Join, because searing the whole nigiri sears the rice too and ruins it. (This was the user's fix to the first version.)
- **Pressed tuna** is pressed rice and tuna, so the Press goes *after* the Join.

The full recipe list, with ingredients, values and unlock stages, is in `balance.js`.

- The recipe sets a dish's base price, and the plate color from the Plater sets its multiplier. Plate colors no longer come from chef levels.
- The recipe book becomes a discovery log of the dishes you've made, with their price, and a small celebration the first time you make one.

### Progression

- Rooms A to D open over seven stages. Each stage has a dish count to reach and a dish one room asks for, which it pays a bonus for (`wantBonus` 1.6×).
- A room takes whatever its belt brings. In this prototype a full room backs the line up rather than throwing dishes away. **In the room grid this is replaced:** a kitchen always runs at full speed, and a plate the far room can't take is dropped there.
- Stages, unlock levels (`from`) and prices are all in `balance.js`.

## In the room grid

The [room grid](room-grid-design.md) places kitchens on plots and links them to guest rooms with pipes:

- Each outlet sends to one pipe, to one guest room's inlet. A pipe's cost grows with distance.
- **No back-pressure between rooms.** A plate the guest room can't take is dropped at that room, and the "plates dropped" signal shows on that room, not on the kitchen.
- A dish counts toward **mastery** once it leaves through an outlet that has a pipe, even if it's dropped later. A kitchen with no pipe earns nothing.
- **Variety**, the number of different dishes being served across all rooms, gates opening new plots. A guest-only restaurant can't grow, so every player needs a kitchen.
- **Rush:** each kitchen has an energy bar filled by its delivered dishes. When it's full, tap it in the kitchen and everything in that kitchen speeds up (first guess 2× for 15 seconds). The bar doesn't fill during a rush. On the grid it holds at full and the kitchen shows "Rush ready"; rush can only be started in the kitchen.
- Machines are placed from the room's build palette and paid for as they go. There is no Shop or inventory.

## Rejected or replaced along the way

These ideas were tried in earlier prototypes, which are not kept:

- Waypoints the belt must pass.
- The Splitter, a machine that sent exactly half each way (#102, dropped 2026-12-26). A belt junction already takes turns, and it keeps the line moving when one way backs up.
- Requests that link a source to a sink.
- Belt heads anywhere on the floor.
- The chef as a pass-through station.
- Filter and traffic-light gates.
- An empty-plate station.
- Fish and egg stations. Base ingredients come only from inlets.
- Ordered plates.
- By-products.
- Terrain such as fountains and trees.
- Surplus-only connectors.
- A chute in front of outlets.
- Chefs as the source at an inlet, or as a bonus to a kitchen (room grid interview).
- Rush energy from every machine (room grid interview). It charges from delivered dishes instead.
