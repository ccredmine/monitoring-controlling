// Browser-Tests F28 (Export- und Druckfunktion der Diagramme, Highcharts-Exportmodul).
// Ist-Verhalten, auch wo fehlerhaft (Q21: der Export schickt das Diagramm per HTTP-POST an http://export.highcharts.com/;
// Q26: Menütexte immer englisch). Das Testgerüst lässt fremde Hosts nicht durch: die Anfrage wird abgefangen (abgebrochen) und
// hier nur aufgezeichnet. Voraussetzung: Testwelt aus support/seed_world.rb.
import { test, run, assert, TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER } from './support/harness.mjs';
import { localeValue } from './support/common.mjs';

const FEHLER = [TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER];
const ZIEL = /^http:\/\/export\.highcharts\.com\/$/;
const MENUE = ['Download PNG image', 'Download JPEG image', 'Download PDF document', 'Download SVG vector image'];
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

/** Zeichnet Anfragen an den Exportdienst auf (Methode, Adresse, Formularfelder). */
function aufzeichnen(page) {
  const anfragen = [];
  page.on('request', (r) => {
    if (!/export\.highcharts\.com/.test(r.url())) return;
    const body = r.postData() || '';
    const felder = {};
    for (const m of body.matchAll(/name="([^"]+)"\r\n\r\n([\s\S]*?)\r\n--/g)) felder[m[1]] = m[2];
    anfragen.push({ methode: r.method(), url: r.url(), navigation: r.isNavigationRequest(), typ: r.headers()['content-type'] || '', felder });
  });
  return anfragen;
}

const menues = (page) => page.evaluate(() => [...document.querySelectorAll('.highcharts-export-menu')].map((m) => ({ anzeige: m.style.display, punkte: [...m.firstElementChild.children].map((x) => x.textContent) })));

test('F28 - Export- und Druckknopf an allen großen Diagrammen der drei Seiten (je einer), nicht am Fortschrittsbalken; Knopf-Texte englisch', async (s) => {
  const { page } = s;
  for (const [name, ids] of Object.entries(GROSSE_DIAGRAMME)) {
    await seite(s, name);
    for (const id of ids) {
      const knoepfe = await page.evaluate((cid) => {
        const c = window.__mcCharts.find((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === cid);
        const titel = (sel) => [...c.container.querySelectorAll(sel)].map((e) => e.querySelector('title') && e.querySelector('title').textContent);
        return { export: titel('#exportButton'), druck: titel('#printButton') };
      }, id);
      assert.deepEqual(knoepfe.export, ['Export to raster or vector image'], `Exportknopf an ${id} (${name})`);
      assert.deepEqual(knoepfe.druck, ['Print the chart'], `Druckknopf an ${id} (${name})`);
    }
    const balken = await page.evaluate(() => document.querySelector('#progressbar').querySelectorAll('#exportButton, #printButton').length);
    assert.equal(balken, 0, `Fortschrittsbalken ohne Knöpfe (${name})`);
  }
}, { allowPageErrors: FEHLER });

test('F28 - Exportmenü: Klick auf den Exportknopf zeigt vier Einträge (PNG, JPEG, PDF, SVG; kein "Print chart"), Klick daneben schließt es', async (s) => {
  const { page } = s;
  await seite(s, 'tasks');
  assert.deepEqual(await menues(page), [], 'Menü wird erst beim Klick gebaut');
  const p = await s.exportButtonPos('categoryPie', 'exportButton');
  await page.mouse.click(p.x, p.y);
  await s.eventually(async () => {
    const m = await menues(page);
    assert.equal(m.length, 1);
    assert.equal(m[0].anzeige, 'block');
  });
  const [menue] = await menues(page);
  // Ist: der Druck ist ein eigener Knopf, kein Menüeintrag
  assert.deepEqual(menue.punkte.join('|'), MENUE.join('|'));
  assert.ok(!menue.punkte.some((t) => /print/i.test(t)), 'kein Druckeintrag im Menü');
  assert.equal(await page.locator('.highcharts-export-menu >> text=Download PNG image').count(), 1);
  // Klick daneben (Highcharts schließt das Menü beim Verlassen und bei einem Klick außerhalb; bei langsamer Maschine wiederholen)
  await s.eventually(async () => {
    await page.mouse.move(5, 380, { steps: 5 });
    await page.mouse.click(5, 400);
    await page.waitForTimeout(700);
    assert.equal((await menues(page))[0].anzeige, 'none');
  });
  // Die Exportknöpfe der anderen Diagramme öffnen jeweils ihr eigenes Menü (eigener Container)
  const q = await s.exportButtonPos('managementissues', 'exportButton');
  await page.mouse.click(q.x, q.y);
  await s.eventually(async () => {
    const offene = await page.evaluate(() => [...document.querySelectorAll('.highcharts-export-menu')].filter((m) => m.style.display === 'block').map((m) => m.closest('#managementissues') !== null));
    assert.deepEqual(offene, [true]);
  });
}, { allowPageErrors: FEHLER });

for (const [name, typ, ausgabe] of [['PNG', 'image/png', 'Download PNG image'], ['JPEG', 'image/jpeg', 'Download JPEG image'], ['PDF', 'application/pdf', 'Download PDF document'], ['SVG', 'image/svg+xml', 'Download SVG vector image']]) {
  test(`F28 - ${name}-Export (Q21): Klick auf "${ausgabe}" sendet das Diagramm als POST (multipart) an http://export.highcharts.com/ (hier abgefangen)`, async (s) => {
    const { page } = s;
    s.expectBlocked(/export\.highcharts\.com/);
    const anfragen = aufzeichnen(page);
    await seite(s, 'tasks');
    const p = await s.exportButtonPos('categoryPie', 'exportButton');
    await page.mouse.click(p.x, p.y);
    await page.locator('.highcharts-export-menu >> text=' + ausgabe).click();
    await s.eventually(async () => { assert.equal(anfragen.length, 1, 'genau eine Anfrage an den Exportdienst'); }, { timeout: 15000 });
    const a = anfragen[0];
    assert.equal(a.methode, 'POST');
    assert.match(a.url, ZIEL, 'unverschlüsselt (http) an einen fremden Host');
    assert.equal(a.navigation, true, 'Formularversand als Seitenwechsel des Fensters');
    assert.match(a.typ, /^multipart\/form-data; boundary=/);
    assert.equal(a.felder.type, typ);
    assert.equal(a.felder.filename, 'chart');
    assert.equal(a.felder.width, '800');
    // Der Inhalt des Diagramms (SVG mit Projektname und Daten) verlässt die Seite
    assert.match(a.felder.svg, /^<svg /);
    assert.ok(a.felder.svg.includes('[mc-ui] Hauptprojekt'), 'Projektname im SVG');
    assert.ok(a.felder.svg.includes('>Fehler<') && a.felder.svg.includes('>: 62.50 %<'), 'Beschriftung im SVG');
    assert.deepEqual(s.blocked.filter((u) => ZIEL.test(u)).length >= 1, true, 'vom Testgerüst blockiert');
  }, { allowPageErrors: FEHLER });
}

test('F28 - Export auch auf der Zeit- und Personal-Seite (PNG): Anfrage mit dem jeweiligen Diagramm an export.highcharts.com (Q21)', async (s) => {
  const { page } = s;
  s.expectBlocked(/export\.highcharts\.com/);
  for (const [name, id, enthaelt] of [['time', 'containerSpentHours', 'Due hours and Spent hours'], ['hr', 'containerColumnBar', 'Issues by Assignee']]) {
    const anfragen = aufzeichnen(page);
    await seite(s, name);
    const p = await s.exportButtonPos(id, 'exportButton');
    await page.mouse.click(p.x, p.y);
    await page.locator(`#${id} .highcharts-export-menu >> text=Download PNG image`).click();
    await s.eventually(async () => { assert.equal(anfragen.length, 1); }, { timeout: 15000 });
    assert.equal(anfragen[0].methode, 'POST');
    assert.match(anfragen[0].url, ZIEL);
    assert.equal(anfragen[0].felder.type, 'image/png');
    assert.ok(anfragen[0].felder.svg.includes(enthaelt), `SVG von ${id} enthält "${enthaelt}"`);
    // Das Formular ersetzt die Seite (Q21); erst den Seitenwechsel abwarten, sonst unterbricht er das nächste Öffnen
    await page.waitForURL(/^chrome-error:/, { timeout: 15000 }).catch(() => {});
  }
}, { allowPageErrors: FEHLER });

test('F28 - Druckknopf: ruft window.print() genau einmal auf (hier ersetzt), das Diagramm bleibt danach erhalten; Menü des Exportknopfs bleibt zu', async (s) => {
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
}, { allowPageErrors: FEHLER });

test('F28 F27 - Export- und Drucktexte bleiben in jeder Sprache englisch (Q26): Redmine-Sprache de, Menü weiter "Download PNG image"', async (s) => {
  const { page } = s;
  await s.setLanguage('manager', 'de');
  await seite(s, 'tasks');
  assert.equal((await page.locator('nav#menu ul li a').first().innerText()).trim(), localeValue('de', 'mc_tasksmgmt_menu_label'), 'Plugin-Menü ist deutsch');
  const p = await s.exportButtonPos('categoryPie', 'exportButton');
  await page.mouse.click(p.x, p.y);
  await s.eventually(async () => { assert.equal((await menues(page)).length, 1); });
  assert.deepEqual((await menues(page))[0].punkte, MENUE);
  const titel = await page.evaluate(() => [...document.querySelectorAll('#categoryPie #exportButton title, #categoryPie #printButton title')].map((t) => t.textContent));
  assert.deepEqual(titel, ['Export to raster or vector image', 'Print the chart']);
}, { allowPageErrors: FEHLER });

run();
