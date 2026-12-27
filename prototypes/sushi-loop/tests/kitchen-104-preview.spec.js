import { test, expect } from '@playwright/test';
// #104-#106 stations preview: real touches on a phone (design/kitchen-104-preview/).
const path = '/prototypes/sushi-loop/design/kitchen-104-preview/?fresh';
test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
test.beforeEach(async ({ page }) => { errors.length = 0; page.on('pageerror', (e) => errors.push(e.message)); await page.goto(path); await page.waitForFunction(() => window.kitchen); await review(page, 'rich'); });
test.afterEach(() => expect(errors).toEqual([]));
const at = (page, k) => page.evaluate((k) => { const p = window.kitchen.at(k), r = document.getElementById('view').getBoundingClientRect(), z = r.width / 390; return { x: r.left + p.x * z, y: r.top + (p.y - 14) * z, z }; }, k);
const floor = async (page, k) => { const p = await at(page, k); return { x: p.x, y: p.y + 14 * p.z }; };
const tap = async (page, k) => { const p = await at(page, k); await page.touchscreen.tap(p.x, p.y); };
const state = (page) => page.evaluate(() => window.kitchen.state());
const review = (page, id) => page.evaluate((id) => document.getElementById(id).click(), id);
async function drag(page, from, to) {
  const cdp = await page.context().newCDPSession(page), send = (type, p) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: p ? [{ x: p.x, y: p.y }] : [] });
  await send('touchStart', from);
  for (let i = 1; i <= 10; i++) { await send('touchMove', { x: from.x + (to.x - from.x) * i / 10, y: from.y + (to.y - from.y) * i / 10 }); await page.waitForTimeout(16); }
  await send('touchEnd');
}
const card = async (page, id) => { await page.locator(`[data-machine=${id}]`).scrollIntoViewIfNeeded(); await page.waitForTimeout(100); const r = await page.locator(`[data-machine=${id}]`).boundingBox(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; };
const recipe = async (page) => { return page.evaluate(() => Object.values(window.kitchen.state().plates).map((p) => window.kitchen.E.recipeOf(p.on)).filter(Boolean)); };

test('a sideways swipe scrolls the machines and lifts none', async ({ page }) => {
  await page.locator('#build').tap();
  const from = await card(page, 'bin');
  await drag(page, from, { x: from.x - 140, y: from.y - 4 });
  await expect.poll(() => page.evaluate(() => document.querySelector('.goods').scrollLeft)).toBeGreaterThan(40);
  expect(await page.evaluate(() => window.kitchen.dragging())).toBeNull();
  expect(Object.keys((await state(page)).machines).length).toBe(2);
});

test('a Press dragged onto the corner of the dish line presses tuna', async ({ page }) => {
  await page.evaluate(() => window.kitchen.dish('tuna'));
  await review(page, 'rich');
  await page.locator('#build').tap();
  await drag(page, await card(page, 'press'), await floor(page, '3,5'));
  const s = await state(page);
  expect(s.machines['3,5']).toMatchObject({ id: 'press', axis: 'ES' });
  expect(s.belts['3,5']).toMatchObject({ ins: ['N'], outs: ['W'] });
  await expect(page.locator('#turn')).toBeVisible();
  await expect.poll(() => recipe(page), { timeout: 20000 }).toContain('oshi');
});

test('moving the Sear from the dish line to the salmon line stops the ruin', async ({ page }) => {
  await review(page, 'searedLate');
  const before = (await state(page)).earned;
  await page.waitForTimeout(3000);
  expect((await state(page)).earned).toBe(before);
  await page.locator('#build').tap();
  await drag(page, await at(page, '3,5'), await at(page, '1,2'));
  expect((await state(page)).machines['1,2'].id).toBe('sear');
  await expect.poll(() => recipe(page), { timeout: 20000 }).toContain('seared');
});

test('belt is tapped through a Wasabi station; it turns, sells for its price', async ({ page }) => {
  await review(page, 'clearRoom'); await review(page, 'rich');
  await page.locator('#build').tap();
  const cash = (await state(page)).cash;
  await drag(page, await card(page, 'wasabi'), await floor(page, '2,2'));
  await expect(page.locator('#turn')).toBeHidden();
  await tap(page, '5,5');
  for (const k of ['0,2', '1,2', '2,2']) await tap(page, k);
  expect((await state(page)).belts['2,2'].ins).toEqual(['W']);
  await tap(page, '2,2'); await tap(page, '2,3');
  expect((await state(page)).belts['2,2'].outs).toEqual(['S']);
  await tap(page, '5,5'); await tap(page, '2,2');
  await page.locator('#sell').tap();
  const s = await state(page); expect(s.machines).toEqual({}); expect(s.cash).toBe(cash);
});
