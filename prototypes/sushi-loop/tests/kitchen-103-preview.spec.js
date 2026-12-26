import { test, expect } from '@playwright/test';
// #103 Bin preview: real touches on a phone (design/kitchen-103-preview/).
const path = '/prototypes/sushi-loop/design/kitchen-103-preview/?fresh';
test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
test.beforeEach(async ({ page }) => { errors.length = 0; page.on('pageerror', (e) => errors.push(e.message)); await page.goto(path); await page.waitForFunction(() => window.kitchen); });
test.afterEach(() => expect(errors).toEqual([]));
const at = (page, k) => page.evaluate((k) => { const p = window.kitchen.at(k); return { x: p.x, y: p.y - 14 }; }, k);
const tap = async (page, k) => { const p = await at(page, k); await page.touchscreen.tap(p.x, p.y); };
const state = (page) => page.evaluate(() => window.kitchen.state());
async function drag(page, from, to) {
  const cdp = await page.context().newCDPSession(page), send = (type, p) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: p ? [{ x: p.x, y: p.y }] : [] });
  await send('touchStart', from);
  for (let i = 1; i <= 8; i++) await send('touchMove', { x: from.x + (to.x - from.x) * i / 8, y: from.y + (to.y - from.y) * i / 8 });
  await send('touchEnd');
}
const card = async (page) => { const r = await page.locator('[data-machine=bin]').boundingBox(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; };
const floor = async (page, k) => { const p = await at(page, k); return { x: p.x, y: p.y + 14 }; };
const review = (page, id) => page.evaluate((id) => document.getElementById(id).click(), id);

test('the ruined branch runs into the Bin while nigiri is served', async ({ page }) => {
  const s0 = await state(page);
  await expect.poll(async () => (await state(page)).binned, { timeout: 20000 }).toBeGreaterThan(s0.binned + 1);
  expect((await state(page)).earned).toBeGreaterThan(0);
});

test('a Bin dragged onto a stuck end clears it', async ({ page }) => {
  await review(page, 'blocked');
  await page.locator('#build').tap();
  const cash = (await state(page)).cash;
  await drag(page, await card(page), await floor(page, '3,5'));
  const s = await state(page);
  expect(s.machines['3,5'].id).toBe('bin'); expect(s.belts['3,5'].ins).toEqual(['E']);
  expect(s.cash).toBeLessThan(cash);
  await expect.poll(async () => (await state(page)).binned, { timeout: 20000 }).toBeGreaterThan(1);
});

test('belt is tapped into a Bin; the Bin is selected, moved and sold', async ({ page }) => {
  await review(page, 'clearRoom');
  await page.locator('#build').tap();
  await drag(page, await card(page), await floor(page, '2,2'));
  await expect(page.locator('#actions')).toBeVisible();
  await expect(page.locator('#turn')).toBeHidden();
  expect((await page.locator('#sell').boundingBox()).height).toBeGreaterThanOrEqual(43.9);
  await tap(page, '5,5');                       // let go of the Bin: the inlets offer their first tiles
  for (const k of ['0,2', '1,2', '2,2']) await tap(page, k);
  expect((await state(page)).belts['2,2'].ins).toEqual(['W']);
  await expect.poll(async () => (await state(page)).binned, { timeout: 10000 }).toBeGreaterThan(0);
  await drag(page, await at(page, '2,2'), await at(page, '4,4'));
  let s = await state(page);
  expect(Object.keys(s.machines)).toEqual(['4,4']); expect(s.belts['2,2'].ins).toEqual(['W']);
  await page.locator('#sell').tap();
  s = await state(page); expect(s.machines).toEqual({}); expect(s.cash).toBe(600);
});
