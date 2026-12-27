// Captures for review/: node capture.mjs <base url>
import { chromium } from '@playwright/test';
import { fileURLToPath } from 'node:url';
const out = fileURLToPath(new URL('.', import.meta.url)), url = (process.argv[2] || 'http://127.0.0.1:5199') + '/prototypes/sushi-loop/design/kitchen-104-preview/?fresh';
const b = await chromium.launch(), page = await b.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
const errs = []; page.on('pageerror', (e) => errs.push(e.message)); page.on('console', (m) => ['error', 'warning'].includes(m.type()) && errs.push(m.text()));
const shot = (n) => page.screenshot({ path: `${out}${n}.png` }), click = (id) => page.evaluate((id) => document.getElementById(id).click(), id);
// Wait for the machine at `k` to be `e` ticks into a job.
const at = async (k, e) => { await page.waitForFunction(([k, e]) => { const m = window.kitchen.state().machines[k], w = m && m.work; return w && window.kitchen.state().tick - w.began === e; }, [k, e], { polling: 20, timeout: 20000 }); };
await page.goto(url); await page.waitForTimeout(1500);
await click('seared'); await page.waitForTimeout(2500); await at('1,2', 1); await page.waitForTimeout(300); await shot('01-seared-nigiri');
await click('spicy'); await page.waitForTimeout(2500); await at('3,5', 1); await page.waitForTimeout(300); await shot('02-wasabi-nigiri');
await click('jewel'); await page.waitForTimeout(2500); await at('3,5', 1); await page.waitForTimeout(350); await shot('03-roe-tamago');
await click('oshi'); await page.waitForTimeout(2500); await at('3,5', 1); await page.waitForTimeout(250); await shot('04-pressed-tuna-down');
await at('3,5', 0); await shot('05-pressed-tuna-up');
await click('searedLate'); await page.waitForTimeout(4200); await shot('06-ruined-sear-late');
await click('tooMuch'); await page.waitForTimeout(3000); await shot('07-ruined-two-add-ons');
await click('ways'); await page.waitForTimeout(500); await shot('08-ways-sear-roe');
await click('waysPress'); await page.waitForTimeout(500); await shot('09-ways-press');
await click('seared'); await click('rich'); await page.click('#build'); await page.waitForTimeout(600); await shot('10-build-sheet');
await page.evaluate(() => { document.querySelector('.goods').scrollLeft = 999; }); await page.waitForTimeout(200); await shot('11-build-sheet-end');
const r = await page.locator('[data-machine=press]').boundingBox(), p = await page.evaluate(() => window.kitchen.at('3,5')), q = await page.evaluate(() => window.kitchen.at('3,4'));
await page.mouse.move(r.x + 30, r.y + 40); await page.mouse.down(); await page.mouse.move(p.x, p.y, { steps: 8 }); await page.waitForTimeout(200); await shot('12-drag-press');
await page.mouse.move(q.x, q.y - 30, { steps: 5 }); await page.waitForTimeout(200); await shot('13-in-the-way');
await page.mouse.move(p.x, p.y, { steps: 5 }); await page.mouse.up(); await page.waitForTimeout(1300); await shot('14-selected');
console.log(errs); await b.close();
