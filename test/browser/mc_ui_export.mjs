// Browser-Tests F28 (Druckfunktion der Diagramme, Highcharts-Exportmodul auf den Druck gekürzt).
// K7/Q21: Der Bild-Export (PNG/JPEG/PDF/SVG) ist entfernt, weil er das Diagramm per HTTP-POST an http://export.highcharts.com/
// schickte. Es bleibt der Druckknopf (lokal im Browser, window.print()). Das Testgerüst bricht Anfragen an fremde Hosts ab und
// wertet sie am Ende jedes Tests als Fehler; hier wird zusätzlich ausdrücklich aufgezeichnet, dass keine entsteht.
// Q26: Knopf-Texte immer englisch. Voraussetzung: Testwelt aus support/seed_world.rb.
import { test, run, assert, base } from './support/harness.mjs';
import { localeValue } from './support/common.mjs';

const GROSSE_DIAGRAMME = {
  tasks: ['containerColumn', 'categoryStackedColumn', 'container', 'managementissues', 'delayedissues', 'categoryPie'],
  time: ['containerSpentHours', 'containerSpentHoursByVersion'],
  hr: ['containerColumnBar'],
};
const ANZAHL = { tasks: 7, time: 3, hr: 2 };

async function seite(s, name, ident = 'mc-ui') {
  await s.open(name, ident, { charts: ANZAHL[name] });
  await s.page.waitForTimeout(1500);  // Seite verschiebt sich, solange Diagramme noch laden
}

/** Zeichnet jede Anfrage auf, die nicht an den Stapel selbst geht (Host ungleich dem der Seite). */
function fremdeAnfragen(page, host) {
  const anfragen = [];
  page.on('request', (r) => {
    const u = new URL(r.url());
    if (u.host !== host && !['data:', 'blob:', 'about:'].includes(u.protocol)) anfragen.push(`${r.method()} ${r.url()}`);
  });
  return anfragen;
}

const menues = (page) => page.evaluate(() => [...document.querySelectorAll('.highcharts-export-menu')].map((m) => ({ anzeige: m.style.display, punkte: [...m.firstElementChild.children].map((x) => x.textContent) })));

test('F28 - Druckknopf an allen großen Diagrammen der drei Seiten (je einer), kein Exportknopf, nicht am Fortschrittsbalken; Knopf-Text englisch', async (s) => {
  const { page } = s;
  for (const [name, ids] of Object.entries(GROSSE_DIAGRAMME)) {
    await seite(s, name);
    for (const id of ids) {
      const knoepfe = await page.evaluate((cid) => {
        const c = window.__mcCharts.find((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === cid);
        const titel = (sel) => [...c.container.querySelectorAll(sel)].map((e) => e.querySelector('title') && e.querySelector('title').textContent);
        return { export: titel('#exportButton'), druck: titel('#printButton') };
      }, id);
      assert.deepEqual(knoepfe.export, [], `kein Exportknopf an ${id} (${name})`);
      assert.deepEqual(knoepfe.druck, ['Print the chart'], `Druckknopf an ${id} (${name})`);
    }
    const balken = await page.evaluate(() => document.querySelector('#progressbar').querySelectorAll('#exportButton, #printButton').length);
    assert.equal(balken, 0, `Fortschrittsbalken ohne Knöpfe (${name})`);
  }
});

test('F28 Q21 - kein Exportpfad mehr: kein Menü, keine Download-Einträge, keine Export-Methoden und keine Export-Adresse in den Diagrammoptionen', async (s) => {
  const { page } = s;
  await seite(s, 'tasks');
  assert.deepEqual(await menues(page), [], 'kein Exportmenü');
  const zustand = await page.evaluate(() => {
    const c = window.__mcCharts.find((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === 'categoryPie');
    const o = window.Highcharts.getOptions();
    return {
      methoden: [typeof c.exportChart, typeof c.getSVG, typeof c.print],
      url: [o.exporting.url, c.options.exporting.url],
      knoepfe: Object.keys(c.options.exporting.buttons),
      texte: ['downloadPNG', 'downloadJPEG', 'downloadPDF', 'downloadSVG', 'exportButtonTitle'].map((k) => o.lang[k]),
      seite: document.documentElement.outerHTML.includes('export.highcharts.com'),
    };
  });
  assert.deepEqual(zustand.methoden, ['undefined', 'undefined', 'function']);
  assert.deepEqual(zustand.url, [undefined, undefined]);
  assert.deepEqual(zustand.knoepfe, ['printButton']);
  assert.deepEqual(zustand.texte, [undefined, undefined, undefined, undefined, undefined]);
  assert.equal(zustand.seite, false);
  for (const text of ['Download PNG image', 'Download JPEG image', 'Download PDF document', 'Download SVG vector image']) {
    assert.equal(await page.locator('text=' + text).count(), 0, text);
  }
});

test('F28 Q21 - auf allen drei Seiten (auch beim Druck) geht keine Anfrage an einen fremden Host, schon gar nicht an export.highcharts.com', async (s) => {
  const { page } = s;
  const fremde = fremdeAnfragen(page, base.host);
  for (const [name, id] of [['tasks', 'categoryPie'], ['time', 'containerSpentHours'], ['hr', 'containerColumnBar']]) {
    await seite(s, name);
    await page.evaluate(() => { window.print = () => {}; });
    const p = await s.exportButtonPos(id, 'printButton');
    await page.mouse.click(p.x, p.y);
    await page.waitForTimeout(1500);
  }
  assert.deepEqual(fremde, [], 'keine Anfrage an fremde Hosts');
  assert.deepEqual(s.blocked, [], 'vom Testgerüst nichts abzufangen');
});

test('F28 - Druckknopf: ruft window.print() genau einmal auf (hier ersetzt), das Diagramm bleibt danach erhalten; es öffnet sich kein Menü', async (s) => {
  const { page } = s;
  await seite(s, 'tasks');
  await page.evaluate(() => { window.__druck = 0; window.print = () => { window.__druck++; }; });
  const p = await s.exportButtonPos('categoryPie', 'printButton');
  await page.mouse.click(p.x, p.y);
  await s.eventually(async () => { assert.equal(await page.evaluate(() => window.__druck), 1); });
  await page.waitForTimeout(1500);
  assert.equal(await page.evaluate(() => window.__druck), 1, 'nicht mehrfach');
  assert.deepEqual(await menues(page), [], 'Druck öffnet kein Menü');
  // Nach dem Druck sind Seite und Diagramme wieder sichtbar (Highcharts blendet beim Druck die übrigen Elemente aus)
  const sichtbar = await page.evaluate(() => ['#categoryPie svg', 'nav#menu', '#containerColumn svg'].map((q) => { const e = document.querySelector(q); return !!e && e.getBoundingClientRect().width > 0 && getComputedStyle(e).visibility === 'visible'; }));
  assert.deepEqual(sichtbar, [true, true, true]);
  assert.equal(await page.evaluate(() => window.__mcCharts.length), 7);
});

test('F28 F27 - Drucktext bleibt in jeder Sprache englisch (Q26): Redmine-Sprache de, Knopf-Text weiter "Print the chart"', async (s) => {
  const { page } = s;
  await s.setLanguage('manager', 'de');
  await seite(s, 'tasks');
  assert.equal((await page.locator('nav#menu ul li a').first().innerText()).trim(), localeValue('de', 'mc_tasksmgmt_menu_label'), 'Plugin-Menü ist deutsch');
  const titel = await page.evaluate(() => [...document.querySelectorAll('#categoryPie #exportButton title, #categoryPie #printButton title')].map((t) => t.textContent));
  assert.deepEqual(titel, ['Print the chart']);
});

run();
