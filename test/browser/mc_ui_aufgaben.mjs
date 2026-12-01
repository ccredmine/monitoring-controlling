// Browser-Tests F08-F15 (Seite "Tasks Management": Statusdiagramme, Tracker, Management, Überfällige, Projekt ohne Tickets).
// Ist-Verhalten, auch wo fehlerhaft (Q13, Q14, Q26). Voraussetzung: Testwelt aus support/seed_world.rb
// (mc-ui mit Unterprojekt: 8 Tickets, 5 offen, 3 geschlossen, 2 überfällig; Neu 4, In Bearbeitung 1, Erledigt 3).
import { test, run, assert, HC13_FEHLER, eventually } from './support/harness.mjs';
import { svgTexts, chartText, gezeichnet, XSS_PROJEKT, XSS_STATUS, XSS_TRACKER, TRACKER } from './support/common.mjs';

const STATUS_ALLE = ['Neu', 'In Bearbeitung', 'Gelöst', 'Feedback', 'Erledigt', 'Abgewiesen'];

/** Öffnet die Aufgaben-Seite und wartet, bis alle sieben Diagramme (mit Fortschrittsbalken) gezeichnet und stabil sind. */
async function aufgabenSeite(s, ident = 'mc-ui') {
  await s.open('tasks', ident, { charts: 7 });
  await s.chart('delayedissues');
  await s.page.waitForTimeout(1200);  // Seite verschiebt sich, solange Diagramme noch laden
}

/** Zeilen (Betreff) der Ticketliste in einem Fenster, nach dem Laden. */
async function listeBetreffe(popup) {
  await popup.waitForSelector('table.issues', { timeout: 20000 });
  return popup.evaluate(() => [...document.querySelectorAll('table.issues tbody tr.issue td.subject')].map((td) => td.textContent.trim()).sort());
}

test('F08 F09 - Statusübersicht: Überschrift mit Gesamtzahl und überfälligen Tickets, Tortendiagramm mit sechs Status und Prozentbeschriftung', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), 'Tasks by Statuses - 8 task(s), 2 overdue(s)');
  const torte = await s.chart('container');
  assert.equal(torte.title, '[mc-ui] Hauptprojekt');
  assert.equal(torte.series.length, 1);
  assert.equal(torte.series[0].type, 'pie');
  assert.deepEqual(torte.series[0].points.map((p) => [p.name, p.y]), [['Neu', 4], ['In Bearbeitung', 1], ['Gelöst', 0], ['Feedback', 0], ['Erledigt', 3], ['Abgewiesen', 0]]);
  const texte = await svgTexts(page, '#container');
  for (const t of ['Neu: 50.00 %', 'In Bearbeitung: 12.50 %', 'Gelöst: 0.00 %', 'Feedback: 0.00 %', 'Erledigt: 37.50 %', 'Abgewiesen: 0.00 %']) {
    assert.ok(texte.includes(t), `Beschriftung "${t}" fehlt: ${texte.join(' | ')}`);
  }
});

test('F08 F09 F10 F11 F12 - Q19: Projekt-, Status- und Trackername mit Skriptende, Link und Fettschrift bleiben Text in allen Aufgaben-Diagrammen; kein Dialog, kein Link im Diagramm', async (s) => {
  const { page } = s;
  await s.renameStatus('Neu', XSS_STATUS);
  await aufgabenSeite(s, 'mc-ui-xss');
  const torte = await s.chart('container');
  assert.equal(torte.title, chartText(XSS_PROJEKT));
  assert.deepEqual(torte.series[0].points.map((p) => [p.name, p.y]), [[chartText(XSS_STATUS), 3], ['In Bearbeitung', 0], ['Gelöst', 0], ['Feedback', 0], ['Erledigt', 0], ['Abgewiesen', 0]]);
  const saeulen = await s.chart('containerColumn');
  assert.equal(saeulen.series[0].name, chartText(XSS_STATUS));
  assert.deepEqual(saeulen.categories, [chartText(XSS_STATUS), 'In Bearbeitung', 'Gelöst', 'Feedback', 'Erledigt', 'Abgewiesen']);
  const tracker = await s.chart('categoryPie');
  assert.equal(tracker.title, chartText(XSS_PROJEKT));
  assert.deepEqual(tracker.series[0].points.map((p) => [p.name, p.y]), [[TRACKER.fehler, 2], [chartText(XSS_TRACKER), 1]]);
  const stapel = await s.chart('categoryStackedColumn');
  assert.equal(stapel.title, chartText(XSS_PROJEKT));
  assert.deepEqual(stapel.categories, [TRACKER.fehler, chartText(XSS_TRACKER)]);
  // Gezeichnet erscheinen die Namen unverändert als Text (Titel, Legende der Säulen, Achsenbeschriftung)
  const texte = gezeichnet([...await svgTexts(page, '#container'), ...await svgTexts(page, '#containerColumn'), ...await svgTexts(page, '#categoryPie'), ...await svgTexts(page, '#categoryStackedColumn')]);
  for (const t of [XSS_PROJEKT, XSS_STATUS, XSS_TRACKER]) assert.ok(texte.some((x) => x.includes(t)), `Text "${t}" fehlt: ${texte.join(' | ')}`);
  // Nichts wurde eingeschleust oder ausgeführt (auch kein Link aus dem Projektnamen)
  assert.equal(s.dialogs.length, 0, `Dialog geöffnet: ${JSON.stringify(s.dialogs)}`);
  assert.equal(await page.locator('svg[onload], img[onerror]').count(), 0, 'kein eingeschleustes Element');
  assert.equal(await page.locator('.central_charts a[href^="javascript"], .central_charts tspan[onclick], .central_charts [onclick]').count(), 0, 'kein Link im Diagramm');
  assert.deepEqual(s.pageErrors, [], 'kein Skriptfehler');
});

test('F09 - Statustorte: Tooltip "Name: n task(s)", Klick wählt die Scheibe (herausgezogen), zweiter Klick hebt sie wieder auf', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  assert.equal(await s.hoverPoint('container', 0, 0), 'Neu: 4 task(s)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('container', 0, 4), 'Erledigt: 3 task(s)');
  const zustand = () => s.evalChart('container', (c) => c.series[0].data.map((d) => [d.name, !!d.selected, !!d.sliced]));
  assert.deepEqual((await zustand())[0], ['Neu', false, false]);
  const p = await s.pointPos('container', 0, 0);
  await page.mouse.click(p.x, p.y);
  await eventually(async () => { assert.deepEqual((await zustand())[0], ['Neu', true, true]); });
  await page.mouse.click(p.x, p.y);
  await eventually(async () => { assert.deepEqual((await zustand())[0], ['Neu', false, false]); });
  // Die Torte öffnet kein Fenster (anders als die Säulen, F10)
  assert.equal(s.popups.length, 0);
});

test('F10 - Statussäulen: eine Reihe je Status mit Zahl als Beschriftung, Legende, Tooltip (<br/> ohne Trenner im SVG-Text)', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  const saeulen = await s.chart('containerColumn');
  assert.equal(saeulen.title, 'Tasks by Statuses');
  assert.deepEqual(saeulen.series.map((r) => r.name), STATUS_ALLE);
  assert.deepEqual(saeulen.series.map((r) => r.points[0].y), [4, 1, 0, 0, 3, 0]);
  assert.deepEqual(saeulen.series.map((r) => r.type), Array(6).fill('column'));
  assert.deepEqual(saeulen.series.map((r) => r.color), ['#4572A7', '#AA4643', '#89A54E', '#80699B', '#3D96AE', '#DB843D']);
  const texte = await svgTexts(page, '#containerColumn');
  for (const status of STATUS_ALLE) assert.ok(texte.includes(status), `Legende ${status}`);
  // Zahlenbeschriftungen an den Säulen und Achsentitel "task(s)"
  for (const zahl of ['4', '1', '3', '0']) assert.ok(texte.includes(zahl), `Zahl ${zahl}`);
  assert.ok(texte.includes('task(s)'), 'Achsentitel');
  assert.equal(await s.hoverPoint('containerColumn', 0, 0), 'Neutask(s) 4');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerColumn', 4, 0), 'Erledigttask(s) 3');
});

test('F10 - Klick auf die Säule "Neu" und "Erledigt" öffnet die Ticketliste des Projekts mit Statusfilter in einem neuen Fenster', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  const klick = async (index) => {
    const p = await s.pointPos('containerColumn', index, 0);
    return s.popupAfter(() => page.mouse.click(p.x, p.y));
  };
  const neu = await klick(0);
  assert.match(neu.url(), /\/projects\/mc-ui\/issues\?set_filter=1&f%5B%5D=status_id&op%5Bstatus_id%5D=%3D&v%5Bstatus_id%5D%5B%5D=\d+&/);
  assert.match(neu.url(), /group_by=$/);
  assert.deepEqual(await listeBetreffe(neu), ['[mc-ui] M1', '[mc-ui] M2', '[mc-ui] M6', '[mc-ui] S1']);
  assert.equal(await neu.locator('table.issues tbody tr.issue td.status', { hasText: /^Neu$/ }).count(), 4);
  await neu.close();
  const erledigt = await klick(4);
  assert.deepEqual(await listeBetreffe(erledigt), ['[mc-ui] M3', '[mc-ui] M5', '[mc-ui] S2']);
  assert.equal(await erledigt.locator('table.issues tbody tr.issue td.status', { hasText: /^Erledigt$/ }).count(), 3);
  await erledigt.close();
  // Die Ausgangsseite bleibt unverändert
  assert.match(page.url(), /\/home_monitoring_controlling_project\/index\/mc-ui$/);
});

test('F11 - Trackerverteilung: Überschrift "Tasks by Category", Torte Fehler 5 / Feature 3 mit Prozent, Tooltip', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  const koepfe = await page.locator('.double_charts h2').allInnerTexts();
  assert.deepEqual(koepfe.map((t) => t.trim()), ['Tasks by Category', 'Tasks Management']);
  const torte = await s.chart('categoryPie');
  assert.equal(torte.title, '[mc-ui] Hauptprojekt');
  assert.deepEqual(torte.series[0].points.map((p) => [p.name, p.y]), [['Fehler', 5], ['Feature', 3]]);
  const texte = await svgTexts(page, '#categoryPie');
  assert.ok(texte.includes('Fehler: 62.50 %'));
  assert.ok(texte.includes('Feature: 37.50 %'));
  assert.equal(await s.hoverPoint('categoryPie', 0, 0), 'Fehler: 5 task(s)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('categoryPie', 0, 1), 'Feature: 3 task(s)');
});

test('F12 - Gestapelte Säulen je Tracker: "To be delivered" rot 2/3, "Delivered" blau 3/0, Prozentstapel, Legende umgekehrt, Tooltip mit Prozent', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  const c = await s.chart('categoryStackedColumn');
  assert.equal(c.subtitle, 'Tasks by Category');
  assert.equal(c.title, '[mc-ui] Hauptprojekt');
  assert.deepEqual(c.categories, ['Fehler', 'Feature']);
  assert.deepEqual(c.series.map((r) => [r.name, r.color, r.points.map((p) => p.y)]), [
    ['To be delivered', '#AA4643', [2, 3]],
    ['Delivered', '#4572A7', [3, 0]],
  ]);
  const optionen = await s.evalChart('categoryStackedColumn', (ch) => ({ stapel: ch.options.plotOptions.column.stacking, umgekehrt: ch.options.legend.reversed }));
  assert.equal(optionen.stapel, 'percent');
  assert.equal(optionen.umgekehrt, true);
  const texte = await svgTexts(page, '#categoryStackedColumn');
  // Legende in umgekehrter Reihenfolge (Delivered zuerst), Achse 0-100 %
  assert.ok(texte.indexOf('Delivered') >= 0 && texte.indexOf('Delivered') < texte.indexOf('To be delivered'), `Legende: ${texte.join(' | ')}`);
  for (const t of ['Fehler', 'Feature', '0', '25', '50', '75', '100']) assert.ok(texte.includes(t), `Achsenwert ${t}`);
  assert.equal(await s.hoverPoint('categoryStackedColumn', 0, 0), 'To be delivered: 2 (40%)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('categoryStackedColumn', 1, 0), 'Delivered: 3 (60%)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('categoryStackedColumn', 0, 1), 'To be delivered: 3 (100%)');
});

test('F13 - Management-Torte: 6 manageable (mit Fälligkeit) / 2 unmanageable (ohne), Tooltip "of 8" (Q06 löst Q14), Seitenhinweise und Dialog mit M4 und S2', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  assert.equal((await page.locator('.double_charts h2').nth(1).innerText()).trim(), 'Tasks Management');
  const c = await s.chart('managementissues');
  assert.equal(c.title, 'Manageable Tasks');
  // Q26: der Reihenname ist fest portugiesisch im Quelltext, nicht übersetzt
  assert.equal(c.series[0].name, 'Tarefas por Situação');
  assert.deepEqual(c.series[0].points.map((p) => [p.name, p.y]), [['Manageable(s)', 6], ['Unmanageable(s)', 2]]);
  const texte = await svgTexts(page, '#managementissues');
  for (const t of ['75.00 %', '25.00 %', 'Manageable(s)', 'Unmanageable(s)']) assert.ok(texte.includes(t), `Text ${t}`);
  // Q06 (löst Q14): der Nenner im Tooltip ist die Zahl der sichtbaren Tickets im ganzen Teilbaum (6 + 2 = 8); vorher 6 (nur Hauptprojekt)
  assert.equal(await s.hoverPoint('managementissues', 0, 1), 'Unmanageable(s): 2 task(s) of 8');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('managementissues', 0, 0), 'Manageable(s): 6 task(s) of 8');
  const hinweise = (await page.locator('.mini_note').first().innerText()).replace(/\s+/g, ' ').trim();
  assert.equal(hinweise, 'Manageable(s): 6 Tasks with due date. Unmanageable(s): 2 Tasks without due date.');

  // Dialog (Q03: Redmines showModal statt Thickbox): Titel, Schließen-Knopf, Ticketlinks mit ID und Betreff
  const link = page.locator('a.mc-modal-link', { hasText: 'Unmanageable(s): 2' });
  assert.equal(await link.getAttribute('href'), '#hiddenModalContentUnmanageable');
  const dialog = page.locator('.ui-dialog.modal', { has: page.locator('#hiddenModalContentUnmanageable') });
  assert.equal(await page.locator('#hiddenModalContentUnmanageable').isVisible(), false, 'Liste vor dem Klick versteckt');
  assert.equal(await page.locator('.ui-widget-overlay').count(), 0);
  await link.click();
  await dialog.waitFor({ state: 'visible' });
  assert.equal((await dialog.locator('.ui-dialog-title').innerText()).trim(), 'Unmanageable(s): 2');
  const eintraege = await page.locator('#hiddenModalContentUnmanageable a').evaluateAll((as) => as.map((a) => [a.textContent.trim(), a.getAttribute('href')]));
  assert.equal(eintraege.length, 2);
  assert.match(eintraege[0][0], /^\d+ - \[mc-ui\] M4$/);
  assert.match(eintraege[1][0], /^\d+ - \[mc-ui\] S2$/);
  assert.match(eintraege[0][1], /^\/issues\/\d+$/);
  assert.equal(eintraege[0][1], '/issues/' + eintraege[0][0].split(' - ')[0]);
  assert.equal(await page.locator('.ui-widget-overlay').count(), 1, 'abgedunkelte Fläche');
  const breite = (await dialog.boundingBox()).width;
  assert.ok(breite >= 590 && breite <= 620, `Breite etwa 600 px: ${breite}`);
  // Schließen über das "x", dann erneut öffnen und mit Escape schließen
  await dialog.locator('.ui-dialog-titlebar-close').click();
  await eventually(async () => {
    assert.equal(await dialog.isVisible(), false);
    assert.equal(await page.locator('.ui-widget-overlay').count(), 0);
  });
  await link.click();
  await dialog.waitFor({ state: 'visible' });
  await page.keyboard.press('Escape');
  await eventually(async () => { assert.equal(await dialog.isVisible(), false); });
  // Ein Klick auf einen Ticketlink im Dialog führt zur Ticketseite
  await link.click();
  await dialog.waitFor({ state: 'visible' });
  await Promise.all([page.waitForURL(/\/issues\/\d+$/), page.locator('#hiddenModalContentUnmanageable a').first().click()]);
  assert.match(await page.locator('#content').innerText(), /\[mc-ui\] M4/);
  // Q23, Q31: keine fehlgeschlagene Anfrage (Ladebild) und keine Konsolenmeldung zu "unload"
  assert.deepEqual(s.failedRequests, []);
  assert.ok(!s.responses.some((r) => /loadingAnimation/.test(r.url)), 'kein Ladebild angefragt');
  assert.deepEqual(s.consoleErrors.filter((m) => /unload|Permissions policy/i.test(m)), []);
});

test('F13 F14 - Q06: Tooltip-Nenner zählen nur sichtbare Tickets (Rolle ohne private Tickets sieht 3 von 5 im Teilbaum, Hauptprojekt allein hat 2 Tickets)', async (s) => {
  const { page } = s;
  await aufgabenSeite(s, 'mc-ui-privat');
  assert.equal((await page.locator('.central_charts h2').first().innerText()).trim(), 'Tasks by Statuses - 3 task(s), 0 overdue(s)');
  // sichtbar: PR1 (T+1), PS1 (T+3) mit Fälligkeit, PS2 ohne; PR2 und PS3 sind privat
  assert.deepEqual((await s.chart('managementissues')).series[0].points.map((p) => [p.name, p.y]), [['Manageable(s)', 2], ['Unmanageable(s)', 1]]);
  assert.equal(await s.hoverPoint('managementissues', 0, 0), 'Manageable(s): 2 task(s) of 3');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('managementissues', 0, 1), 'Unmanageable(s): 1 task(s) of 3');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('delayedissues', 0, 2), 'To be delivered: 2 task(s) of 2 Manageable(s)');
  assert.ok(!(await page.content()).includes('[mc-ui] PR2'), 'privates Ticket nicht im HTML');
  assert.ok(!(await page.content()).includes('[mc-ui] PS3'), 'privates Ticket nicht im HTML');
}, { user: 'entwickler' });

test('F13 F14 - Q06: Manager sieht alle fünf Tickets des Teilbaums, Nenner 5 (Hauptprojekt allein hat 2)', async (s) => {
  const { page } = s;
  await aufgabenSeite(s, 'mc-ui-privat');
  assert.equal((await page.locator('.central_charts h2').first().innerText()).trim(), 'Tasks by Statuses - 5 task(s), 0 overdue(s)');
  assert.equal(await s.hoverPoint('managementissues', 0, 0), 'Manageable(s): 4 task(s) of 5');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('delayedissues', 0, 2), 'To be delivered: 4 task(s) of 4 Manageable(s)');
});

test('F14 - Überfällig-Torte: Delivered 1 / Overdue 2 / To be delivered 2, Prozent bezogen auf 5, Tooltip "of 6 Manageable(s)" (Q13, Q14), Dialog sortiert mit Verzug in Rot', async (s) => {
  const { page } = s;
  await aufgabenSeite(s);
  const c = await s.chart('delayedissues');
  assert.equal(c.title, 'Overdue Tasks');
  assert.equal(c.series[0].name, 'Tarefas atrasadas');  // Q26: fester portugiesischer Reihenname
  // Q13: das geschlossene M5 mit Fälligkeit in der Zukunft fehlt: 1 + 2 + 2 = 5 statt 6 Manageable
  assert.deepEqual(c.series[0].points.map((p) => [p.name, p.y]), [['Delivered', 1], ['Overdue', 2], ['To be delivered', 2]]);
  const texte = await svgTexts(page, '#delayedissues');
  for (const t of ['20.00 %', '40.00 %', 'Delivered', 'Overdue', 'To be delivered']) assert.ok(texte.includes(t), `Text ${t}`);
  assert.equal(await s.hoverPoint('delayedissues', 0, 1), 'Overdue: 2 task(s) of 6 Manageable(s)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('delayedissues', 0, 0), 'Delivered: 1 task(s) of 6 Manageable(s)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('delayedissues', 0, 2), 'To be delivered: 2 task(s) of 6 Manageable(s)');
  const hinweise = (await page.locator('.mini_note').nth(1).innerText()).replace(/\s+/g, ' ').trim();
  assert.equal(hinweise, 'Delivered: 1 Overdue: 2 To be delivered: 2');

  const link = page.locator('a.mc-modal-link', { hasText: 'Overdue: 2' });
  assert.equal(await link.getAttribute('title'), 'Overdue(2)');
  assert.equal(await link.getAttribute('href'), '#hiddenModalContentOverdue');
  const dialog = page.locator('.ui-dialog.modal', { has: page.locator('#hiddenModalContentOverdue') });
  assert.equal(await page.locator('#hiddenModalContentOverdue').isVisible(), false, 'Liste vor dem Klick versteckt');
  await link.click();
  await dialog.waitFor({ state: 'visible' });
  assert.equal((await dialog.locator('.ui-dialog-title').innerText()).trim(), 'Overdue(2)');
  const zeilen = await page.locator('#hiddenModalContentOverdue > div').evaluateAll((ds) => ds.map((d) => ({
    text: d.textContent.replace(/\s+/g, ' ').trim(), farbe: getComputedStyle(d.querySelector('span')).color, href: d.querySelector('a').getAttribute('href'),
  })));
  assert.equal(zeilen.length, 2);
  // erst das am längsten überfällige (M1: T-5), dann S1 (T-2)
  assert.match(zeilen[0].text, /^\d+ - \[mc-ui\] M1 - 5 day\(s\) late$/);
  assert.match(zeilen[1].text, /^\d+ - \[mc-ui\] S1 - 2 day\(s\) late$/);
  assert.equal(zeilen[0].farbe, 'rgb(255, 0, 0)');
  assert.equal(zeilen[1].farbe, 'rgb(255, 0, 0)');
  assert.match(zeilen[0].href, /^\/issues\/\d+$/);
  // Schließen über das "x"
  await dialog.locator('.ui-dialog-titlebar-close').click();
  await eventually(async () => {
    assert.equal(await dialog.isVisible(), false);
    assert.equal(await page.locator('.ui-widget-overlay').count(), 0);
  });
});

test('F15 F06 - Projekt ohne Tickets (Leer): nur der Fortschrittsbalken, Hinweis "No issues were found." statt Diagrammen, Menüleiste vorhanden', async (s) => {
  const { page } = s;
  await s.open('tasks', 'mc-ui-leer');
  await page.waitForTimeout(2000);
  assert.equal((await page.locator('#errorExplanation').innerText()).trim(), 'No issues were found.');
  assert.equal(await page.locator('#content .double_chart').count(), 0);
  assert.equal(await page.locator('#content .central_charts h2').count(), 0);
  const ids = (await s.charts()).map((c) => c.id);
  assert.deepEqual(ids, ['progressbar']);
  assert.equal(await page.locator('nav#menu ul li a').count(), 3);
  assert.equal(s.pageErrors.length, 0, `unerwartete Fehler: ${s.pageErrors.join(' | ')}`);
});

test('F15 - Q09: Oberprojekt ohne eigene Tickets (Eltern), Ticket nur im Unterprojekt (Kind): Diagramme statt "No issues were found." auf Aufgaben- und Personal-Seite', async (s) => {
  const { page } = s;
  await s.open('tasks', 'mc-ui-eltern', { charts: 7 });   // Q09: vorher Hinweis und nur der Fortschrittsbalken
  await page.waitForTimeout(1200);
  assert.equal(await page.locator('#errorExplanation').count(), 0);
  assert.equal((await page.locator('#content .central_charts h2').first().innerText()).trim(), 'Tasks by Statuses - 1 task(s), 0 overdue(s)');
  const ids = (await s.charts()).map((c) => c.id);
  assert.ok(ids.includes('container') && ids.includes('progressbar'), `Diagramme: ${ids.join(', ')}`);
  await s.open('hr', 'mc-ui-eltern', { charts: 2 });
  assert.equal(await page.locator('#errorExplanation').count(), 0);
  assert.equal(await page.locator('#content .central_charts h2').count(), 1);
  assert.ok(!s.pageErrors.some((e) => HC13_FEHLER.test(e)), 'kein Highcharts-Fehler 13 (Container sind jetzt da)');
});

test('F22 F23 - Q11: numerische Projekt-ID in der Adresse liefert 200 mit gleichem Fortschrittsbalken (vorher 500); unbekannte Kennung zeigt Redmines 404-Seite', async (s) => {
  const { page } = s;
  // numerische ID des Hauptprojekts aus der Projektliste des Ticket-Filters (Redmine: /queries/filter)
  await s.goto('/issues?set_filter=1');
  const id = await page.evaluate(async () => {
    const werte = await (await fetch('/queries/filter?name=project_id')).json();
    const v = werte.find((x) => x[0] === '[mc-ui] Hauptprojekt');
    return v && String(v[1]);
  });
  assert.match(id, /^\d+$/, 'numerische ID des Hauptprojekts gefunden');
  for (const seite of ['tasks', 'time', 'hr']) {
    const res = await s.open(seite, id);
    assert.equal(res.status(), 200, `Seite ${seite} mit ID ${id}`);   // Q11: vorher 500
    const texte = await page.evaluate(() => [...document.querySelectorAll('#progressbar text')].map((t) => t.textContent.trim()).filter(Boolean));
    assert.deepEqual(texte, ['62.50 %', '37.50 %'], `Fortschrittsbalken auf ${seite} wie bei der Kennung`);
  }
  for (const ziel of ['gibtsnicht', '987654']) {
    for (const seite of ['tasks', 'time', 'hr']) {
      const res = await s.goto(s.path(seite, ziel));
      assert.equal(res.status(), 404, `Seite ${seite} mit ${ziel}`);
      assert.equal((await page.locator('#content h2').innerText()).trim(), '404');   // Q11: Redmines render_404
      assert.equal(await page.locator('#content p#errorExplanation').count(), 1);
    }
  }
});

run();
