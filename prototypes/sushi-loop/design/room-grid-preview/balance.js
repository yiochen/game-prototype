// Tuning for the room grid prototype. Rules live in engine.js. Design: docs/room-grid-design.md.
// The restaurant is a grid of plots on a pier by the sea. Every plot is a whole 7x7 room in the game; here each
// one is drawn small and simulated in outline, so the grid itself can be judged.
// - Walkways run between every pair of plots, so any plot can be a guest room or a kitchen.
// - Every plot has a fixed, authored count of inlets and outlets, shown even before it is opened.
// - Kitchens pipe plates out of their outlets into guest rooms' inlets. A room that can't take a plate passes
//   it on through its own outlet if it has a pipe there, and otherwise drops it. Nothing backs up.
// - A guest room with no pipe in eats market plates. Variety (kinds of dish being served) gates new plots, so
//   a restaurant of guest rooms alone can't grow.
// One tick is one second of restaurant time. "A minute" is 60 ticks.

export const BALANCE = {
  tickMs: 250,
  cols: 5,
  rows: 4, // row 3 is the shore; the sea lies below it
  gap: 0.3, // walkway width, in plots
  // Inlets and outlets of every plot, [in, out], by row then column. Authored: the same pier in every game.
  // The two plots beside the start room suit either kind of room.
  plots: [
    [[2, 1], [3, 1], [1, 2], [4, 1], [2, 2]],
    [[3, 2], [1, 1], [3, 3], [2, 1], [3, 1]],
    [[2, 2], [4, 1], [3, 2], [1, 2], [2, 1]],
    [[3, 1], [2, 1], [2, 1], [0, 0], [4, 2]], // [2,3] is the start room, [3,3] the dock
  ],
  start: {
    coins: 150,
    guest: [2, 3],
    dock: [3, 3],
    dockTrash: [20, 25, 30, 35], // the trash heaped on the dock, piece by piece
  },
  // Opening a plot: the nth plot opened costs open[n], then the last price x1.4 past the end of the list.
  open: [120, 220, 380, 600, 900, 1300],
  // ...and needs this many kinds of dish being served at the time (market plates don't count).
  variety: [0, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 7, 7, 7, 7],
  varietyWindow: 120, // a dish counts as "being served" for this many ticks after a guest last ate one
  trash: { min: 3, max: 5, price: [15, 45], grow: 0.2 }, // each piece's price grows 20% per plot already opened
  build: {
    guest: { name: 'Guest room', icon: '🍣', price: 150 },
    kitchen: { name: 'Kitchen', icon: '🔪', price: 250 },
  },
  demolishRefund: 0.5, // share of everything spent on a room (build and upgrades) given back
  // Guest rooms. Level is decor and seating; how high it may go is set by reputation.
  guest: {
    seats: [4, 6, 9, 12],
    arrivals: [4, 6, 9, 13], // guests a minute, from the room's own appeal
    upgrade: [0, 300, 800, 2000],
    appetite: [2, 3],
    eat: 8, // ticks over one plate
    hold: 6, // plates the room's belt holds before it can take no more
    patience: 20, // ticks a seated guest waits for a plate before leaving
    askBonus: 1.6, // pay for the dish the room is asking for
    askEvery: 90,
  },
  // Tips: cash notes a guest leaves on the floor. A tap on the grid collects them all at full value.
  tips: { chance: 0.4, share: 0.25, cap: 6 }, // share of the guest's bill; the room holds at most `cap` notes
  // The market hatch: what a guest room with no pipe in eats. One basic dish at a thin profit.
  market: { name: 'Market nigiri', icon: '🍙', value: 12, cost: 8 },
  // Kitchens. Level is how fast its lines run; how high it may go is set by mastery.
  kitchen: {
    perMin: [8, 12, 18, 26],
    upgrade: [0, 400, 1000, 2500],
  },
  // The Plater, last on the line, sets the plate colour. Level n needs mastery n.
  plater: {
    tiers: ['White', 'Yellow', 'Red', 'Blue', 'Black'],
    colors: ['#f4f1ea', '#e8c547', '#d0443a', '#3f6fb5', '#2a2a2a'],
    mult: [1, 1.25, 1.55, 1.9, 2.4],
    upgrade: [300, 900, 2200, 5000], // to reach level 1, 2, 3, 4
  },
  // Rush: each dish a kitchen sends adds a unit of energy. Full, it can start a rush in the kitchen's own view.
  rush: { energy: 20, mult: 2, ticks: 15 },
  // Linking an outlet to an inlet lays a pipe under the walkways: this much a plot of distance, paid once.
  pipe: 60,
  // `parts` is how many ingredients come in from inlets, so a kitchen needs at least that many inlets.
  recipes: {
    nigiri: { name: 'Nigiri', icon: '🍣', value: 12, parts: 2, mastery: 0 },
    seared: { name: 'Seared nigiri', icon: '🔥', value: 20, parts: 2, mastery: 1 },
    maki: { name: 'Cucumber maki', icon: '🥒', value: 26, parts: 3, mastery: 2 },
    roe: { name: 'Roe nigiri', icon: '🟠', value: 32, parts: 2, mastery: 3 },
    tekka: { name: 'Tekka maki', icon: '🐟', value: 38, parts: 3, catch: 'tuna' },
    ika: { name: 'Ika nigiri', icon: '🦑', value: 46, parts: 2, catch: 'ika' },
    unagi: { name: 'Eel nigiri', icon: '⚡', value: 56, parts: 3, catch: 'eel' },
  },
  // The dock: one submarine, one charge. A dive (the active view) pays coins and full salvage and may bring a
  // new ingredient; a one-tap trip from the grid pays reduced salvage only. Either uses the charge.
  dock: {
    recharge: 120, // ticks to a full charge
    upgrade: [0, 60, 150], // workshop, in salvage
    tap: [8, 12, 16], // salvage from a one-tap trip, by submarine level
    dive: { salvage: [25, 40, 60], coins: [60, 120, 200] },
  },
  catches: {
    tuna: { name: 'Bluefin tuna', icon: '🐟' },
    ika: { name: 'Inkfin cuttlefish', icon: '🦑' },
    eel: { name: 'Storm eel', icon: '⚡' },
  },
  // Reputation comes from guests served, mastery from dishes leaving a kitchen down a pipe. Each level pays
  // once and raises what that side of the restaurant may grow to.
  stars: { at: [0, 20, 60, 150, 350], reward: [0, 100, 300, 700, 1500] },
  mastery: { at: [0, 30, 100, 250, 600], reward: [0, 100, 300, 700, 1500] },
  walk: 0.12, // plots a guest walks in a tick
};
