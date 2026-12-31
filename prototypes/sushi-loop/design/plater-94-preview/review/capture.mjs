// Captures of the #94 preview (390x844 at 2x). Run with the dev server up:
//   node review/capture.mjs [base URL]
import { chromium } from '@playwright/test';
const base = process.argv[2] || 'http://127.0.0.1:5173', out = new URL('.', import.meta.url).pathname;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1100, height: 1000 }, deviceScaleFactor: 2 });
page.on('pageerror', (e) => console.error('PAGE ERROR', e.message)); page.on('console', (m) => ['error', 'warning'].includes(m.type()) && console.error(m.type(), m.text()));
await page.goto(`${base}/prototypes/sushi-loop/design/plater-94-preview/?fresh`);
await page.waitForFunction(() => window.kitchen); await page.waitForTimeout(1500);
const click = (id) => page.evaluate((id) => document.getElementById(id).click(), id);
const shot = (name) => page.locator('#phone').screenshot({ path: `${out}${name}.png` });
const working = (k, left) => page.waitForFunction(([k, left]) => window.kitchen.state().machines[k]?.work?.left === left, [k, left]);
await click('jump'); await page.waitForFunction(() => !document.getElementById('news').hidden); await page.waitForTimeout(500); await shot('01-new-dish');
await page.waitForTimeout(6000); await working('1,4', 1); await page.waitForTimeout(60); await shot('02-reveal');
await page.waitForFunction(() => document.querySelector('.rise.plated')); await page.waitForTimeout(40); await shot('03-prices');
await page.evaluate(() => window.kitchen.openSheet('1,4')); await page.waitForTimeout(300); await shot('04-plater-sheet');
await click('rich'); await click('masteryUp'); await page.waitForTimeout(2300); await shot('05-can-buy');
await click('buyPlate'); await page.waitForTimeout(300); await shot('06-bought-yellow');
await click('best'); await page.waitForTimeout(9000); await working('1,4', 1); await page.waitForTimeout(60); await shot('07-black');
await click('tooSoon'); await page.waitForTimeout(9000); await shot('08-plater-too-early');
await click('wasabiFirst'); await page.waitForTimeout(9000); await shot('09-wasabi-then-plater');
await click('fillLog'); await page.waitForTimeout(300); await shot('10-dish-log'); await click('bookX');
await page.selectOption('#catches', 'eel'); await page.waitForTimeout(300); await shot('11-first-catch'); await click('awardOk');
await page.evaluate(() => { const c = window.kitchen.state().connectors.find((c) => c.kind === 'in'); const p = window.kitchen.at(c); window.kitchen.tap({ x: p.x, y: p.y - 10 }); }); await page.waitForTimeout(300); await shot('12-inlet-picker');
await click('unagi'); await page.waitForTimeout(9000); await shot('13-eel-nigiri');
await click('jump'); await click('rich'); await page.waitForTimeout(5000); await click('build'); await page.evaluate(() => { const p = window.kitchen.at('1,4'); window.kitchen.tap({ x: p.x, y: p.y - 14 }); }); await page.waitForTimeout(400); await shot('14-build');
await browser.close();
