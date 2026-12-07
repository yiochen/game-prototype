// Capture the compare board at deviceScaleFactor 2 (2 px per kit px, like the native capture).
//   node prototypes/sushi-loop/design/ui-kit/compare/capture.cjs <url of compare/> <out.png>
const { chromium } = require('playwright');
(async () => {
  const [url, out] = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 400, height: 900 }, deviceScaleFactor: 2 });
  await page.goto(url);
  await page.waitForSelector('body[data-ready=true]');
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(300);
  await page.locator('#board').screenshot({ path: out, animations: 'disabled' });
  await browser.close();
})();
