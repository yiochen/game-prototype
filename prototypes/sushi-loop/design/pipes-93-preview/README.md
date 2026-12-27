# #93 pipes between rooms preview

Approved by the user 2026-12-26, with the five choices below; in Godot since the same day (see `AGENTS.md`, #93). The #97 grid home with pipes that carry real plates, link mode, plates dropped at the far room, and mastery.

- **Rules** (`engine.js`, tests `tests/pipes-93.test.js`). As the issue and `docs/room-grid-design.md`: an outlet goes to one inlet of a guest room, each inlet takes one pipe, a pipe costs $60 a plot of distance once per pair of rooms, and nothing backs up. Rooms run in outline (a belt that holds six plates, seats that eat); the rates in `balance.js` only stand in for real rooms.
- **Choices the issue doesn't settle** (approved):
  - A dish counts for mastery only as it leaves a kitchen. Passing on from a guest room doesn't count it again.
  - A ruined plate never enters a pipe: it is thrown away at the outlet, with no mastery.
  - Taking out or changing a pipe loses the plates still in it.
  - A new pipe takes the lowest free inlet and keeps it when others are taken out.
  - Guest rooms may pipe to each other in a circle, as the game's `grid_link` already allows.
- **Link mode.** Starts from an outlet's row (+ Pipe or Change), the + bubble over a kitchen with no pipe, or an outlet's tag inside a room. The pier dims; rooms that can take the pipe are green with its price, or Free if paid for before. Red price: not enough cash. Full: no free inlet. Now: where it goes today. One tap on a green room pays and lays the pipe. Cancel, the sea or Escape leaves; Remove pipe is there too.
- **Pipes.** Every inlet and outlet has its own place along the plot's edge and pipes sharing a street run in lanes, so none overlap (the #88 pipes shared one line). The selected room's pipes draw over the roofs, green going out and blue coming in. The plates are the simulated ones, all drawn as one covered dish with a silver dome (`covered-dish.svg`, drawn in the UI kit's outline style; user, 2026-12-26): several dishes may go through one hatch, so neither pipes nor sheets say which.
- **Dropped plates.** Each one hops out at the congested room and tips over; the room's ⚠ stays for 10 s after the last. With a room right above, the bubble sits lower on its own roof, so it never covers the middle of the other room's tap area. Its sheet marks the inlet that is losing plates.
- **Sheet.** Inlets two to a row (where from), then each outlet with its target on the locator map. No pipe in: Market nigiri.
- **Inside a room.** Each outlet carries a tag with its target (or + Pipe) that returns to the pier in link mode. In a kitchen this replaces the serve/clear switch. The rooms are pictures: `scenes/`, taken from the #104 and room-belt previews.
- **Mastery.** The bar is in ☰. The first dish down a pipe says so once.
- **Review.** `?state=busy|first|short`, `?size=390x844|360x740`. Captures: `review/capture.mjs`. Browser test: `tests/pipes-93-preview.spec.js`.
