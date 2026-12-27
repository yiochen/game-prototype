// Captures for review/ on a 390 x 890 phone page: node capture.mjs <base url>
import { chromium } from '@playwright/test';
import { fileURLToPath } from 'node:url';
const out = fileURLToPath(new URL('.', import.meta.url)), url = (process.argv[2] || 'http://127.0.0.1:5193') + '/prototypes/sushi-loop/design/pipes-93-preview/';
const b = await chromium.launch(), errs = [];
const open = async (q = '', size = { width: 390, height: 890 }) => {
  const page = await b.newPage({ viewport: size, deviceScaleFactor: 2, hasTouch: true });
  page.on('pageerror', e => errs.push(e.message)); page.on('console', m => ['error', 'warning'].includes(m.type()) && errs.push(m.text()));
  await page.goto(url + q); await page.waitForFunction(() => window.pipes); await page.waitForTimeout(700); return page;
};
const plot = async (p, k) => { const r = await p.locator(`.plot-hit[data-plot="${k}"]`).boundingBox(); await p.touchscreen.tap(r.x + r.width / 2, r.y + r.height * .85); }, shot = (p, n) => p.screenshot({ path: `${out}${n}.png` });
let p = await open();
await p.waitForTimeout(5000); await shot(p, '01-busy');
await plot(p, '2,3'); await p.waitForTimeout(400); await shot(p, '02-dropping-room');
await p.locator('[data-act=link][data-outlet="0"]').tap(); await p.waitForTimeout(300); await shot(p, '03-link-chain');
await plot(p, '3,3'); await p.waitForTimeout(350); await shot(p, '04-laying'); await p.waitForTimeout(12000); await shot(p, '05-chained');
await p.locator('[data-act=enter]').tap(); await p.waitForTimeout(2000); await shot(p, '06-in-guest-room');
await p.locator('[data-back]').tap(); await p.waitForTimeout(2000);
await plot(p, '2,2'); await p.locator('[data-act=enter]').tap(); await p.waitForTimeout(2000); await shot(p, '07-in-kitchen');
await p.locator('.outlet-tag[data-outlet="0"]').tap(); await p.waitForTimeout(2200); await shot(p, '08-change-from-kitchen');
p = await open('?state=first'); await shot(p, '09-first'); { const r = await p.locator('[data-bubble=pipe]').boundingBox(); await p.touchscreen.tap(r.x + 22, r.y + 22); } await p.waitForTimeout(300); await plot(p, '2,3'); await p.waitForTimeout(6000); await shot(p, '10-first-mastery');
p = await open('?state=short', { width: 360, height: 740 }); await plot(p, '2,2'); await p.locator('[data-act=link][data-outlet="1"]').tap(); await p.waitForTimeout(300); await plot(p, '3,3'); await p.waitForTimeout(300); await shot(p, '11-short-360');
console.log(errs); await b.close();
