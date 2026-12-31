// Captures of the #96 preview at 2x. Run with the dev server up:
//   node review/capture.mjs [base URL]
import { chromium } from '@playwright/test';
const base = `${process.argv[2] || 'http://127.0.0.1:5173'}/prototypes/sushi-loop/design/rush-96-preview/`, out = new URL('.', import.meta.url).pathname;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1300, height: 1000 }, deviceScaleFactor: 2 });
page.on('pageerror', (e) => console.error('PAGE ERROR', e.message)); page.on('console', (m) => ['error', 'warning'].includes(m.type()) && console.error(m.type(), m.text()));
const open = async (q) => { await page.goto(base + q); await page.waitForFunction(() => window.rush, null, { timeout: 30000 }); await page.waitForTimeout(900); };
const shot = (name) => page.locator('#phone').screenshot({ path: `${out}${name}.png` });
const kitchen = page.frameLocator('[data-kitchen="0,3"]'), settled = () => page.waitForTimeout(2600);
await open('?state=filling'); await kitchen.locator('.spark').first().waitFor(); await page.waitForTimeout(60); await shot('01-filling');
await kitchen.locator('.rush.ready').waitFor({ timeout: 40000 }); await page.waitForTimeout(500); await shot('02-ready');
await kitchen.locator('#rush').click(); await page.waitForTimeout(600); await shot('03-start'); await page.waitForTimeout(1600);
await page.waitForFunction(() => Object.entries(rush.K['0,3'].state().plates).filter(([k, p]) => p.from !== k).length > 5); await shot('04-rush');
await kitchen.locator('#pier').click(); await settled(); await shot('05-rush-from-pier');
console.log('plates dropped by a rush:', await page.evaluate(() => rush.state().dropped));
await open('?state=ready&size=360x740'); await shot('06-bubble-360');
await page.locator('.plot-hit[data-plot="0,3"]').click(); await page.waitForTimeout(400); await shot('07-sheet-ready-360');
await page.locator('[data-bubble=rush]').first().dispatchEvent('click'); await settled(); await shot('08-inside-360');
await kitchen.locator('#build').click(); await page.waitForTimeout(500); await shot('09-build-360');
await open('?state=ready'); await page.evaluate(() => rush.K['2,2'].fill()); await page.waitForTimeout(500);
await page.locator('[data-bubble=rush][data-plot="2,2"]').dispatchEvent('click'); await settled();
await page.frameLocator('[data-kitchen="2,2"]').locator('#rush').click(); await page.waitForTimeout(2200); await shot('10-two-outlets');
await browser.close();
