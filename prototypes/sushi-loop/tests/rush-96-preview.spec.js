import { test, expect } from '@playwright/test';
// #96 kitchen rush preview: real touches on a narrow phone (design/rush-96-preview/).
const path = '/prototypes/sushi-loop/design/rush-96-preview/';
test.use({ viewport: { width: 360, height: 780 }, hasTouch: true });

const open = async (page, q = '') => {
  page.on('pageerror', e => { throw e; });
  await page.goto(path + q); await page.waitForFunction(() => window.rush, null, { timeout: 30000 });
};
const settled = page => expect(page.locator('.iris')).toHaveCount(0, { timeout: 5000 });
const kitchen = (page, key = '0,3') => page.frameLocator(`[data-kitchen="${key}"]`);
const tap = async (page, loc) => { const r = await loc.boundingBox(); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height / 2); };
const energy = (page, key = '0,3') => page.evaluate(k => window.rush.K[k].rush().energy, key);
const speedUp = page => page.evaluate(() => window.rush.speed(6));

test('dishes fill the bar, Rush starts on one tap, doubles the line and ends empty', async ({ page }) => {
  await open(page);
  const rush = kitchen(page).locator('#rush');
  await tap(page, rush);
  await expect(kitchen(page).locator('.callout')).toHaveText('Send out dishes to fill it');
  expect(await page.evaluate(() => window.rush.K['0,3'].running())).toBe(false);
  await expect(rush).toHaveClass(/ready/, { timeout: 30000 });
  await tap(page, rush);
  await expect(rush).toHaveClass(/ on /);
  const pace = await page.evaluate(() => { window.rush.speed(0); const k = window.rush.K['0,3'], a = k.state().tick; for (let i = 0; i < 180; i++) k.advance(.05); return k.state().tick - a; });
  expect(pace).toBeGreaterThanOrEqual(39); expect(pace).toBeLessThanOrEqual(41);     // 9 s at 2x, 0.45 s a tick
  expect(await energy(page)).toBe(0);
  await speedUp(page);
  await expect(rush).toHaveClass(/fill/);
  await expect.poll(() => energy(page)).toBeGreaterThan(0);
});

test('on the pier the bar fills, holds at full and shows the bubble; the bubble only goes in', async ({ page }) => {
  await open(page, '?state=ready');
  await expect(page.locator('[data-bubble=rush]')).toHaveCount(1);
  await speedUp(page);
  await expect(page.locator('[data-bubble=rush]')).toHaveCount(2, { timeout: 30000 });   // the other kitchen filled up from here
  await page.waitForTimeout(1500);
  expect([await energy(page), await energy(page, '2,2')]).toEqual([40, 40]);
  await page.evaluate(() => window.rush.speed(1));
  await tap(page, page.locator('.plot-hit[data-plot="0,3"]'));
  await expect(page.locator('.energy.ready')).toBeVisible();
  await expect(page.locator('#sheet button', { hasText: 'Rush' })).toHaveCount(0);
  await tap(page, page.locator('[data-bubble=rush][data-plot="0,3"]')); await settled(page);
  expect(await page.evaluate(() => [window.rush.inside(), window.rush.K['0,3'].running()])).toEqual(['0,3', false]);
  await tap(page, kitchen(page).locator('#rush'));
  await tap(page, kitchen(page).locator('#pier')); await settled(page);
  expect(await page.evaluate(() => window.rush.K['0,3'].running())).toBe(true);          // leaving doesn't stop it
  await expect(page.locator('.plot-heat')).toHaveCount(1);
  await expect(page.locator('[data-bubble=rush][data-plot="0,3"]')).toHaveCount(0);
});

test('an outlet tag leads to its pipe; with no pipe the bar stays still', async ({ page }) => {
  await open(page, '?state=empty');
  await tap(page, kitchen(page).locator('.outlet-tag')); await settled(page);
  await tap(page, page.locator('[data-act=unlink]'));
  await expect(page.locator('[data-bubble=pipe]')).toHaveCount(1);
  const before = await energy(page);
  await speedUp(page); await page.waitForTimeout(2000);
  expect(await energy(page)).toBe(before);
});
