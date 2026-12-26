import { test, expect } from '@playwright/test';
// #101 Join preview: real touches on a phone (design/kitchen-101-preview/).
const path = '/prototypes/sushi-loop/design/kitchen-101-preview/?fresh';
test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
test.beforeEach(async ({ page }) => { errors.length = 0; page.on('pageerror', (e) => errors.push(e.message)); await page.goto(path); await page.waitForFunction(() => window.kitchen); });
test.afterEach(() => expect(errors).toEqual([]));
// The raised middle of a tile, where its piece is drawn.
const at = (page, k) => page.evaluate((k) => { const p = window.kitchen.at(k); return { x: p.x, y: p.y - 14 }; }, k);
const tap = async (page, k) => { const p = await at(page, k); await page.touchscreen.tap(p.x, p.y); };
const state = (page) => page.evaluate(() => window.kitchen.state());
async function drag(page, from, to, { release = true } = {}) {
  const cdp = await page.context().newCDPSession(page), send = (type, p) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: p ? [{ x: p.x, y: p.y }] : [] });
  await send('touchStart', from);
  for (let i = 1; i <= 8; i++) await send('touchMove', { x: from.x + (to.x - from.x) * i / 8, y: from.y + (to.y - from.y) * i / 8 });
  if (release) await send('touchEnd');
  return () => send('touchEnd');
}
const centre = async (page, sel) => { const r = await page.locator(sel).boundingBox(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; };
const review = (page, id) => page.evaluate((id) => document.getElementById(id).click(), id);

test('the starter line serves nigiri', async ({ page }) => {
  await expect.poll(async () => (await state(page)).served, { timeout: 15000 }).toBeGreaterThan(1);
  expect((await state(page)).ruined).toBe(0);
});

test('a nigiri line is finished by hand: drag the Join in, join the belts, run to the outlet', async ({ page }) => {
  await review(page, 'unfinished');
  await page.locator('#build').tap();
  const p = await at(page, '3,3');
  await drag(page, await centre(page, '[data-machine=join]'), { x: p.x, y: p.y + 14 });
  let s = await state(page);
  expect(Object.keys(s.machines)).toEqual(['3,3']); expect(s.cash).toBe(400);
  expect(s.belts['2,3'].ins).toEqual(['N']); expect(s.belts['4,3'].ins).toEqual(['N']);
  for (const k of ['3,4', '3,5', '2,5', '2,6']) await tap(page, k);     // the Join is selected: belt runs from its middle
  await page.touchscreen.tap(...Object.values(await page.evaluate(() => { const o = window.kitchen.at(window.kitchen.state().connectors.find((c) => c.kind === 'out')); return { x: o.x, y: o.y - 12 }; })));
  await page.locator('#build').tap();
  await expect.poll(async () => (await state(page)).earned, { timeout: 20000 }).toBeGreaterThan(11);
});

test('select, turn, move and sell; belt stays put', async ({ page }) => {
  await page.locator('#build').tap();
  await tap(page, '3,3');
  await expect(page.locator('#actions')).toBeVisible();
  for (const id of ['#turn', '#sell']) expect((await page.locator(id).boundingBox()).height).toBeGreaterThanOrEqual(43.9);
  await page.locator('#turn').tap();
  let s = await state(page); expect(s.machines['3,3'].axis).toBe('v'); expect(s.belts['2,3']).toBeTruthy();
  await page.locator('#turn').tap();
  const a = await at(page, '3,3'), b = await at(page, '3,1');
  await drag(page, a, b);
  s = await state(page); expect(Object.keys(s.machines)).toEqual(['3,1']); expect(s.belts['4,3'].ins).toEqual(['N']);
  const cash = s.cash;
  await page.locator('#sell').tap();
  s = await state(page); expect(s.machines).toEqual({}); expect(s.cash).toBeGreaterThanOrEqual(cash + 200);
});

test('a Join will not go onto another one, and a drop off the floor changes nothing', async ({ page }) => {
  await review(page, 'ruined');
  await page.locator('#build').tap();
  await drag(page, await at(page, '4,4'), await at(page, '3,2'));
  expect(Object.keys((await state(page)).machines).sort()).toEqual(['3,2', '4,4']);
  const cash = (await state(page)).cash;
  await drag(page, await centre(page, '[data-machine=join]'), { x: 200, y: 640 });
  expect(Object.keys((await state(page)).machines)).toHaveLength(2);
  expect((await state(page)).cash).toBeGreaterThanOrEqual(cash);
});

test('ruined plates are made and earn nothing', async ({ page }) => {
  await review(page, 'ruined');
  await expect.poll(async () => (await state(page)).ruined, { timeout: 15000 }).toBeGreaterThan(1);
  await expect.poll(async () => (await state(page)).served, { timeout: 15000 }).toBeGreaterThan(0);
  expect((await state(page)).earned).toBe(0);
});
