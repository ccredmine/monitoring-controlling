// Browser-Tests F19-F21 (Seite "Human Resource Management": Tickets je Bearbeiter, gestapelter Balken, Projekt ohne Tickets).
// Ist-Verhalten, auch wo fehlerhaft (Q03, Q04, Q28, F21). Voraussetzung: Testwelt aus support/seed_world.rb
// (Bearbeiter: nicht zugewiesen 2 = M4 + S2, Anna 3 = M1 M2 M6, Berta 3 = M3 M5 S1).
import { test, run, assert, TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER } from './support/harness.mjs';
import { svgTexts } from './support/common.mjs';

const FEHLER = [TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER];

async function personalSeite(s, ident = 'mc-ui') {
  await s.open('hr', ident, { charts: 2 });
  await s.chart('containerColumnBar');
  await s.page.waitForTimeout(1200);  // Seite verschiebt sich, solange Diagramme noch laden
}

test('F19 - Tickets je Bearbeiter: Säulen für nicht zugewiesen 2 / Anna 3 / Berta 3, nur Vorname als Beschriftung (Q28), Achsentitel, keine Legende, Tooltip', async (s) => {
  const { page } = s;
  await personalSeite(s);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), 'Human Resource Management');
  const c = await s.chart('containerColumnBar');
  assert.equal(c.title, 'Issues by Assignee');
  assert.equal(c.type, 'column');
  // Q28: nur der Vorname ("Anna", nicht "Anna Alpha"); nicht zugewiesen als eigene Säule "unassigned"
  assert.deepEqual(c.categories, ['unassigned', 'Anna', 'Berta']);
  assert.equal(c.series.length, 1);
  assert.deepEqual(c.series[0].points.map((p) => p.y), [2, 3, 3]);
  const ids = c.series[0].points.map((p) => p.config.user_id);
  assert.equal(ids[0], 0, 'nicht zugewiesen trägt die Nutzer-ID 0');
  assert.ok(ids[1] > 0 && ids[2] > 0 && ids[1] !== ids[2]);
  const optionen = await s.evalChart('containerColumnBar', (ch) => ({ legende: ch.options.legend.enabled, yTitel: ch.options.yAxis.title.text, drehung: ch.options.xAxis.labels.rotation, min: ch.options.yAxis.min }));
  assert.equal(optionen.legende, false);
  assert.equal(optionen.yTitel, 'Count of Issues');
  assert.equal(optionen.drehung, -45);
  const texte = await svgTexts(page, '#containerColumnBar');
  for (const t of ['Issues by Assignee', 'unassigned', 'Anna', 'Berta', 'Count of Issues', '2', '3']) assert.ok(texte.includes(t), `Text "${t}" fehlt: ${texte.join(' | ')}`);
  assert.equal(await s.hoverPoint('containerColumnBar', 0, 0), 'unassignedtask(s): 2');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerColumnBar', 0, 1), 'Annatask(s): 3');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerColumnBar', 0, 2), 'Bertatask(s): 3');
}, { allowPageErrors: FEHLER });

test('F19 - Klick auf eine Säule öffnet die Ticketliste des Bearbeiters in einem neuen Fenster (Anna: M1 M2 M6, Berta: M3 M5 S1; nicht zugewiesen: Nutzer 0, leere Liste)', async (s) => {
  const { page } = s;
  await personalSeite(s);
  const c = await s.chart('containerColumnBar');
  const ids = c.series[0].points.map((p) => p.config.user_id);
  const klick = async (index) => {
    const p = await s.pointPos('containerColumnBar', 0, index);
    const popup = await s.popupAfter(() => page.mouse.click(p.x, p.y));
    await popup.waitForLoadState('load').catch(() => {});
    await popup.waitForSelector('#content', { timeout: 20000 });
    return popup;
  };
  const betreffe = (popup) => popup.evaluate(() => [...document.querySelectorAll('table.issues tbody tr.issue td.subject')].map((td) => td.textContent.trim()).sort());
  const zeilen = [[1, ['[mc-ui] M1', '[mc-ui] M2', '[mc-ui] M6']], [2, ['[mc-ui] M3', '[mc-ui] M5', '[mc-ui] S1']]];
  for (const [index, erwartet] of zeilen) {
    const popup = await klick(index);
    assert.ok(popup.url().includes(`/projects/mc-ui/issues?set_filter=1&f%5B%5D=status_id&op%5Bstatus_id%5D=*&f%5B%5D=assigned_to_id&op%5Bassigned_to_id%5D=%3D&v%5Bassigned_to_id%5D%5B%5D=${ids[index]}&`), popup.url());
    await popup.waitForSelector('table.issues', { timeout: 20000 });
    assert.deepEqual(await betreffe(popup), erwartet);
    await popup.close();
  }
  // Ist: für "nicht zugewiesen" wird als Filterwert die Nutzer-ID 0 gesetzt; Redmine findet dazu keine Tickets (leere Liste)
  const popup = await klick(0);
  assert.ok(popup.url().includes('v%5Bassigned_to_id%5D%5B%5D=0&'), popup.url());
  assert.deepEqual(await betreffe(popup), []);
  assert.equal(await popup.locator('p.nodata').count(), 1, 'Hinweis "Keine Daten"');
  await popup.close();
}, { allowPageErrors: FEHLER });

test('F20 - Gestapelter Balken je Bearbeiter und Status bleibt leer (Q04): "Unexpected token \'&\'" im zweiten Skript, #containerStackedBar ohne Inhalt, übrige Diagramme laufen weiter', async (s) => {
  const { page } = s;
  await personalSeite(s);
  await page.waitForTimeout(1500);
  // Ist (Q04): Reihendaten sind als HTML-maskiertes Ruby-Array im Skript ("&quot;{y: ..."), das Skript bricht mit einem Syntaxfehler ab
  assert.ok(s.pageErrors.some((e) => STAPEL_FEHLER.test(e)), `Syntaxfehler fehlt: ${s.pageErrors.join(' | ')}`);
  assert.equal(await page.locator('#containerStackedBar').count(), 1, 'der Container ist da');
  assert.equal(await page.locator('#containerStackedBar *').count(), 0, 'Container bleibt leer');
  assert.equal(await page.locator('#containerStackedBar svg').count(), 0);
  const quelle = await page.evaluate(() => [...document.querySelectorAll('script:not([src])')].map((x) => x.textContent).find((t) => t.includes("renderTo: 'containerStackedBar'")));
  assert.ok(quelle, 'Skript des gestapelten Balkens vorhanden');
  assert.match(quelle, /data: \[\s*\[&quot;\{y: \d+, user_id: \d+, issue_status_id: \d+\},&quot;/);
  // Die Säulen und der Fortschrittsbalken (eigene Skripte) sind davon nicht betroffen
  assert.deepEqual((await s.charts()).map((c) => c.id).sort(), ['containerColumnBar', 'progressbar']);
  assert.equal(await page.locator('.central_charts .highcharts-container').count(), 1, 'im Diagrammbereich nur das Säulendiagramm');
}, { allowPageErrors: FEHLER });

test('F21 - Personal-Seite eines Projekts ohne Tickets (Leer): Hinweis "No issues were found.", keine Diagramme, Highcharts-Fehler 13 und kein Fortschrittsbalken (Ist)', async (s) => {
  const { page } = s;
  await s.open('hr', 'mc-ui-leer', { progress: false });
  await page.waitForTimeout(2500);
  assert.equal((await page.locator('#errorExplanation').innerText()).trim(), 'No issues were found.');
  assert.equal(await page.locator('.central_charts h2').count(), 0);
  assert.equal(await page.locator('.central_charts .highcharts-container').count(), 0, 'keine Diagramme');
  // Ist: die Skripte laufen auch ohne Tickets, die Container fehlen: Highcharts-Fehler 13; der Fortschrittsbalken wird danach nicht mehr gezeichnet
  assert.ok(s.pageErrors.some((e) => HC13_FEHLER.test(e)), `Highcharts-Fehler 13 fehlt: ${s.pageErrors.join(' | ')}`);
  assert.equal(await page.locator('#progressbar svg').count(), 0, 'kein Fortschrittsbalken');
  assert.equal(await page.locator('nav#menu ul li a').count(), 3, 'Menüleiste ist da');
  assert.equal(await page.locator('nav#menu a.menu_selected').innerText(), 'Human Resource Management');
  // Hauptprojekt mit Tickets zum Vergleich: der Fortschrittsbalken ist da
  await s.open('hr', 'mc-ui', { charts: 2 });
  assert.equal(await page.locator('#progressbar svg').count(), 1);
}, { allowPageErrors: FEHLER });

run();
