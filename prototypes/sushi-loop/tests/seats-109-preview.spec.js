import { test, expect } from '@playwright/test';
// #109 seats preview (design/seats-109-preview/): seats keep a direction. Each chair
// reaches the belt on named sides and is entered from others; a placed seat opens the
// belt's rail where it reaches; parties of two sit far chair first. `calm` stops
// arrivals, so the specs add parties through the page's test hook.
const path = '/prototypes/sushi-loop/design/seats-109-preview/?fresh&calm';
test.use({ viewport: { width: 600, height: 960 } });

const CELL = 390 / 7.84, OX = 0.42 * CELL, OY = 3.1 * CELL;
async function at(page, x, y, lift = 0) {
  const r = await page.locator('#phone').boundingBox(), k = r.width / 390;
  return { x: r.x + (OX + (x + 0.5) * CELL) * k, y: r.y + (OY + (y + 0.5 + lift) * CELL) * k };
}
// Lift a card upward, then carry it so a 1-wide piece lands on (x, y), a wider one starting there.
async function dragGood(page, id, x, y, { drop = true, wide = 1 } = {}) {
  await page.locator(`.good[data-good=${id}]`).scrollIntoViewIfNeeded();
  const card = await page.locator(`.good[data-good=${id}]`).boundingBox();
  const to = await at(page, x + (wide - 1) / 2, y, 0.7);
  await page.mouse.move(card.x + card.width / 2, card.y + 30);
  await page.mouse.down();
  await page.mouse.move(card.x + card.width / 2, card.y - 20, { steps: 4 });
  await page.mouse.move(to.x, to.y, { steps: 12 });
  if (drop) await page.mouse.up();
}
const rails = (page, x, y) => page.evaluate(([x, y]) => [...(window.preview.openRails().get(`${x},${y}`) || [])].sort().join(''), [x, y]);

test.beforeEach(async ({ page }) => {
  await page.goto(path);
  await expect(page.locator('#cash')).toHaveText('2,000');
});

test('a placed seat opens the rail on every belt edge it reaches, and selling closes it', async ({ page }) => {
  // The Glass room at (2,1)-(3,1) faces south onto the belt's top row.
  expect(await rails(page, 2, 2)).toBe('N');
  expect(await rails(page, 3, 2)).toBe('N');
  // The stool at (5,1) reaches the top-right turn from the north: only that half opens.
  expect(await rails(page, 5, 2)).toBe('N');
  const g = await at(page, 2, 1);
  await page.mouse.click(g.x, g.y);
  await page.locator('#sell').click();
  expect(await rails(page, 2, 2)).toBe('');
  await expect(page.locator('#cash')).toHaveText('2,420');
});

test('a stool from the palette faces the belt, and one that reaches no belt is still placed', async ({ page }) => {
  await page.locator('#build').click();
  await dragGood(page, 'stool', 5, 5);
  await expect(page.locator('#cash')).toHaveText('1,920');
  const placed = await page.evaluate(() => window.preview.items().find((i) => i.id === 'stool' && i.x === 5 && i.y === 5));
  expect(placed.dir).toBe('N');
  expect(await rails(page, 5, 4)).toBe('S');
  // Row 0 touches only the wall and the seats in row 1: nothing to reach, but
  // it is placed anyway (user, 2026-12-16).
  await dragGood(page, 'stool', 4, 0);
  await expect(page.locator('#cash')).toHaveText('1,840');
});

test('the overlay warns while a seat would leave a chair with no way in', async ({ page }) => {
  await page.locator('#build').click();
  // Clear the stool at (4,5); a booth at (4,5)-(6,5) then cuts the east corridor, so its
  // east chair's north side is cut off from the door and its south side is the plant.
  await page.evaluate(() => { const items = window.preview.items(); items.splice(items.findIndex((i) => i.id === 'stool' && i.x === 4 && i.y === 5), 1); });
  await dragGood(page, 'booth', 4, 5, { drop: false, wide: 3 });
  await expect(page.locator('#ghostTag')).toContainText('One chair can’t be reached');
  await page.mouse.up();
  const ways = await page.evaluate(() => { const it = window.preview.items().find((i) => i.id === 'booth' && i.x === 4); return window.preview.waysIn(it, window.preview.flood()).map((w) => w.length); });
  expect(ways).toEqual([1, 0]);
});

test('a party of two enters through one door: the far chair first, then its partner', async ({ page }) => {
  // Leave the Glass room as the only two-seat and close its east door with a crate.
  await page.evaluate(() => {
    const items = window.preview.items();
    items.splice(items.findIndex((i) => i.id === 'booth'), 1);
    items.push({ id: 'crate', x: 4, y: 1, dir: 'S' });
    window.preview.addParty(2);
  });
  await expect.poll(() => page.evaluate(() => window.preview.guests().filter((g) => g.seated).length), { timeout: 20000 }).toBeGreaterThan(0);
  const first = await page.evaluate(() => window.preview.guests().filter((g) => g.seated).map((g) => [g.task.chair, g.task.via.join('')]));
  expect(first).toEqual([[1, '01']]);
  await expect.poll(() => page.evaluate(() => window.preview.guests().filter((g) => g.seated).length), { timeout: 10000 }).toBe(2);
});

test('a seated guest eats only plates from tiles their chair reaches', async ({ page }) => {
  const reach = await page.evaluate(() => {
    const st = window.preview.items().find((i) => i.id === 'stool' && i.x === 4 && i.y === 5);
    return window.preview.chairsOf(st)[0].reach.sort().join('');
  });
  expect(reach).toBe('ENW');           // facing north: front, left and right, never behind
  await page.evaluate(() => window.preview.addParty(1));
  await expect.poll(() => page.evaluate(() => window.preview.guests().some((g) => g.plates > 0)), { timeout: 30000 }).toBe(true);
});
