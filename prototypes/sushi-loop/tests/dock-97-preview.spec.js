import { test, expect } from '@playwright/test';
// #97 Workshop on the shore preview: real touches on a narrow phone (design/dock-97-preview/).
const path = '/prototypes/sushi-loop/design/dock-97-preview/?size=fill';
test.use({ viewport: { width: 360, height: 740 }, hasTouch: true });

const box = (page, sel) => page.locator(sel).boundingBox();
const tapAt = async (page, sel, fy = .5) => { const r = await box(page, sel); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height * fy); };
const settled = page => expect(page.locator('.iris')).toHaveCount(0, { timeout: 4000 });
const sub = '.plot-hit[data-plot="sub"]', workshop = '.plot-hit[data-plot="workshop"]';

test('the Workshop stands on the shore under the rightmost column; all 20 plots are plots', async ({ page }) => {
  await page.goto(path);
  await expect(page.locator('.plot-hit')).toHaveCount(22);
  const ws = await box(page, workshop), col = await box(page, '.plot-hit[data-plot="4,3"]'), sea = await box(page, '.sea');
  expect(Math.abs((ws.x + ws.width * (2.55 / 4.2)) - (col.x + col.width / 2))).toBeLessThan(3);   // deck centre under the column
  expect(ws.y + ws.height).toBeGreaterThan(sea.y + 40);
  for (const sel of [workshop, sub]) expect(Math.min((await box(page, sel)).width, (await box(page, sel)).height), sel).toBeGreaterThanOrEqual(44);
  await tapAt(page, '.plot-hit[data-plot="3,3"]', .3);
  await expect(page.locator('#sheet [data-act=open]')).toHaveCount(1);   // the old dock plot is an ordinary locked plot
});

test('one unlock lights the Workshop and raises the submarine, which can then be tapped', async ({ page }) => {
  await page.goto(path + '&state=new');
  await expect(page.locator('.plot-hit')).toHaveCount(21);                 // the submerged submarine has no target
  await expect(page.locator('.sprite.sub')).toHaveClass(/submerged/);
  await expect(page.locator('.sprite.lit')).toHaveCount(0);
  await tapAt(page, workshop, .6);
  await expect(page.getByRole('dialog', { name: 'Workshop' })).toBeVisible();
  await page.locator('#sheet [data-act=unlock]').click();
  await expect(page.locator('#cash')).toHaveText('20');
  await expect(page.locator('.sprite.lit')).toHaveCount(1);
  await expect(page.locator('.sprite.sub')).toHaveClass(/emerging/);
  await expect(page.locator('.sprite.sub')).toHaveClass(/afloat/, { timeout: 4000 });
  await expect(page.locator('.ws-fx .sparks')).toHaveCount(2);
  await expect(page.locator('.bubble[data-bubble=trip]')).toBeVisible();
  const hit = await box(page, sub);
  await page.waitForTimeout(700);                                                       // the bubble's pop-in settles
  const bub = await box(page, '.bubble[data-bubble=trip]');
  expect(Math.abs(bub.x + bub.width / 2 - (hit.x + hit.width / 2))).toBeLessThan(2);   // right over the submarine
  expect(bub.y + bub.height).toBeLessThanOrEqual(hit.y + 1);                           // and clear of its target
  expect(Math.min(hit.width, hit.height)).toBeGreaterThanOrEqual(48);
  await tapAt(page, sub, .7);
  await expect(page.locator('#sheet [data-act=enter]')).toHaveText('Dive');
  await expect(page.locator('#sheet .sheet-title')).toHaveText('Expedition');
});

test('the quick trip spends the charge, so the dive waits for the recharge', async ({ page }) => {
  await page.goto(path);
  await tapAt(page, '.bubble[data-bubble=trip]');
  await expect(page.locator('#salvage')).toHaveText('98');
  await expect(page.locator('.bubble[data-bubble=trip]')).toHaveCount(0);
  await expect(page.locator('.charge-tag')).toBeVisible();
  await tapAt(page, sub, .7);
  const meter = page.getByRole('progressbar', { name: 'Submarine charging' });
  await expect(meter).toBeVisible();                                       // a bar, not a Charged chip or live buttons
  await expect(page.locator('#sheet .acts')).toBeHidden();
  await expect(page.locator('#sheet .ui-chip')).toHaveCount(0);
  const charging = await box(page, '#sheet');
  await page.evaluate(() => window.__charge?.(0));
  await expect(page.locator('#sheet [data-act=enter]')).toBeVisible();     // charged: the buttons return
  const ready = await box(page, '#sheet');
  expect(Math.abs(ready.height - charging.height)).toBeLessThan(1);        // with no height jump
  expect(Math.abs(ready.y - charging.y)).toBeLessThan(1);
});

test('the dive spends the charge, pays in full and returns to the grid, so the trip waits', async ({ page }) => {
  await page.goto(path);
  await tapAt(page, sub, .7);
  await page.locator('#sheet [data-act=enter]').click();
  await expect(page.locator('#room-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await tapAt(page, '[data-dive=start]');
  await tapAt(page, '[data-dive=home]');
  await expect(page.locator('#grid-view')).toBeVisible({ timeout: 4000 }); await settled(page);
  await expect(page.locator('#cash')).toHaveText('12,580');
  await expect(page.locator('#salvage')).toHaveText('120');
  await expect(page.locator(sub)).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('.bubble[data-bubble=trip]')).toHaveCount(0);
  await expect(page.locator('#sheet [data-act=trip]')).toHaveAttribute('aria-disabled', 'true');
});

test('the Workshop opens through the iris and system Back returns to the grid', async ({ page }) => {
  await page.goto(path);
  const r = await box(page, workshop);
  await page.touchscreen.tap(r.x + r.width * .7, r.y + r.height * .6);
  await page.waitForTimeout(60);
  await page.touchscreen.tap(r.x + r.width * .7, r.y + r.height * .6);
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
  await page.goto(path);
  await tapAt(page, '.plot-hit[data-plot="2,3"]', .3);
  await page.keyboard.press('ArrowDown');
  await expect(page.locator(sub)).toHaveAttribute('aria-pressed', 'true');
  await page.keyboard.press('ArrowRight');
  await expect(page.locator(workshop)).toHaveAttribute('aria-pressed', 'true');
  await page.keyboard.press('ArrowUp');
  await expect(page.locator('.plot-hit[data-plot="4,3"]')).toHaveAttribute('aria-pressed', 'true');
});
