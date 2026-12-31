# #96 Kitchen rush preview

**Approved by the user 2026-12-31** (the button, the bubble and the choices below); native: `godot/scripts/features/rush.gd`. The approved #94 kitchen and #93 pier, joined: two real kitchens keep running while you are on the pier. Rules: `rush.js` (pure; tests `tests/rush-96.test.js`); tuning: `balance.js` (40 dishes fill the bar, 2× for 15 s); browser check: `tests/rush-96-preview.spec.js` (real touches).

- **The control.** One control beside Dishes, the same place and size in three states: a bar that charges, the red **Rush** button once it is full, and the bar draining while the rush lasts. Tapped too early, it says what fills it.
- **What fills it.** Each finished dish that leaves by a piped outlet, counted as for mastery; its spark flies from the outlet to the bar. Loose ingredients, ruined plates and an outlet with no pipe add nothing.
- **A rush.** Belts, machines and inlets all run on the kitchen's own clock, which a rush speeds up. The screen's edges glow, embers rise and plates leave hot streaks. Nothing sent out during it charges the bar.
- **On the pier.** The bar keeps filling and holds at full, with the 🔥 bubble over the kitchen. The kitchen's sheet shows the same bar, without a button. A rushing kitchen glows with embers.
- **Choices the issue doesn't settle** (to approve):
  - Tapping 🔥 goes straight into that kitchen, where the Rush button waits.
  - Leaving during a rush doesn't stop it.
  - The + bubble (no pipe yet) wins over 🔥: a rush with no pipe would be wasted.
  - The control hides behind the Build sheet and the Plater's sheet; a rush keeps running there.
- **Reduced motion.** The steady glow stays; sparks, embers, streaks and flicker go.

Files: `app.js` is #93's page and `kitchen/app.js` #94's, both copied and changed; `pipes.js` is #93's rules fed by real kitchens. Guest rooms are still outlines and pictures. The flame is the UI kit's (`ui-kit/bubbles/flame.png`); the orange bar (`.ui-bar.heat`) is now in the kit. Start with `?state=filling|ready|empty`, `?size=390x844|360x740`. Captures: `review/`, from `review/capture.mjs`.
