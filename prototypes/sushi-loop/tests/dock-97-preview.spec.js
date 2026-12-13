import { test, expect } from '@playwright/test';
// #97 dock on the shore preview: real touches on a narrow phone (design/dock-97-preview/).
const path = '/prototypes/sushi-loop/design/dock-97-preview/?size=fill';
test.use({ viewport: { width: 360, height: 740 }, hasTouch: true });

const box = (page, sel) => page.locator(sel).boundingBox();
const tapAt = async (page, sel, fy = .5) => { const r = await box(page, sel); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * fy); };
const settled = page => expect(page.locator('.iris')).toHaveCount(0, { timeout: 4000 });
const dock = '.plot-hit[data-plot="dock"]', workshop = '.plot-hit[data-plot="workshop"]';

test.beforeEach(async ({ page }) => { await page.goto(path); await expect(page.locator('.plot-hit')).toHaveCount(22); });

test('the dock and the Workshop stand on the shore, off the grid; all 20 plots are plots', async ({ page }) => {
  const sea = await box(page, '.sea');
  for (const sel of [dock, workshop]) {
    const r = await box(page, sel);
    expect(r.y + r.height, sel).toBeGreaterThan(sea.y + 20);          // reaches out over the water
    expect(Math.min(r.width, r.height), sel).toBeGreaterThanOrEqual(44);
  }
  await tapAt(page, '.plot-hit[data-plot="3,3"]', .3);
  await expect(page.locator('#sheet [data-act=open]')).toHaveCount(1);   // the old dock plot is an ordinary locked plot
});

test('the quick trip spends the charge, so the dive waits for the recharge', async ({ page }) => {
  await tapAt(page, '.bubble[data-bubble=trip]');
  await expect(page.locator('#salvage')).toHaveText('98');
  await expect(page.locator('.bubble[data-bubble=trip]')).toHaveCount(0);
  await expect(page.locator('.charge-tag')).toBeVisible();
  await tapAt(page, dock, .7);
  await expect(page.locator('#sheet [data-act=enter]')).toHaveAttribute('aria-disabled', 'true');
  await expect(page.locator('#sheet [data-act=trip]')).toHaveAttribute('aria-disabled', 'true');
  await page.locator('#sheet [data-act=enter]').dispatchEvent('click');
  await expect(page.locator('.callout')).toHaveText('The submarine is charging');
  await expect(page.locator('#room-view')).toBeHidden();
});

test('the dive spends the charge, pays in full and returns to the grid, so the trip waits', async ({ page }) => {
  await tapAt(page, dock, .7);
  await page.locator('#sheet [data-act=enter]').click();
  await expect(page.locator('#room-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await tapAt(page, '[data-dive=start]');
  await tapAt(page, '[data-dive=home]');
  await expect(page.locator('#grid-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await expect(page.locator('#cash')).toHaveText('12,580');
  await expect(page.locator('#salvage')).toHaveText('120');
  await expect(page.locator(`${dock}`)).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('.bubble[data-bubble=trip]')).toHaveCount(0);
  await expect(page.locator('#sheet [data-act=trip]')).toHaveAttribute('aria-disabled', 'true');
});

test('the Workshop opens through the iris and system Back returns to the grid', async ({ page }) => {
  const r = await box(page, workshop);
  await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .7);
  await page.waitForTimeout(60);
  await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .7);
  await expect(page.locator('#room-view img[alt^=Workshop]')).toBeVisible({ timeout: 4000 }); await settled(page);
  await page.goBack();
  await expect(page.locator('#grid-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await expect(page.locator(workshop)).toHaveAttribute('aria-pressed', 'true');
});

test('the charge refills over time and the trip bubble returns', async ({ page }) => {
  await page.goto(path + '&charge=2');
  await expect(page.locator('.charge-tag')).toBeVisible();
  await expect(page.locator('.bubble[data-bubble=trip]')).toBeVisible({ timeout: 4000 });
  await expect(page.locator('.charge-tag')).toHaveCount(0);
});

test('arrow keys reach the shore from the shore row', async ({ page }) => {
  await tapAt(page, '.plot-hit[data-plot="2,3"]', .3);
  await page.keyboard.press('ArrowDown');
  await expect(page.locator(dock)).toHaveAttribute('aria-pressed', 'true');
  await page.keyboard.press('ArrowRight');
  await expect(page.locator(workshop)).toHaveAttribute('aria-pressed', 'true');
  await page.keyboard.press('ArrowUp');
  await expect(page.locator('.plot-hit[data-plot="4,3"]')).toHaveAttribute('aria-pressed', 'true');
});
