// #104–#106 kitchen tuning (preview first guesses). Rules live in engine.js.
export const BALANCE = {
  tickSeconds: 0.45,   // plates move one tile per tick
  feedTicks: 2,        // an inlet sends one plate every this many ticks while its mouth is free
  beltPrice: 0,        // a tile of belt: free (user, 2026-12-19); erasing refunds it in full
  workTicks: 3,        // every machine holds a plate this many ticks (all the same)
  startCash: 600,
  // Ingredients an inlet can send (the ones this kitchen has unlocked). `value` is what a
  // plate of it alone earns at a serving outlet in this preview.
  // `z` is the order ingredients draw in on a plate, whichever went on first.
  ingredients: {
    salmon: { name: 'Salmon', value: 6, art: 'salmon', z: 2 },
    tuna: { name: 'Tuna', value: 8, art: 'tuna', z: 3 },
    rice: { name: 'Rice', value: 2, art: 'rice', z: 0 },
    egg: { name: 'Egg', value: 4, art: 'egg', z: 1 },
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
    bin: { name: 'Bin', price: 80, size: 1 },
    wasabi: { name: 'Wasabi', price: 500, size: 1, adds: 'wasabi' },
    sear: { name: 'Sear', price: 900, size: 2, applies: 'sear' },
    roe: { name: 'Roe', price: 1500, size: 2, adds: 'roe' },
    press: { name: 'Press', price: 2200, size: 4, applies: 'press' },
  },
  // A recipe is a set of ingredients, each with the processes it must have had. A plate no recipe has room for is ruined and earns nothing.
  recipes: {
    nigiri: { name: 'Salmon nigiri', has: ['rice', 'salmon'], value: 12 },
    tamago: { name: 'Tamago nigiri', has: ['rice', 'egg'], value: 10 },
    maguro: { name: 'Tuna nigiri', has: ['rice', 'tuna'], value: 16 },
    spicy: { name: 'Wasabi nigiri', has: ['rice', 'salmon', 'wasabi'], value: 24 },
    seared: { name: 'Seared nigiri', has: ['rice', 'salmon.sear'], value: 26 },
    jewel: { name: 'Roe tamago', has: ['rice', 'egg', 'roe'], value: 30 },
    deluxe: { name: 'Roe nigiri', has: ['rice', 'salmon', 'roe'], value: 34 },
    oshi: { name: 'Pressed tuna', has: ['rice.press', 'tuna.press'], value: 48 },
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
