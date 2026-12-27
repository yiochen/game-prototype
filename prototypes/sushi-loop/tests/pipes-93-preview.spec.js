import { test, expect } from '@playwright/test';
// #93 pipes preview: real touches on a narrow phone (design/pipes-93-preview/).
const path = '/prototypes/sushi-loop/design/pipes-93-preview/';
test.use({ viewport: { width: 360, height: 780 }, hasTouch: true });

const open = async (page, q = '') => { await page.goto(path + q); await page.waitForFunction(() => window.pipes); };
const plot = (page, k) => page.locator(`.plot-hit[data-plot="${k}"]`);
const tapAt = async (page, sel) => { const r = await page.locator(sel).boundingBox(); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height / 2); };
const outOf = (page, k, i) => page.evaluate(([k, i]) => window.pipes.state().rooms[k].outs[i].to, [k, i]);
const settled = page => expect(page.locator('.iris')).toHaveCount(0, { timeout: 5000 });

test('the first pipe: + bubble, green room with its price, one tap lays it, mastery rises', async ({ page }) => {
  await open(page, '?state=first');
  await tapAt(page, '[data-bubble=pipe]');
  await expect(page.locator('.price-tag')).toHaveText(['60']);
  await expect(page.locator('.select-ring.can')).toHaveCount(1);
  await plot(page, '2,3').tap();
  expect(await outOf(page, '2,2', 0)).toBe('2,3');
  await expect(page.locator('.pipe-row.out .locator')).toHaveCount(1);
  await expect(page.locator('.ui-tip')).toHaveText('Dishes sent down a pipe raise Mastery', { timeout: 9000 });
  await expect.poll(() => page.evaluate(() => window.pipes.state().mastery)).toBeGreaterThan(0);
  await expect(page.locator('[data-bubble=pipe]')).toHaveCount(0);
});

test('switching: full, now and free are shown; a paid pipe costs nothing; remove works', async ({ page }) => {
  await open(page);
  await plot(page, '2,2').tap();
  await page.locator('[data-act=link][data-outlet="1"]').tap();
  await expect(page.locator('.price-tag.can')).toHaveText(['Free', '120']);
  await expect(page.locator('.price-tag', { hasText: 'Full' })).toHaveCount(1);
  await plot(page, '2,3').tap();
  await expect(page.locator('.ui-tip')).toHaveText('No free inlet');
  await plot(page, '0,3').tap();
  await expect(page.locator('.ui-tip')).toHaveText('Pipes run into guest rooms');
  await plot(page, '1,2').tap();
  expect(await outOf(page, '2,2', 1)).toBe('1,2');
  await page.locator('[data-act=link][data-outlet="1"]').tap();
  await expect(page.locator('.price-tag.now')).toHaveText('Now');
  await page.locator('[data-act=unlink]').tap();
  expect(await outOf(page, '2,2', 1)).toBe(null);
});

test('a dropping room warns, names the inlet, and a chained pipe stops it', async ({ page }) => {
  await open(page);
  await expect(page.locator('[data-bubble=drops][data-plot="2,3"]')).toBeVisible({ timeout: 15000 });
  await plot(page, '2,2').tap();                                   // the bubble leaves the room above it tappable
  await expect(plot(page, '2,2')).toHaveAttribute('aria-pressed', 'true');
  { const r = await plot(page, '2,3').boundingBox(); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .85); }
  await expect(page.locator('.pipe-row.lost')).toHaveCount(1);
  await page.locator('[data-act=link]').tap();
  await plot(page, '3,3').tap();
  await page.locator('#fast').click();
  await expect(page.locator('[data-bubble=drops]')).toHaveCount(0, { timeout: 20000 });
});

test('too little cash: a red price, and the tap says so', async ({ page }) => {
  await open(page, '?state=short');
  await plot(page, '2,2').tap();
  await page.locator('[data-act=link][data-outlet="1"]').tap();
  await expect(page.locator('.price-tag.short')).toHaveText('120');
  await plot(page, '3,3').tap();
  await expect(page.locator('.ui-tip')).toHaveText('Not enough cash');
  expect(await outOf(page, '2,2', 1)).toBe(null);
});

test('an outlet tag inside a kitchen returns to the pier in link mode for that outlet', async ({ page }) => {
  await open(page);
  await plot(page, '2,2').tap();
  await page.locator('[data-act=enter]').tap(); await settled(page);
  await expect(page.locator('.outlet-tag')).toHaveCount(2);
  for (const r of await page.locator('.outlet-tag').all()) { const b = await r.boundingBox(); expect(b.height).toBeGreaterThanOrEqual(44); expect(b.x).toBeGreaterThanOrEqual(0); expect(b.x + b.width).toBeLessThanOrEqual(360); }
  await page.locator('.outlet-tag[data-outlet="1"]').tap(); await settled(page);
  expect(await page.evaluate(() => window.pipes.linking())).toEqual({ from: '2,2', outlet: 1 });
  await page.locator('[data-act=cancel]').tap();
  await expect(page.locator('.price-tag')).toHaveCount(0);
});
