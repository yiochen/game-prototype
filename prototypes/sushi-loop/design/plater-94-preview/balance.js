// #94 kitchen tuning (preview first guesses): the #104-#106 kitchen plus the Plater, plates and catches. Rules live in engine.js.
export const BALANCE = {
  tickSeconds: 0.45,   // plates move one tile per tick
  feedTicks: 2,        // an inlet sends one plate every this many ticks while its mouth is free
  beltPrice: 0,        // a tile of belt: free (user, 2026-12-19); erasing refunds it in full
  workTicks: 3,        // every machine holds a plate this many ticks (all the same)
  startCash: 600,
  // Ingredients an inlet can send (the ones this kitchen has unlocked). `value` is what it
  // earns on its own: next to nothing, so a line is always worth finishing.
  // `z` is the order ingredients draw in on a plate, whichever went on first.
  ingredients: {
    salmon: { name: 'Salmon', value: 1, art: 'salmon', z: 2 },
    tuna: { name: 'Tuna', value: 1, art: 'tuna', z: 3 },
    rice: { name: 'Rice', value: 1, art: 'rice', z: 0 },
    egg: { name: 'Egg', value: 1, art: 'egg', z: 1 },
    // Unlocked at every kitchen's inlets by the creature's first catch on a dive.
    eel: { name: 'Eel', value: 1, art: 'eel', z: 3.2, catch: 'Storm Eel' },
    squid: { name: 'Ika', value: 1, art: 'squid', z: 3.4, catch: 'Inkfin Cuttlefish' },
    budai: { name: 'Budai', value: 1, art: 'budai', z: 3.6, catch: 'Boulderhead Parrotfish' },
    // Add-ons: only their station puts them on a plate, never an inlet.
    roe: { name: 'Roe', addOn: true, z: 4 },
    wasabi: { name: 'Wasabi', addOn: true, z: 5 },
  },
  // What a station can do to everything on a plate. It cannot be undone.
  processes: { sear: { name: 'Seared' }, press: { name: 'Pressed' } },
  // `size` is the floor tiles a machine covers: 1; 2 (a body on one side); 3 (the Join, in a
  // line); 4 (the Press, two by two, working on its corner tile). Prices: the kitchen-line prototype's.
  machines: {
    join: { name: 'Join', price: 200, size: 3 },
    plater: { name: 'Plater', price: 300, size: 1, plates: true },
    bin: { name: 'Bin', price: 80, size: 1 },
    wasabi: { name: 'Wasabi', price: 500, size: 1, adds: 'wasabi' },
    sear: { name: 'Sear', price: 900, size: 2, applies: 'sear' },
    roe: { name: 'Roe', price: 1500, size: 2, adds: 'roe' },
    press: { name: 'Press', price: 2200, size: 4, applies: 'press' },
  },
  // The Plater's levels. A dish sells for its recipe's value times its plate's `mult`; without
  // a plate (on paper) only `bare` of it. `price` buys the level (White comes with the
  // machine) and needs `mastery`: bars of `masteryStep` dishes sent out (godot/content/grid.json).
  bare: 0.25,
  plates: [
    { id: 'white', name: 'White', mult: 1, price: 0, mastery: 0 },
    { id: 'yellow', name: 'Yellow', mult: 1.5, price: 900, mastery: 1 },
    { id: 'red', name: 'Red', mult: 2.25, price: 2200, mastery: 2 },
    { id: 'blue', name: 'Blue', mult: 3.25, price: 5000, mastery: 3 },
    { id: 'black', name: 'Black', mult: 5, price: 12000, mastery: 4 },
  ],
  masteryStep: 60,
  // A recipe is a set of ingredients, each with the processes it must have had. A plate no recipe has room for is ruined and earns nothing. `value` is its price on a white plate.
  recipes: {
    nigiri: { name: 'Salmon nigiri', has: ['rice', 'salmon'], value: 12 },
    tamago: { name: 'Tamago nigiri', has: ['rice', 'egg'], value: 10 },
    maguro: { name: 'Tuna nigiri', has: ['rice', 'tuna'], value: 16 },
    spicy: { name: 'Wasabi nigiri', has: ['rice', 'salmon', 'wasabi'], value: 24 },
    seared: { name: 'Seared nigiri', has: ['rice', 'salmon.sear'], value: 26 },
    jewel: { name: 'Roe tamago', has: ['rice', 'egg', 'roe'], value: 30 },
    deluxe: { name: 'Roe nigiri', has: ['rice', 'salmon', 'roe'], value: 34 },
    oshi: { name: 'Pressed tuna', has: ['rice.press', 'tuna.press'], value: 48 },
    unagi: { name: 'Eel nigiri', has: ['rice', 'eel.sear'], value: 48 },
    ika: { name: 'Ika nigiri', has: ['rice', 'squid'], value: 54 },
    budai: { name: 'Budai nigiri', has: ['rice', 'budai'], value: 58 },
  },
  // Plot connector layouts (room-grid counts 3/1, 3/2, 4/1, 3/3), scattered over the walls,
  // no inlet across from an outlet.
  layouts: {
    '3/1': 'W2in,N4in,E5in,S2out',
    '3/2': 'W1in,N5in,S4in,E2out,W5out',
    '4/1': 'N1in,N5in,W4in,E4in,S3out',
    '3/3': 'W2in,N3in,E5in,E1out,S5out,W4out',
  },
};
