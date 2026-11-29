import { test, expect } from '@playwright/test';
const path = '/prototypes/sushi-loop/design/room-grid-preview/?fresh';
const game = (page, fn, arg) => page.evaluate(fn, arg);
const tap = async (page, c, r) => { const [x, y] = await game(page, ([a, b]) => window.roomGrid.centre(a, b), [c, r]); await page.mouse.click(x, y); };
const ready = (page) => page.waitForFunction(() => {
  const g = window.roomGrid, el = document.querySelector('canvas');
  if (!g || !el) return false;
  const r = el.getBoundingClientRect(), [x, y] = g.centre(g.B.cols - 1, g.B.rows - 1);
  return r.height > 100 && x < r.right && y < r.bottom;
});
const plot = (page, c, r) => game(page, ([a, b]) => { const p = window.roomGrid.E.plot(window.roomGrid.state, a, b); return p && { st: p.st, kind: p.kind, to: p.outs?.[0]?.to ?? null, left: p.trash?.length }; }, [c, r]);

for (const [name, size] of [['phone', { width: 390, height: 844 }], ['landscape', { width: 844, height: 390 }]]) {
  test(`${name}: the whole pier and the panel fit on screen, even with a kitchen selected`, async ({ page }) => {
    await page.setViewportSize(size);
    await page.goto(path); await ready(page);
    await game(page, () => {
      const g = window.roomGrid, s = g.state, E = g.E; s.coins = 1e5;
      E.open(s, 2, 2); while (E.plot(s, 2, 2).st === 'trash') E.clear(s, 2, 2); E.build(s, 2, 2, 'kitchen');
      E.link(s, 2, 2, 0, '2,3'); E.link(s, 2, 2, 1, '2,3');
    });
    await tap(page, 2, 2);
    await expect(page.locator('#sel')).toContainText('Kitchen 1');
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > innerWidth || document.documentElement.scrollHeight > innerHeight);
    expect(overflow).toBe(false);
    const vp = page.viewportSize();
    for (const [c, r] of [[0, 0], [4, 3]]) {
      const [x, y] = await game(page, ([a, b]) => window.roomGrid.centre(a, b), [c, r]);
      expect(x).toBeGreaterThan(0); expect(y).toBeGreaterThan(0); expect(x).toBeLessThan(vp.width); expect(y).toBeLessThan(vp.height);
    }
  });
}

test.describe('phone', () => {
  test.beforeEach(async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto(path); await ready(page);
  });

  test('starts with a guest room and the dock under trash beside it, and says to clear it', async ({ page }) => {
    expect(await plot(page, 2, 3)).toMatchObject({ st: 'room', kind: 'guest' });
    expect(await plot(page, 3, 3)).toMatchObject({ st: 'trash' });
    await expect(page.locator('#flow')).toContainText('dock');
    await expect(page.locator('#coins')).toHaveText('150');
  });

  test('clearing the dock reveals it; a dive brings an ingredient, a quick trip only salvage, on one charge', async ({ page }) => {
    await tap(page, 3, 3);
    for (let i = 0; i < 4; i++) await page.locator('#sel [data-act="clear"]').click();
    expect(await plot(page, 3, 3)).toMatchObject({ kind: 'dock' });
    await page.locator('#sel [data-act="dive"]').click();
    expect(await game(page, () => Object.keys(window.roomGrid.state.caught).length)).toBe(1);
    await expect(page.locator('#sel [data-act="trip"]')).toBeDisabled();
    await game(page, () => window.roomGrid.run(window.roomGrid.B.dock.recharge));
    await page.locator('#sel [data-act="trip"]').click();
    expect(await game(page, () => Object.keys(window.roomGrid.state.caught).length)).toBe(1);
    await expect(page.locator('#salvage')).not.toHaveText('0');
  });

  test('a plot beside the restaurant is opened, cleared and built as a kitchen, then piped to the guest room', async ({ page }) => {
    await page.locator('#cheat').click();
    await tap(page, 0, 0);
    await expect(page.locator('#sel')).toContainText('next to the restaurant');
    await tap(page, 2, 2);
    await page.locator('#sel [data-act="open"]').click();
    while ((await plot(page, 2, 2)).st === 'trash') await page.locator('#sel [data-act="clear"]').click();
    await expect(page.locator('#sel [data-arg="dock"]')).toHaveCount(0);
    await page.locator('#sel [data-act="build"][data-arg="kitchen"]').click();
    expect(await plot(page, 2, 2)).toMatchObject({ kind: 'kitchen', to: null });
    await expect(page.locator('#sel')).toContainText('Nowhere to send');
    await page.locator('#sel [data-act="link"][data-arg="0|2,3"]').click();
    expect(await plot(page, 2, 2)).toMatchObject({ to: '2,3' });
    await tap(page, 2, 3);
    await expect(page.locator('#sel')).toContainText('fed by Kitchen 1');
  });

  test('a locked plot shows its inlets and outlets, and variety gates opening it', async ({ page }) => {
    await page.locator('#cheat').click();
    await game(page, () => { const g = window.roomGrid, s = g.state, E = g.E; E.open(s, 2, 2); while (E.plot(s, 2, 2).st === 'trash') E.clear(s, 2, 2); E.build(s, 2, 2, 'guest'); });
    await tap(page, 1, 3);
    await expect(page.locator('#sel')).toContainText('2 inlets · 1 outlet');
    await expect(page.locator('#sel')).toContainText('Needs 1 kind of dish');
    await expect(page.locator('#sel [data-act="open"]')).toBeDisabled();
    await expect(page.locator('#variety b')).toHaveText('🍱 0/1');
  });

  test('tapping a guest room on the grid collects its tips; a demolished room becomes bare floor', async ({ page }) => {
    await game(page, () => { const p = window.roomGrid.state.plots['2,3']; p.notes = [5, 7]; });
    const before = await game(page, () => window.roomGrid.state.coins);
    await tap(page, 2, 3);
    expect(await game(page, () => window.roomGrid.state.coins)).toBe(before + 12);
    page.once('dialog', (d) => d.accept());
    await page.locator('#sel [data-act="demolish"]').click();
    expect(await plot(page, 2, 3)).toMatchObject({ st: 'empty' });
    await expect(page.locator('#sel [data-act="build"]')).toHaveCount(2);
  });

  test('guests walk in, eat, and the speed button runs the day faster', async ({ page }) => {
    await page.locator('#speed').click(); await page.locator('#speed').click();
    await expect(page.locator('#speed')).toHaveText('×16');
    await page.waitForFunction(() => window.roomGrid.state.stats.guests >= 3, null, { timeout: 20000 });
    expect(await game(page, () => window.roomGrid.state.coins)).toBeGreaterThan(150);
    await expect(page.locator('#stars b')).toContainText('/');
  });
});
