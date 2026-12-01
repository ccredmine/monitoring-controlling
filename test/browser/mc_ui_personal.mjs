// Browser-Tests F19-F21 (Seite "Human Resource Management": Tickets je Bearbeiter, gestapelter Balken, Projekt ohne Tickets).
// Ist-Verhalten, auch wo fehlerhaft (Q03, Q28, F21); F20 nach Behebung von Q04. Voraussetzung: Testwelt aus support/seed_world.rb
// (Bearbeiter: nicht zugewiesen 2 = M4 + S2, Anna 3 = M1 M2 M6, Berta 3 = M3 M5 S1).
import { test, run, assert, TOOLTIP_FEHLER, HC13_FEHLER } from './support/harness.mjs';
import { svgTexts, STATUS, XSS_STATUS, chartText, gezeichnet } from './support/common.mjs';

const FEHLER = [TOOLTIP_FEHLER, HC13_FEHLER];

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

test('F20 - Gestapelter Balken je Bearbeiter und Status (Q04 behoben): sechs Reihen mit den richtigen Zahlen je Bearbeiter, Tooltip "<Status>: <n>", Klick öffnet die gefilterte Ticketliste, kein Skriptfehler', async (s) => {
  const { page } = s;
  await personalSeite(s);
  const c = await s.chart('containerStackedBar');
  assert.equal(c.type, 'bar');
  assert.equal(c.title, 'Assignee and issues by situation');
  assert.deepEqual(c.categories, ['unassigned', 'Anna', 'Berta']);
  // Segmente: Neu = Anna 3 (M1 M2 M6) + Berta 1 (S1); In Bearbeitung = nicht zugewiesen 1 (M4); Erledigt = nicht zugewiesen 1 (S2) + Berta 2 (M3 M5)
  const erwartet = {
    [STATUS.neu]: [0, 3, 1], [STATUS.arbeit]: [1, 0, 0], [STATUS.geloest]: [0, 0, 0],
    [STATUS.feedback]: [0, 0, 0], [STATUS.erledigt]: [1, 0, 2], [STATUS.abgewiesen]: [0, 0, 0],
  };
  assert.equal(c.series.length, 6, 'eine Reihe je Status');
  assert.deepEqual(c.series.map((x) => x.name).sort(), Object.keys(erwartet).sort());
  const spalten = (await s.chart('containerColumnBar')).series[0].points.map((p) => p.config.user_id);
  for (const [name, werte] of Object.entries(erwartet)) {
    const reihe = c.series.find((x) => x.name === name);
    assert.deepEqual(reihe.points.map((p) => p.y), werte, `Reihe ${name}`);
    assert.deepEqual(reihe.points.map((p) => p.config.user_id), spalten, `Bearbeiter-IDs der Reihe ${name}`);
    assert.equal(new Set(reihe.points.map((p) => p.config.issue_status_id)).size, 1, `eine Status-ID in Reihe ${name}`);
  }
  const statusId = (name) => c.series.find((x) => x.name === name).points[0].config.issue_status_id;
  assert.equal(new Set(Object.keys(erwartet).map(statusId)).size, 6, 'sechs verschiedene Status-IDs');
  // Gezeichnet: ein SVG im Container, die übrigen Diagramme sind weiter da
  assert.equal(await page.locator('#containerStackedBar svg').count(), 1);
  assert.equal(await page.locator('.central_charts .highcharts-container').count(), 2, 'Säulen und gestapelter Balken');
  assert.deepEqual((await s.charts()).map((x) => x.id).sort(), ['containerColumnBar', 'containerStackedBar', 'progressbar']);
  const texte = await svgTexts(page, '#containerStackedBar');
  for (const t of ['Assignee and issues by situation', 'unassigned', 'Anna', 'Berta', 'Count of Issues', STATUS.neu, STATUS.erledigt]) assert.ok(texte.includes(t), `Text "${t}" fehlt: ${texte.join(' | ')}`);
  // Tooltip "<Status>: <n>"
  const index = (name) => c.series.findIndex((x) => x.name === name);
  assert.equal(await s.hoverPoint('containerStackedBar', index(STATUS.neu), 1), `${STATUS.neu}: 3`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerStackedBar', index(STATUS.erledigt), 2), `${STATUS.erledigt}: 2`);
  await page.mouse.move(2, 2);
  // Klick auf ein Segment öffnet die Ticketliste mit Status- und Bearbeiter-Filter
  const klick = async (status, bearbeiter) => {
    const p = await s.pointPos('containerStackedBar', index(status), bearbeiter);
    const popup = await s.popupAfter(() => page.mouse.click(p.x, p.y));
    await popup.waitForLoadState('load').catch(() => {});
    await popup.waitForSelector('#content', { timeout: 20000 });
    await popup.waitForSelector('table.issues', { timeout: 20000 });
    return popup;
  };
  const betreffe = (popup) => popup.evaluate(() => [...document.querySelectorAll('table.issues tbody tr.issue td.subject')].map((td) => td.textContent.trim()).sort());
  const faelle = [[STATUS.neu, 1, ['[mc-ui] M1', '[mc-ui] M2', '[mc-ui] M6']], [STATUS.erledigt, 2, ['[mc-ui] M3', '[mc-ui] M5']], [STATUS.neu, 2, ['[mc-ui] S1']]];
  for (const [status, bearbeiter, betreffeErwartet] of faelle) {
    const popup = await klick(status, bearbeiter);
    const erwarteteUrl = `/projects/mc-ui/issues?set_filter=1&f%5B%5D=status_id&op%5Bstatus_id%5D=%3D&v%5Bstatus_id%5D%5B%5D=${statusId(status)}&f%5B%5D=assigned_to_id&op%5Bassigned_to_id%5D=%3D&v%5Bassigned_to_id%5D%5B%5D=${spalten[bearbeiter]}&`;
    assert.ok(popup.url().includes(erwarteteUrl), popup.url());
    assert.deepEqual(await betreffe(popup), betreffeErwartet, `${status} / ${c.categories[bearbeiter]}`);
    await popup.close();
  }
  assert.deepEqual(s.pageErrors.filter((e) => !TOOLTIP_FEHLER.test(e)), [], 'kein Skriptfehler außer dem bekannten Q03');
}, { allowPageErrors: FEHLER });

test('F19 F20 - Q01: Vorname (30 Zeichen) und Gruppenname mit Skriptende werden als Text beschriftet, in beiden Diagrammen; kein Dialog, kein eingeschleustes Element', async (s) => {
  const { page } = s;
  const VORNAME = '</script><svg onload=alert(1)>';
  const GRUPPE = '</script><img src=x onerror=alert(2)>';
  assert.equal(VORNAME.length, 30, 'der Vorname darf in Redmine höchstens 30 Zeichen haben');
  await s.open('hr', 'mc-ui-xss', { charts: 2 });
  await s.chart('containerColumnBar');
  const stapel = await s.chart('containerStackedBar');
  await page.waitForTimeout(1500);
  // Reihenfolge der Abfrage: Gruppe (Vorname leer) vor dem Nutzer
  const namen = [GRUPPE, VORNAME];
  const saeulen = await s.chart('containerColumnBar');
  assert.deepEqual(saeulen.categories, namen);
  assert.deepEqual(stapel.categories, namen);
  assert.deepEqual(saeulen.series[0].points.map((p) => p.y), [1, 2]);
  // Highcharts 2.2.5 wertet <...> in Achsenbeschriftungen als Auszeichnung aus und lässt unbekannte Tags weg: die
  // Beschriftung bleibt hier leer (Darstellung der Bibliothek, kein Skript); die Kategorien selbst sind der Name als Text.
  for (const id of ['containerColumnBar', 'containerStackedBar']) {
    const texte = await svgTexts(page, `#${id}`);
    for (const t of namen) assert.ok(!texte.some((x) => x.includes('onerror') || x.includes('onload')), `Angriffstext als Beschriftung in ${id}: ${texte.join(' | ')}`);
  }
  // Nichts wurde eingeschleust oder ausgeführt
  assert.equal(s.dialogs.length, 0, `Dialog geöffnet: ${JSON.stringify(s.dialogs)}`);
  assert.equal(await page.locator('svg[onload], img[onerror]').count(), 0, 'kein eingeschleustes Element');
  assert.equal(await page.locator('.central_charts .highcharts-container').count(), 2, 'beide Diagramme sind gezeichnet');
  assert.equal(await page.locator('.central_charts a[href^="javascript"], .central_charts tspan[onclick]').count(), 0, 'kein Link im Diagramm');
  assert.deepEqual(s.pageErrors.filter((e) => !TOOLTIP_FEHLER.test(e)), [], 'kein Skriptfehler außer dem bekannten Q03');
}, { allowPageErrors: FEHLER });

test('F20 - Q19: Statusname mit Skriptende bleibt Reihenname im gestapelten Balken; kein Dialog, kein eingeschleustes Element', async (s) => {
  const { page } = s;
  await s.renameStatus(STATUS.neu, XSS_STATUS);
  await personalSeite(s, 'mc-ui-xss');
  const stapel = await s.chart('containerStackedBar');
  assert.deepEqual(stapel.series.map((r) => r.name).sort(), [chartText(XSS_STATUS), STATUS.arbeit, STATUS.geloest, STATUS.feedback, STATUS.erledigt, STATUS.abgewiesen].sort());
  const reihe = stapel.series.find((r) => r.name === chartText(XSS_STATUS));
  assert.ok(gezeichnet(await svgTexts(page, '#containerStackedBar')).includes(XSS_STATUS), 'Legende zeigt den Statusnamen als Text');
  assert.equal(reihe.points.reduce((summe, p) => summe + p.y, 0), 3, 'drei Tickets mit dem umbenannten Status (X1 X2 X3)');
  assert.equal(s.dialogs.length, 0, `Dialog geöffnet: ${JSON.stringify(s.dialogs)}`);
  assert.equal(await page.locator('svg[onload], img[onerror]').count(), 0, 'kein eingeschleustes Element');
  assert.deepEqual(s.pageErrors.filter((e) => !TOOLTIP_FEHLER.test(e)), [], 'kein Skriptfehler außer dem bekannten Q03');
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
