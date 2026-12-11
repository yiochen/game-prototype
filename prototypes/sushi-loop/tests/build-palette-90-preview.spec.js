import { test, expect } from '@playwright/test';
// #90 build palette preview (design/build-palette-90-preview/): pieces are bought as they
// are placed from the palette, sold for a full refund, and floor paint is paid per tile.
// There is no Edit mode: the room runs while you build, any layout is allowed, and
// guests who are stuck panic until you carry them. `calm` stops arrivals, so the specs
// add guests themselves through the page's test hook.
const path = '/prototypes/sushi-loop/design/build-palette-90-preview/?fresh&calm';
test.use({ viewport: { width: 600, height: 960 } });

const CELL = 390 / 7.84, OX = 0.42 * CELL, OY = 3.1 * CELL;
// Page point of a room tile's centre; `lift` aims the finger below it, as a drag does.
async function at(page, x, y, lift = 0) {
  const r = await page.locator('#phone').boundingBox(), k = r.width / 390;
  return { x: r.x + (OX + (x + 0.5) * CELL) * k, y: r.y + (OY + (y + 0.5 + lift) * CELL) * k };
}
async function dragGood(page, id, x, y) {
  await page.locator(`.good[data-good=${id}]`).scrollIntoViewIfNeeded();   // the band scrolls sideways
  const card = await page.locator(`.good[data-good=${id}]`).boundingBox();
  const to = await at(page, x, y, 0.7);
  await page.mouse.move(card.x + card.width / 2, card.y + 30);
  await page.mouse.down();
  await page.mouse.move(card.x + card.width / 2, card.y - 20, { steps: 4 });   // upward: lifts the piece
  await page.mouse.move(to.x, to.y, { steps: 12 });
  await page.mouse.up();
}
const cash = page => page.locator('#cash');
const items = page => page.evaluate(() => JSON.parse(localStorage.getItem('sushi-loop-build-palette-90-v1') || '{"items":[]}').items.length);

async function carry(page, from, to) {          // tap a guest's body to select them, then drag them
  await page.mouse.click(from.x, from.y - 22);
  await page.mouse.move(from.x, from.y - 22); await page.mouse.down();
  await page.mouse.move(to.x, to.y, { steps: 12 });
  await page.mouse.up();
}
const guest = (page, i = 0) => page.evaluate((i) => { const q = window.preview.guests()[i]; return q && { state: q.state, x: Math.round(q.x), y: Math.round(q.y), bubble: q.bubble || null }; }, i);
// A guest seated on the stool at (x, y), with `eat` seconds of meal left.
const seated = (page, x, y, eat = 60) => page.evaluate(([x, y, eat]) => { const st = window.preview.items().find((i) => i.x === x && i.y === y); const q = window.preview.addGuest(); window.preview.seatGuest(q, st); q.eatLeft = eat; }, [x, y, eat]);

test.beforeEach(async ({ page }) => {
  await page.goto(path); await expect(cash(page)).toHaveText('600');
  await page.click('#build');                                 // fold out the palette; the room keeps running
  await expect(page.locator('#palette')).toBeVisible();
});

test('a piece is bought when it is placed beside the belt', async ({ page }) => {
  await dragGood(page, 'stool', 3, 1);
  await expect(cash(page)).toHaveText('520');
  expect(await items(page)).toBe(5);
  await expect(page.locator('.good[data-good=stool] .ui-chip')).not.toHaveClass(/short/);
});

test('refused drops buy nothing and say why', async ({ page }) => {
  await dragGood(page, 'crate', 3, 2);                        // the belt
  await expect(page.locator('.callout')).toHaveText('The belt runs here');
  await dragGood(page, 'stool', 6, 0);                        // away from the belt
  await expect(page.locator('.callout')).toHaveText('A stool must touch the belt');
  await dragGood(page, 'barrel', 3, 6);                       // the doorstep
  await expect(page.locator('.callout')).toHaveText('Keep the doorway clear');
  await expect(cash(page)).toHaveText('600');
});

test('a piece may block the way: guests are not protected by refusals', async ({ page }) => {
  await dragGood(page, 'barrel', 6, 1);                       // the only way round to the top stools
  await expect(cash(page)).toHaveText('440');
});

test('a guest with no way out panics, and carrying them out rescues them', async ({ page }) => {
  await dragGood(page, 'barrel', 6, 3);                       // cuts the top of the room off from the door
  await expect(cash(page)).toHaveText('440');
  await seated(page, 5, 1, 0.2);                              // finishes, pays and wants to leave
  await expect.poll(() => guest(page)).toMatchObject({ state: 'trapped', bubble: 'panic' });
  await expect(cash(page)).toHaveText('454');
  await carry(page, await at(page, 5, 1), await at(page, 3, 5, 0.7));
  await expect.poll(async () => (await guest(page))?.state ?? 'gone').toMatch(/leaving|out|gone/);
});

test('an arriving guest who cannot reach a free stool waits puzzled, then leaves', async ({ page }) => {
  await dragGood(page, 'barrel', 6, 3);
  await seated(page, 2, 5); await seated(page, 4, 5);         // the reachable stools are taken
  await page.click('#guest');
  await expect.poll(() => guest(page, 2), { timeout: 4000 }).toMatchObject({ state: 'waiting', bubble: 'puzzled' });
  await expect.poll(async () => (await guest(page, 2))?.state ?? 'gone', { timeout: 8000 }).toMatch(/leaving|out|gone/);
});

test('an occupied stool moves with its guest, and selling it stands them up', async ({ page }) => {
  await seated(page, 1, 1);
  const p = await at(page, 1, 1);
  await page.mouse.click(p.x, p.y + 8);                       // the first tap selects the guest
  await expect(page.locator('#actions')).toBeHidden();
  await page.mouse.click(p.x, p.y + 8);                       // tapping again selects their stool
  await expect(page.locator('#actions')).toBeVisible();
  await page.mouse.move(p.x, p.y + 8); await page.mouse.down();
  const to = await at(page, 3, 1, 0.7);
  await page.mouse.move(to.x, to.y, { steps: 10 }); await page.mouse.up();
  await expect.poll(() => guest(page)).toMatchObject({ state: 'seated', x: 3, y: 1 });
  await page.click('#sell');
  await expect(cash(page)).toHaveText('680');
  await expect.poll(() => guest(page), { timeout: 6000 }).toMatchObject({ state: 'seated', x: 5, y: 1 });   // walks to the next free stool
});

test('an unselected guest is not picked up by a drag', async ({ page }) => {
  await seated(page, 1, 1);
  const p = await at(page, 1, 1), to = await at(page, 3, 5, 0.7);
  await page.mouse.move(p.x, p.y - 22); await page.mouse.down();
  await page.mouse.move(to.x, to.y, { steps: 10 }); await page.mouse.up();
  await expect.poll(() => guest(page)).toMatchObject({ state: 'seated', x: 1, y: 1 });
});

test('a carried guest sits on the free stool they are dropped on', async ({ page }) => {
  await page.click('#guest');
  await expect.poll(() => guest(page)).toMatchObject({ state: 'toSeat' });
  await page.waitForTimeout(400);
  const g = await page.evaluate(() => { const q = window.preview.guests()[0]; return { x: q.x, y: q.y }; });
  const r = await page.locator('#phone').boundingBox(), k = r.width / 390;
  const from = { x: r.x + (OX + (g.x + 0.5) * CELL) * k, y: r.y + (OY + (g.y + 0.5) * CELL) * k };
  await carry(page, from, await at(page, 5, 1, 0.7));
  await expect.poll(() => guest(page)).toMatchObject({ state: 'seated', x: 5, y: 1 });
});

test('a piece cannot land on a standing guest', async ({ page }) => {
  await page.evaluate(() => { const q = window.preview.addGuest({ x: 6, y: 5, state: 'trapped', path: null }); q.retry = 99; });
  await dragGood(page, 'crate', 6, 5);
  await expect(page.locator('.callout')).toHaveText('A guest is standing here');
  await expect(cash(page)).toHaveText('600');
});

test('a piece that costs too much does not lift', async ({ page }) => {
  await page.click('#poor');
  await expect(cash(page)).toHaveText('60');
  await expect(page.locator('.good[data-good=plant] .ui-chip')).toHaveClass(/short/);
  await dragGood(page, 'plant', 6, 0);
  await expect(page.locator('.callout')).toHaveText('Need $120 more');
  await expect(cash(page)).toHaveText('60');
});

test('one tip jar per room; selling refunds it in full', async ({ page }) => {
  await dragGood(page, 'jar', 3, 1);
  await expect(cash(page)).toHaveText('350');
  await expect(page.locator('.good[data-good=jar] .ui-chip')).toHaveText('Placed');
  const p = await at(page, 3, 1);
  await page.mouse.click(p.x, p.y);
  await expect(page.locator('#actions')).toBeVisible();
  await page.click('#sell');
  await expect(cash(page)).toHaveText('600');
  await expect(page.locator('.good[data-good=jar] .ui-chip')).toHaveText(/250/);
});

test('a placed piece moves for free', async ({ page }) => {
  const from = await at(page, 1, 1), to = await at(page, 3, 1, 0.7);
  await page.mouse.move(from.x, from.y); await page.mouse.down();
  await page.mouse.move(to.x, to.y, { steps: 10 });
  await page.mouse.up();
  await expect(cash(page)).toHaveText('600');
  const stools = await page.evaluate(() => JSON.parse(localStorage.getItem('sushi-loop-build-palette-90-v1')).items.map(i => `${i.x},${i.y}`));
  expect(stools).toContain('3,1');
  expect(stools).not.toContain('1,1');
});

test('floor paint costs its price for each tile it changes', async ({ page }) => {
  await page.click('[data-tab=floor]');
  await expect(page.locator('#instruction')).toHaveText('select a tile pattern');
  await page.click('.good[data-floor=linen]');
  await expect(page.locator('#instruction')).toHaveText('paint the floor');
  const a = await at(page, 0, 0), b = await at(page, 6, 0);
  await page.mouse.move(a.x, a.y); await page.mouse.down();
  await page.mouse.move(b.x, b.y, { steps: 3 });            // sparse samples still paint every tile
  await page.mouse.up();
  await expect(cash(page)).toHaveText(String(600 - 7 * 5));
  await page.mouse.move(a.x, a.y); await page.mouse.down(); await page.mouse.up();   // same pattern: free
  await expect(cash(page)).toHaveText(String(600 - 7 * 5));
  await page.click('#brushX');
  await expect(page.locator('#instruction')).toHaveText('select a tile pattern');
});
