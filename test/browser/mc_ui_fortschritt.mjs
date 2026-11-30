// Browser-Tests F06 (Fortschrittsbalken in der Menüleiste aller drei Plugin-Seiten).
// Ist-Verhalten, auch wo fehlerhaft (Q04, Q26, F21). Voraussetzung: Testwelt aus support/seed_world.rb.
import { test, run, assert, STAPEL_FEHLER, TOOLTIP_FEHLER, HC13_FEHLER, eventually } from './support/harness.mjs';

const FEHLER = [TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER];
const SEITEN = ['tasks', 'time', 'hr'];

/** Zustand des Fortschrittsbalkens: gezeichnete Rechtecke, Beschriftungen, Größe und Reihendaten. */
const balken = (page) => page.evaluate(() => {
  const host = document.querySelector('#progressbar');
  const svg = host.querySelector('svg');
  const c = (window.__mcCharts || []).find((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === 'progressbar');
  return {
    breite: svg.getAttribute('width'), hoehe: svg.getAttribute('height'),
    texte: [...host.querySelectorAll('text')].map((t) => t.textContent.trim()).filter(Boolean),
    farben: [...host.querySelectorAll('.highcharts-series rect')].map((r) => r.getAttribute('fill')),
    exportKnoepfe: host.querySelectorAll('#exportButton, #printButton').length,
    reihen: c.series.map((x) => ({ name: x.name, y: x.data[0].y, prozent: x.data[0].percentage })),
    kategorien: c.xAxis[0].categories,
    stapel: c.options.plotOptions.series && c.options.plotOptions.series.stacking,
    typ: c.options.chart.type,
    legende: c.options.legend.enabled,
    titel: c.options.title.text,
    anzahlBalken: window.__mcCharts.filter((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === 'progressbar').length,
  };
});

test('F06 - Fortschrittsbalken in Hauptprojekt: 250x25, grau "To be delivered" 5 / grün "Delivered" 3, Beschriftung 62.50 % / 37.50 %, auf allen drei Seiten gleich', async (s) => {
  const { page } = s;
  const ergebnisse = [];
  for (const seite of SEITEN) {
    await s.open(seite);
    const b = await balken(page);
    ergebnisse.push(b);
    assert.equal(b.breite, '250');
    assert.equal(b.hoehe, '25');
    assert.deepEqual(b.farben, ['#A0A0A0', '#006600'], `Farben auf ${seite}`);
    assert.deepEqual(b.texte, ['62.50 %', '37.50 %'], `Beschriftung auf ${seite}`);
    assert.deepEqual(b.reihen.map((r) => [r.name, r.y]), [['To be delivered', 5], ['Delivered', 3]]);
    assert.equal(b.reihen[0].prozent, 62.5);
    assert.equal(b.reihen[1].prozent, 37.5);
    assert.equal(b.typ, 'bar');
    assert.equal(b.stapel, 'percent');
    assert.equal(b.legende, false);
    assert.equal(b.titel, '');
    assert.equal(b.anzahlBalken, 1, 'genau ein Fortschrittsbalken je Seite');
    // kein Export-/Druckknopf am Fortschrittsbalken (F28 gilt nur für die großen Diagramme)
    assert.equal(b.exportKnoepfe, 0);
  }
  assert.deepEqual(ergebnisse[0].texte, ergebnisse[1].texte);
  assert.deepEqual(ergebnisse[0].texte, ergebnisse[2].texte);
}, { allowPageErrors: FEHLER });

test('F06 - Fortschrittsbalken: Tooltips der beiden Abschnitte, Klick öffnet nichts (kein Link)', async (s) => {
  const { page } = s;
  await s.open('tasks', 'mc-ui', { charts: 4 });
  await page.waitForTimeout(1000);
  const pos = (i) => page.evaluate((i) => {
    const c = window.__mcCharts.find((x) => (x.options.chart.renderTo.id || x.options.chart.renderTo) === 'progressbar');
    c.container.scrollIntoView({ block: 'center' });
    const r = c.series[i].data[0].graphic.element.getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  }, i);
  const tipp = async (i) => {
    let text = '';
    let p = null;
    await eventually(async () => {
      // Position bei jedem Versuch neu bestimmen: die Seite verschiebt sich, solange die übrigen Diagramme noch laden
      p = await pos(i);
      await page.mouse.move(p.x - 4, p.y - 3);
      await page.mouse.move(p.x, p.y, { steps: 4 });
      text = await page.evaluate(() => {
        const t = document.querySelector('#progressbar .highcharts-tooltip');
        return t && t.getAttribute('visibility') !== 'hidden' ? t.textContent : '';
      });
      assert.ok(text, 'Tooltip nicht sichtbar');
    }, { timeout: 8000 });
    return { text, p };
  };
  const grau = await tipp(0);
  assert.equal(grau.text, 'To be delivered: 5 task(s)');
  await page.mouse.move(2, 2);
  const gruen = await tipp(1);
  assert.equal(gruen.text, 'Delivered: 3 task(s)');
  // Klick auf einen Abschnitt: kein neues Fenster, keine Navigation
  const vorher = s.popups.length;
  const adresse = page.url();
  await page.mouse.click(gruen.p.x, gruen.p.y);
  await page.waitForTimeout(1500);
  assert.equal(s.popups.length, vorher, 'Klick auf den Fortschrittsbalken öffnet kein Fenster');
  assert.equal(page.url(), adresse);
}, { allowPageErrors: FEHLER });

test('F06 - Fortschrittsbalken anderer Projekte: Unterprojekt 1 offen / 1 erledigt = 50.00 % / 50.00 %, Projekt Undatiert 1/0 = 100.00 % / 0.00 %, Hauptprojekt zählt Unterprojekt mit', async (s) => {
  const { page } = s;
  const fall = [
    ['mc-ui-sub', ['50.00 %', '50.00 %'], [1, 1]],
    ['mc-ui-undatiert', ['100.00 %', '0.00 %'], [1, 0]],
  ];
  for (const [kennung, texte, werte] of fall) {
    for (const seite of ['tasks', 'time']) {
      await s.open(seite, kennung);
      const b = await balken(page);
      assert.deepEqual(b.texte, texte, `${kennung} auf ${seite}`);
      assert.deepEqual(b.reihen.map((r) => r.y), werte);
      assert.equal(b.breite, '250');
      assert.equal(b.hoehe, '25');
    }
  }
  // Hauptprojekt zählt die Tickets des Unterprojekts mit (5/3), das Unterprojekt allein nur seine (1/1)
  await s.open('tasks', 'mc-ui');
  assert.deepEqual((await balken(page)).reihen.map((r) => r.y), [5, 3]);
}, { allowPageErrors: FEHLER });

test('F06 F15 - Projekt ohne Tickets (Leer): Balken mit 0/0 und zwei Beschriftungen "0.00 %" auf Aufgaben- und Zeit-Seite, Personal-Seite ohne Balken (F21)', async (s) => {
  const { page } = s;
  for (const seite of ['tasks', 'time']) {
    await s.open(seite, 'mc-ui-leer');
    const b = await balken(page);
    assert.deepEqual(b.texte, ['0.00 %', '0.00 %'], `Leer auf ${seite}`);
    assert.deepEqual(b.reihen.map((r) => r.y), [0, 0]);
    assert.deepEqual(b.farben, ['#A0A0A0', '#006600']);
  }
  // Ist (F21): Highcharts-Fehler 13 auf der Personal-Seite bricht die nachfolgenden ready-Blöcke ab, kein Balken
  await s.open('hr', 'mc-ui-leer', { progress: false });
  await page.waitForTimeout(2500);
  assert.equal(await page.locator('#progressbar svg').count(), 0, 'Personal-Seite ohne Tickets: kein Fortschrittsbalken');
  assert.equal(await page.locator('#progressbar').count(), 1, 'der Platzhalter ist da');
  assert.ok(s.pageErrors.some((e) => HC13_FEHLER.test(e)), 'Highcharts-Fehler 13 erwartet');
}, { allowPageErrors: FEHLER });

test('F06 - Fortschrittsbalken: Kategorie "Progress" fest im Quelltext (Q26), Reihennamen kommen aus der Sprachdatei', async (s) => {
  const { page } = s;
  await s.open('tasks');
  const b = await balken(page);
  // Q26: die Kategorie "Progress" ist nicht übersetzt (unabhängig von der Sprache); die Reihennamen stammen aus der Sprachdatei
  assert.deepEqual(b.kategorien, ['Progress']);
  assert.deepEqual(b.reihen.map((r) => r.name), ['To be delivered', 'Delivered']);
}, { allowPageErrors: FEHLER });

run();
