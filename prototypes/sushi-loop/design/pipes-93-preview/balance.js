// #93 pipes preview: tuning. Rules: engine.js. Shapes and pipe price are the game's (godot/content/grid.json);
// dish names and values are its kitchen.json. The rates only stand in for real kitchens and rooms.
export const BALANCE = {
  cols: 5, rows: 4,
  // [inlets, outlets] by row, then column
  shapes: [[[2,1],[3,1],[1,2],[4,1],[2,2]],[[3,2],[1,1],[3,3],[2,1],[3,1]],[[2,2],[4,1],[3,2],[1,2],[2,1]],[[3,1],[2,1],[2,1],[2,1],[4,2]]],
  pipePerPlot: 60,
  dishes: {
    seared: { name: 'Seared nigiri', value: 26 },
    maguro: { name: 'Tuna nigiri', value: 16 },
    tamago: { name: 'Tamago nigiri', value: 10 },
    market: { name: 'Market nigiri', value: 4 },
    ruined: { name: 'Ruined plate', value: 0 },
  },
  // Seconds. A plate's ride: a fixed start plus a time for each plot of distance.
  ride: { start: 1.2, perPlot: 1.5 },
  room: { hold: 6, eat: 10, pause: 4, lap: 5, outletEvery: 1, marketEvery: 5 },
  dropSignal: 10,            // how long the room shows its warning after a lost plate
  masteryStep: 60,           // dishes that fill the bar once (preview)
};
