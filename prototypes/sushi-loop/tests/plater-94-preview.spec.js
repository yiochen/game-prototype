import { test, expect } from '@playwright/test';
// #94 Plater preview: real touches on a phone (design/plater-94-preview/).
const path = '/prototypes/sushi-loop/design/plater-94-preview/?fresh';
test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
test.beforeEach(async ({ page }) => { errors.length = 0; page.on('pageerror', (e) => errors.push(e.message)); await page.goto(path); await page.waitForFunction(() => window.kitchen); });
test.afterEach(() => expect(errors).toEqual([]));
const at = (page, k) => page.evaluate((k) => { const s = window.kitchen, p = s.at(typeof k === 'number' ? s.state().connectors[k] : k), r = document.getElementById('view').getBoundingClientRect(), z = r.width / 390; return { x: r.left + p.x * z, y: r.top + (p.y - 14) * z, z }; }, k);
const tap = async (page, k) => { const p = await at(page, k); await page.touchscreen.tap(p.x, p.y); };
const state = (page) => page.evaluate(() => window.kitchen.state());
const review = (page, id) => page.evaluate((id) => document.getElementById(id).click(), id);
const press = async (page, id) => { const r = await page.locator(id).boundingBox(); await page.touchscreen.tap(r.x + r.width / 2, r.y + r.height / 2); };
async function drag(page, from, to) {
  const cdp = await page.context().newCDPSession(page), send = (type, p) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: p ? [{ x: p.x, y: p.y }] : [] });
  await send('touchStart', from);
  for (let i = 1; i <= 10; i++) { await send('touchMove', { x: from.x + (to.x - from.x) * i / 10, y: from.y + (to.y - from.y) * i / 10 }); await page.waitForTimeout(16); }
  await send('touchEnd');
}

test('the first plated dish is announced with its price jump and goes in the log', async ({ page }) => {
  await expect(page.locator('#news')).toBeVisible({ timeout: 15000 });
  await expect(page.locator('#newsName')).toHaveText('Salmon nigiri');
  await expect(page.locator('#newsPrice')).toHaveText(/3.*12/);
  await expect(page.locator('#news')).toBeHidden({ timeout: 8000 });
  await expect(page.locator('#log')).toHaveClass(/dot/);
  await press(page, '#log');
  await expect(page.locator('#dishes li:not(.unknown)')).toHaveCount(1);
  await press(page, '#bookX');
  await expect(page.locator('#veil')).toBeHidden();
  await expect(page.locator('#log')).not.toHaveClass(/dot/);
});

test('tapping the Plater opens its plates; a level needs mastery, then pays', async ({ page }) => {
  await review(page, 'rich');
  await tap(page, '1,4');
  await expect(page.locator('#plater')).toBeVisible();
  await expect(page.locator('#ladder li')).toHaveCount(6);
  await press(page, '#buyPlate');
  expect((await state(page)).machines['1,4'].level).toBe(0);
  await review(page, 'masteryUp');
  await expect(page.locator('#mastery')).toBeHidden();
  await press(page, '#buyPlate');
  await expect.poll(async () => (await state(page)).machines['1,4'].level).toBe(1);
  await expect(page.locator('#ladder .now')).toContainText('Yellow');
  await press(page, '#platerX');
  await expect(page.locator('#plater')).toBeHidden();
});

test('a Plater dragged onto the paper line plates it; Sell refunds it', async ({ page }) => {
  await review(page, 'spicy'); await review(page, 'rich');
  await page.locator('#build').tap();
  const r = await page.locator('[data-machine=plater]').boundingBox(), to = await at(page, '2,5');
  await drag(page, { x: r.x + r.width / 2, y: r.y + r.height / 2 }, { x: to.x, y: to.y + 14 * to.z });
  const s = await state(page); expect(s.machines['2,5']).toMatchObject({ id: 'plater', level: 0 });
  await expect(page.locator('#upgrade')).toBeVisible(); await expect(page.locator('#turn')).toBeHidden();
  await expect.poll(async () => (await state(page)).book, { timeout: 20000 }).toEqual({ spicy: 0 });
  await page.locator('#sell').tap();
  expect((await state(page)).machines['2,5']).toBeUndefined();
});

test('a first catch puts its ingredient in the inlet picker, with a new dot', async ({ page }) => {
  await tap(page, 0);
  await expect(page.locator('.pick.locked')).toHaveCount(3);
  await page.locator('.pick.locked').first().tap();
  await expect(page.locator('.callout')).toHaveText('Catch it on a dive first');
  await page.selectOption('#catches', 'eel');
  await expect(page.locator('#award')).toBeVisible();
  await press(page, '#awardOk');
  await tap(page, 0);
  await expect(page.locator('.pick .ui-new')).toHaveCount(1);
  await page.locator('[data-item=eel]').tap();
  expect((await state(page)).connectors[0].item).toBe('eel');
});
