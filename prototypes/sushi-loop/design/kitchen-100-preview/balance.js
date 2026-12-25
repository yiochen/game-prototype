// #100 kitchen tuning (preview first guesses). Rules live in engine.js.
export const BALANCE = {
  tickSeconds: 0.45,   // plates move one tile per tick
  feedTicks: 2,        // an inlet sends one plate every this many ticks while its mouth is free
  beltPrice: 0,        // a tile of belt: free (user, 2026-12-19); erasing refunds it in full
  startCash: 600,
  // Ingredients an inlet can send (the ones this kitchen has unlocked). `value` is what a
  // plate of it alone earns at a serving outlet in this preview.
  ingredients: {
    salmon: { name: 'Salmon', value: 6, art: 'salmon' },
    tuna: { name: 'Tuna', value: 8, art: 'tuna' },
    rice: { name: 'Rice', value: 2, art: 'rice' },
    egg: { name: 'Egg', value: 4, art: 'egg' },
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
