import { test, expect } from '@playwright/test';
// #88 grid home preview: real touches on a narrow phone (design/room-grid-88-preview/).
const path = '/prototypes/sushi-loop/design/room-grid-88-preview/?size=fill';
test.use({ viewport: { width: 360, height: 740 }, hasTouch: true });

const box = (page, sel) => page.locator(sel).boundingBox();
const tapAt = async (page, sel, fy = .5) => { const r = await box(page, sel); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * fy); };
const sheetOpen = page => page.locator('#sheet').evaluate(e => !e.classList.contains('hidden'));
// the iris blocks input until it has fully reopened
const settled = page => expect(page.locator('.iris')).toHaveCount(0, { timeout: 4000 });
const selected = (page, key) => page.locator(`.plot-hit[data-plot="${key}"]`).getAttribute('aria-pressed');

test.beforeEach(async ({ page }) => { await page.goto(path); await expect(page.locator('.plot-hit')).toHaveCount(20); });

test('every bubble, plot and HUD button is at least 44 px', async ({ page }) => {
  for (const sel of ['.bubble', '.plot-hit', '.ui-hud.icon']) {
    const sizes = await page.locator(sel).evaluateAll(els => els.map(e => { const r = e.getBoundingClientRect(); return Math.min(r.width, r.height); }));
    expect(Math.min(...sizes), sel).toBeGreaterThanOrEqual(43.9);
  }
});

test('bubbles collect notes and run the quick trip', async ({ page }) => {
  await tapAt(page, '.bubble[data-bubble=notes]');
  await expect(page.locator('#cash')).toHaveText('12,424');
  await expect(page.locator('.bubble[data-bubble=notes]')).toHaveCount(0);
  await tapAt(page, '.bubble[data-bubble=trip]');
  await expect(page.locator('#salvage')).toHaveText('98');
});

test('a tap opens the sheet and the sea closes it', async ({ page }) => {
  await tapAt(page, '.plot-hit[data-plot="2,2"]', .3);
  expect(await sheetOpen(page)).toBe(true);
  const sea = await box(page, '.sea');
  await page.touchscreen.tap(180, sea.y + 18);
  expect(await sheetOpen(page)).toBe(false);
});

test('a double tap enters through the iris; ‹ Pier and system Back return with the room selected', async ({ page }) => {
  const r = await box(page, '.plot-hit[data-plot="1,2"]');
  await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .3);
  await page.waitForTimeout(60);
  await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .3);
  await expect(page.locator('#room-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await tapAt(page, '.back');
  await expect(page.locator('#grid-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await expect.poll(() => selected(page, '1,2')).toBe('true');
  await page.locator('#sheet [data-act=enter]').click();
  await expect(page.locator('#room-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await page.goBack();
  await expect(page.locator('#grid-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await expect.poll(() => selected(page, '1,2')).toBe('true');
});

test('a locked plot opens beside the pier and explains itself elsewhere', async ({ page }) => {
  await tapAt(page, '.plot-hit[data-plot="3,1"]', .3);
  await page.locator('#sheet [data-act=open]').dispatchEvent('click');
  await expect(page.locator('.plot-sprite').nth(8)).toHaveAttribute('src', /trash/);
  await tapAt(page, '.plot-hit[data-plot="0,0"]', .3);
  await page.locator('#sheet [data-act=open]').dispatchEvent('click');
  await expect(page.locator('.callout')).toHaveText('Open a plot next to the pier first');
  await page.keyboard.press('Escape');
  expect(await sheetOpen(page)).toBe(false);
  expect(await page.evaluate(() => document.activeElement?.dataset?.plot)).toBe('0,0');
});
