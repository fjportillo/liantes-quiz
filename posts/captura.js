// Uso: node captura.js plantilla-reto-diario.html salida.png   (necesita playwright y Chrome)
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const [html, out] = process.argv.slice(2);
  const b = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome' });
  const p = await b.newPage({ viewport: { width: 1080, height: 1350 } });
  await p.goto('file://' + path.resolve(html)); await p.waitForTimeout(500);
  await p.screenshot({ path: out }); await b.close();
})();
