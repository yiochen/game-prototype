# Room grid design

Status: design agreed with the user on 2026-11-27 (interview on how the grid fits the existing game). Not yet built in Godot. The prototype is a first pass and does not match every decision yet (see [Prototype gaps](#prototype-gaps)).

- Prototype: [`design/room-grid-preview/`](../design/room-grid-preview/). Rules live in `engine.js` and tuning lives in `balance.js`.
- Tests:
  - [`tests/room-grid.test.js`](../tests/room-grid.test.js) covers the engine.
  - [`tests/room-grid-preview.spec.js`](../tests/room-grid-preview.spec.js) covers the browser.
- Live: https://yiochen.github.io/game-prototype/prototypes/sushi-loop/design/room-grid-preview/
- Related: [kitchen-line-design.md](kitchen-line-design.md) and [guest-room-design.md](guest-room-design.md) describe the rooms one level down.

## Intent

- A management view in the style of Fallout Shelter. The restaurant is a grid of plots on a pier, and you open more of them over time.
- It is a second way to play: you run the whole restaurant from above, and each room keeps its own active view for hands-on play.
- **Every strategy earns, but the restaurant needs both room types.** A guest-only restaurant isn't supported: the variety gate forces you to open a kitchen. Past that, guest-heavy and kitchen-heavy plans are rewarded differently (reputation versus mastery).

## Structure

- The grid is the **home screen**. **Tapping a room opens its sheet** (stats, pipes, upgrades, demolish and an Enter button). **Double-tapping goes straight into** its active view with the existing iris transition. A back button returns to the grid (user, 2026-11-28).
- The grid is 5×4, fixed. The bottom row is the shore, facing the sea. Plots are authored: the same layout in every game.
- **On the grid, rooms are separate buildings on a pier, with streets between them.** Each one is a simplified closed building with its roof on: the room's type shows in its silhouette, and its state shows in a bubble. Belts and furniture appear only in the active view. Approved look: [`design/room-grid-ia/concept/grid-view.png`](../design/room-grid-ia/concept/grid-view.png).
- **Walkways run between all plots**, so any plot can be any room. Guests come in at the gate on the shore walkway. The walk is only a picture.
- Each locked plot **shows its inlet and outlet counts**, so which plot to open next is a planning choice. A plot has the same shape whether it becomes a kitchen or a guest room (see [Connectors](#connectors-and-pipes)).
- The old single restaurant floor becomes the **first guest room**, 7×7. There is no save migration.

## Start

- You start with one guest room on the shore. The Workshop and the submarine stand in the sea off the grid (#97), locked: one unlock lights the Workshop and raises the submarine.
  - The expedition is open almost at once. You never have to open a whole row or column to reach it.
- A guest room with no pipe eats market plates, so the game earns before the first kitchen.

## Opening a plot

1. **Open:** you can open a plot only if it is next to one already open. It costs cash, more than the last, and the **variety** requirement must be met (see [Gates](#gates-and-reward-tracks)).
2. **Clear:** remove the trash one piece at a time. There are 3–5 pieces, and they cost more as you open more plots. Keep this short.
3. **Build:** choose what the plot becomes. That choice gives the room its first goal, so a new room is never an empty square with no direction:
   - a guest room or a kitchen, on any plot.
4. **Demolish:** you can demolish a room to change its type.
   - It refunds about half of what the room cost to build.
   - The plot goes back to empty and cleared, with no trash, and keeps its connector counts.
   - Everything inside the room is lost, and its pipes are removed. A guest room whose pipe goes starts eating market plates again.

## Connectors and pipes

- Every plot has a fixed number of **inlets and outlets**, such as 3 in and 1 out. This is the shape the player designs around.
  - As a kitchen, inlets bring ingredients and outlets send finished dishes down pipes.
  - As a guest room, inlets take plates and outlets send plates onward to another guest room.
- Connectors work like wormholes. A connector on one room never affects the room beside it.
- A link is drawn as a pipe under the walkways, and its cost grows with the distance between the two rooms. You pay for a pipe once, and switching back to a paid pipe is free.
- Each inlet takes one pipe, and each outlet sends to one pipe. There are no merges.
- The first plots are authored to suit both room types, so no one gets a dead start.

## Dishes are dropped, not backed up

- **There is no takeaway and no back-pressure between rooms.** A kitchen always runs at full speed, and a pipe never fills up.
- When a room can't take a plate (its belt or seats are full), the plate is **dropped** at that end of the pipe.
- The "plates dropped" signal is shown **on the congested room**, so the player knows exactly where the problem is.
- A dish counts toward mastery once it leaves the kitchen through an outlet that has a pipe, even if it's dropped at the far end. A kitchen with no pipe earns nothing, so it can't be farmed.
- A guest room with no pipe eats **market plates**: one basic dish, at a small profit. Rooms with a pipe eat only what arrives. Market plates don't count toward variety.

## Guests, tips and arrivals

- Each guest room makes its own arrivals from its own appeal. Rooms never compete, so a second guest room adds to the first.
- There are no VIP guests.
- Guests drop cash notes on the floor near their seat, as in the current game. Each room holds a capped number. Once the cap is reached, guests stop dropping notes, so a pile gives you a reason to come back without punishing idle play.
- Sales pay cash automatically. Money is always shown as **green cash notes**, never coins (#61).

## Gates and reward tracks

Three gates, each tied to one activity:

| Gate | Counts | Gates | Pays |
|---|---|---|---|
| Variety | Different dishes ever made: a dish counts the first time a kitchen's last station (the Plater) finishes it, and never stops counting (market dish excluded) | Opening plots, checked when you open one. Plots already open never relock. | — |
| Reputation ★ | Guests served | How far guest rooms can be upgraded | An achievement to claim at each level |
| Mastery | Dishes leaving a kitchen through a pipe | Machine tiers and kitchen upgrades, unlocks machines | An achievement to claim at each level |

- **Rewards are claimed, not paid automatically** (user, 2026-11-28). Each reputation or mastery level unlocks an achievement. The full-screen Achievements page opens from 🏆 on the grid HUD, which shows a red count when rewards are ready, and you claim each reward there. Reputation and mastery show as bars only, with no numbers.
- Variety pushes you to cook many different dishes. Reputation rewards serving more. Mastery rewards cooking more.
- **Variety is permanent** (user, 2026-11-29). It used to count dishes served in the last two minutes, which let you open a plot right after demolishing the kitchen behind it. Tracking whether a dish is still being made proved bug-prone: the same line can stop making a dish when a new join brings in another ingredient. So the first plating is an achievement that stays. The HTML prototype still uses the two-minute window; Godot (`scripts/grid/grid.gd`) follows this rule.
- The required variety rises with each opened plot (first guess: 1, 2, 3, 5, 7 kinds), set in `balance.js`.

## Kitchens

- There are **no chefs**. Staff hiring, chef development and the recipe picker are removed. A kitchen is machines only.
- The line decides the dish: inlets choose ingredients, and machines and joins combine them (see [kitchen-line-design.md](kitchen-line-design.md)).
- A **Plater** machine placed last sets the plate color. With no plater you get a plain plate, and each plater level (bought with cash, gated by mastery) gives the next color.
  - The recipe sets the base price and the plate color sets the multiplier.
  - A first catch of a creature unlocks it as an ingredient at the inlets of every kitchen.
- The recipe book becomes a discovery log: the dishes you've made and their price, with a small celebration the first time you make one.

### Rush

- Each kitchen has an energy bar, filled by its own delivered dishes (counted as for mastery).
- When the bar is full, tap it in that kitchen to start a **rush**: everything in the kitchen speeds up (belts, machines, inlets), so it makes more dishes.
- The bar doesn't fill during a rush. Rush affects only that kitchen, so a rush that outpaces the guest room shows up as dropped plates on that room.
- On the grid, the bar still fills while you're away but stays at full, and the kitchen shows "Rush ready". You can only start a rush in the active view.
- First guesses to tune: about 2× speed for about 15 seconds.

## Dock and expedition

- There is no dock plot (#97, user, 2026-12-13). An open-air Workshop stands on the shore under the rightmost column, with the submarine floating beside its stairs. One unlock opens both.
- **Dive (active view):** pays cash, full salvage, and first-catch ingredients.
- **One-tap trip (grid view):** pays reduced salvage only, with no cash and no new ingredients.
- A tap and a dive share one submarine recharge. Either uses the charge, so tapping costs you a dive.

## Grid view and active view

**Active play pays in full and is the only way to unlock things.**

| Room | Active view | On the grid |
|---|---|---|
| Submarine (shore) | Dive | One tap: reduced salvage trip |
| Guest room | The room: seat, decorate, tap notes | One tap collects all dropped notes at full value |
| Kitchen | The line, plus rush | Nothing to tap. Rush starts only in the room |

## Simulation

- All rooms run their full rules on every tick, with **no drawing** for rooms you aren't in. Only the open room is drawn. The rules live apart from the scenes (the existing `scripts/engine` folder) so this is possible.
- Away time is credited by a **settling run**: simulate about 10 game minutes at a coarse step so every room settles (belts, drops), measure the cash a minute over the end of it, and credit that rate for the rest of the time away. The credit is approximate.
- A fixed tick rate and a cap on ticks per frame keep a large grid cheap.
- Built in #87: every guest room is its own store world on one 0.05 s tick (at most 6 steps a frame), and the settling run is 10 minutes at 0.25 s, measured over the last 3 (`content/away.json`). See the #87 entry in `AGENTS.md`.

## Ideas we turned down

- **Only street-facing plots can be guest rooms.** It made guest rooms scarce. Walkways replace it.
- **Takeaway window, order bundles and spilling to takeaway.** Too complicated. Plates are dropped instead.
- **Plates backing up the kitchen.** Replaced by drops, so a room never affects its producer.
- **VIP guests from catches.** Dropped. Variety rewards cooking a spread of dishes instead.
- **Chefs as kitchen workers or kitchen bonuses.** Removed. Kitchens are machines only.
- **A global Shop and inventory.** Each room's build palette replaces them.
- **Stored per-room rates for rooms off-screen.** A belt loop buffers plates, so output isn't a fixed rate. Full simulation replaces them.
- **Shared guest streams that split between rooms.** Adding a room could lower another's income.
- **Upgradeable inlets, random connector counts, a growing grid, several docks.** Fixed, visible counts and a fixed 5×4 grid are simpler to design around.
- **Energy from every machine.** The rush bar charges from delivered dishes, which rewards a line that flows well.
- **Chef's touch taps, retooling for special orders, junction rush hour.** The rush bar is simpler.

## Changes to the other docs and the game

- [kitchen-line-design.md](kitchen-line-design.md): add the Plater machine and the ingredient unlock from catches, remove any chef or recipe-picker wording, and add the rush bar. Connector counts come from the plot.
- [guest-room-design.md](guest-room-design.md): inlets and outlets come from the plot instead of one fixed hatch. Add the tip cap, the market fallback, and the dropped-plates signal.
- `spec.md`: replace the single restaurant floor, chefs, plate tiers by chef level, the Shop and Edit mode, and the "restaurant only simulates while active" rule with this design.
- Delete from the game: chef roster, development, dismissal, the recipe picker, the Shop and its inventory, patch expansion, and the old save format.

## Prototype gaps

Since 2026-11-27 the prototype follows this design: authored inlet and outlet counts shown on every plot, outlet-to-inlet pipes, dropped plates shown on the congested room, guest-room outlets passing plates on, market plates only without a pipe, the variety gate, the Plater, the rush bar, tip notes collected by tapping the room, demolish, one dock with a quick trip and a dive on one charge, and salvage for the workshop. What it still leaves out:

- Each room is simulated in outline (rates, seats and a plate count), not as a full 7×7 room.
- Each room's active view is stood in for by panel buttons: "In the kitchen: Rush" and "Dive". A kitchen outlet picks its dish from a list instead of a built line, and needs as many inlets as the dish has ingredients.
- There is no time away, so no settling run.
- The numbers in `balance.js` are first guesses. Over 30 minutes from one kitchen and one guest room (engine test): the pair earns 3,701; adding guest rooms 4,973 (★3, mastery 2); adding kitchens 7,946 (★3, mastery 4, with 131 plates dropped). The kitchen-heavy plan currently out-earns the guest-heavy one by a lot.
