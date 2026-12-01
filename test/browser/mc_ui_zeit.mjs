// Browser-Tests F16-F18 (Seite "Time Management": Soll-/Ist-Stunden über die Zeit, je Version, Fehlertext ohne Fälligkeiten).
// Ist-Verhalten, auch wo fehlerhaft (Q03). Voraussetzung: Testwelt aus support/seed_world.rb. Fälligkeiten sind relativ zu heute (T):
// Soll kumuliert an T-10, T-5, T-2, T+3, T+7 = 2, 6, 9, 15, 16; Ist kumuliert 0, 5, 7.5, 10.5, 10.5 (Zeitbuchungen T-8 .. T).
import { test, run, assert, TOOLTIP_FEHLER, HC13_FEHLER } from './support/harness.mjs';
import { svgTexts, serverToday, addDays, strftime, chartText, gezeichnet, localeValue, XSS_PROJEKT } from './support/common.mjs';

const FEHLER = [TOOLTIP_FEHLER, HC13_FEHLER];

async function zeitSeite(s, ident = 'mc-ui') {
  const res = await s.open('time', ident, { charts: 3 });
  await s.chart('containerSpentHoursByVersion');
  await s.page.waitForTimeout(1200);  // Seite verschiebt sich, solange Diagramme noch laden
  return serverToday(res);
}

test('F16 - Soll/Ist über die Zeit: Flächendiagramm mit fünf Fälligkeitstagen, kumulierten Soll- und Ist-Stunden, Achsentitel und Legende', async (s) => {
  const { page } = s;
  const heute = await zeitSeite(s);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), 'Due hours and Spent hours');
  const c = await s.chart('containerSpentHours');
  assert.equal(c.title, '[mc-ui] Hauptprojekt');
  assert.equal(c.subtitle, 'Due hours and Spent hours');
  const tage = [-10, -5, -2, 3, 7].map((n) => strftime(addDays(heute, n), '%Y/%m/%d'));
  assert.deepEqual(c.categories, tage);
  assert.deepEqual(c.series.slice(0, 2).map((r) => [r.name, r.type, r.color, r.points.map((p) => p.y)]), [
    ['Estimated', 'areaspline', '#4572A7', [2, 6, 9, 15, 16]],
    ['Executed', 'areaspline', '#AA4643', [0, 5, 7.5, 10.5, 10.5]],
  ]);
  const optionen = await s.evalChart('containerSpentHours', (ch) => ({
    yTitel: ch.options.yAxis.title.text, drehung: ch.options.xAxis.labels.rotation, legende: ch.options.legend.enabled,
    marker: ch.series.slice(0, 2).map((r) => r.symbol),
  }));
  assert.equal(optionen.yTitel, 'Time (hours)');
  assert.equal(optionen.drehung, 90);
  assert.equal(optionen.legende, true);
  assert.deepEqual(optionen.marker, ['circle', 'diamond']);
  const texte = await svgTexts(page, '#containerSpentHours');
  for (const t of [...tage, 'Estimated', 'Executed', 'Time (hours)', '[mc-ui] Hauptprojekt', 'Due hours and Spent hours']) {
    assert.ok(texte.includes(t), `Text "${t}" fehlt: ${texte.join(' | ')}`);
  }
  // Fortschrittsbalken (F06) in der Leiste, genau drei Diagramme auf der Seite
  assert.deepEqual((await s.charts()).map((x) => x.id).sort(), ['containerSpentHours', 'containerSpentHoursByVersion', 'progressbar']);
}, { allowPageErrors: FEHLER });

test('F16 - Soll/Ist-Torte als Einsatz im Flächendiagramm: Estimated 16 / Executed 10.5 = 60.38 % / 39.62 %, Tooltips der Punkte und der Torte', async (s) => {
  const { page } = s;
  const heute = await zeitSeite(s);
  const c = await s.chart('containerSpentHours');
  const torte = c.series[2];
  assert.equal(torte.type, 'pie');
  assert.equal(torte.name, 'Due hours and Spent hours');
  assert.deepEqual(torte.points.map((p) => [p.name, p.y]), [['Estimated', 16], ['Executed', 10.5]]);
  const texte = await svgTexts(page, '#containerSpentHours');
  assert.ok(texte.includes('60.38 %'));
  assert.ok(texte.includes('39.62 %'));
  const tag = (n) => strftime(addDays(heute, n), '%Y/%m/%d');
  // Tooltip der Flächenpunkte: Reihenname fett, Tag, Stunden mit zwei Nachkommastellen (<br/> ohne Trenner im SVG-Text)
  assert.equal(await s.hoverPoint('containerSpentHours', 0, 0), `Estimated${tag(-10)} : 2.00 hour(s)`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHours', 0, 4), `Estimated${tag(7)} : 16.00 hour(s)`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHours', 1, 1), `Executed${tag(-5)} : 5.00 hour(s)`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHours', 1, 3), `Executed${tag(3)} : 10.50 hour(s)`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHours', 2, 0), 'Estimated: 16.00 hour(s)');
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHours', 2, 1), 'Executed: 10.50 hour(s)');
}, { allowPageErrors: FEHLER });

test('F17 - Stunden je Version: Spline mit Quadraten (Soll) und Rauten (Ist), Kategorien "Version <br/> Datum", Torte 13 / 6 mit Stunden und Prozent', async (s) => {
  const { page } = s;
  const heute = await zeitSeite(s);
  const c = await s.chart('containerSpentHoursByVersion');
  assert.equal(c.title, '[mc-ui] Hauptprojekt');
  assert.equal(c.subtitle, 'Versions by Hours');
  const a = strftime(addDays(heute, 10), '%Y/%m/%d');
  const b = strftime(addDays(heute, 20), '%Y/%m/%d');
  // Ist: die Kategorie enthält den HTML-Zeilenumbruch im Text (Highcharts setzt daraus zwei Zeilen)
  assert.deepEqual(c.categories, [`[mc-ui] Version A <br/> ${a}`, `[mc-ui] Version B <br/> ${b}`]);
  assert.deepEqual(c.series.slice(0, 2).map((r) => [r.name, r.type, r.color, r.points.map((p) => p.y)]), [
    ['Estimated', 'spline', '#4572A7', [10, 3]],
    ['Executed', 'spline', '#AA4643', [4.5, 1.5]],
  ]);
  const marker = await s.evalChart('containerSpentHoursByVersion', (ch) => ch.series.slice(0, 2).map((r) => r.data.map((p) => p.graphic && p.graphic.symbolName)));
  assert.deepEqual(marker, [['square', 'square'], ['diamond', 'diamond']]);
  assert.deepEqual(c.series[2].points.map((p) => [p.name, p.y]), [['Estimated', 13], ['Executed', 6]]);
  const texte = await svgTexts(page, '#containerSpentHoursByVersion');
  for (const t of ['13.00 hour(s)68.42 %', '6.00 hour(s)31.58 %', 'Estimated', 'Executed', 'Time (hours)', 'Versions by Hours']) {
    assert.ok(texte.includes(t), `Text "${t}" fehlt: ${texte.join(' | ')}`);
  }
  // Achsenbeschriftung zweizeilig: Version und Datum als eigene Zeilen (tspan)
  const zeilen = await page.evaluate(() => [...document.querySelectorAll('#containerSpentHoursByVersion text')]
    .filter((t) => /^\[mc-ui\] Version [AB]/.test(t.textContent.trim())).map((t) => [...t.querySelectorAll('tspan')].map((x) => x.textContent.trim()).filter(Boolean)));
  assert.equal(zeilen.length, 2);
  assert.deepEqual(zeilen[0], ['[mc-ui] Version A', a]);
  assert.deepEqual(zeilen[1], ['[mc-ui] Version B', b]);
}, { allowPageErrors: FEHLER });

test('F16 F17 - Q05 Q19: Versionsname und Projektname mit Skriptende, Link und Rückstrich bleiben Text in Achse und Titel; kein Dialog, kein eingeschleustes Element', async (s) => {
  const { page } = s;
  const VERSION = '</script><svg onload=alert(3)>';
  const heute = await zeitSeite(s, 'mc-ui-xss');
  const c = await s.chart('containerSpentHoursByVersion');
  const datum = strftime(addDays(heute, 15), '%Y/%m/%d');
  assert.deepEqual(c.categories, [`${chartText(VERSION)} <br/> ${datum}`]);
  // gezeichnet: Versionsname und Datum als zwei Zeilen, der Name unverändert als Text
  const achse = gezeichnet(await page.evaluate(() => [...document.querySelectorAll('#containerSpentHoursByVersion text')]
    .filter((t) => t.querySelectorAll('tspan').length > 1).map((t) => [...t.querySelectorAll('tspan')].map((x) => x.textContent.trim()).join('|'))));
  assert.ok(achse.includes(`${VERSION}|${datum}`), `Achsenbeschriftung: ${achse.join(' || ')}`);
  // Q19: auch der Projektname (Link, Fettschrift, "&", Rückstrich) bleibt Text im Titel beider Diagramme
  assert.equal(c.title, chartText(XSS_PROJEKT));
  assert.equal((await s.chart('containerSpentHours')).title, chartText(XSS_PROJEKT));
  for (const id of ['containerSpentHours', 'containerSpentHoursByVersion']) {
    const texte = gezeichnet(await svgTexts(page, `#${id}`));
    assert.ok(texte.some((x) => x.includes(XSS_PROJEKT)), `Projektname fehlt in ${id}: ${texte.join(' | ')}`);
  }
  assert.equal(await page.locator('.central_charts a[href^="javascript"], .central_charts tspan[onclick], .central_charts [onclick]').count(), 0, 'kein Link im Diagramm');
  assert.deepEqual(c.series.slice(0, 2).map((r) => [r.name, r.points.map((p) => p.y)]), [['Estimated', [2]], ['Executed', [0]]]);
  assert.equal(s.dialogs.length, 0, `Dialog geöffnet: ${JSON.stringify(s.dialogs)}`);
  assert.equal(await page.locator('svg[onload], img[onerror]').count(), 0, 'kein eingeschleustes Element');
  assert.equal(await page.locator('.central_charts .highcharts-container').count(), 2, 'beide Diagramme sind gezeichnet');
  assert.deepEqual(s.pageErrors.filter((e) => !TOOLTIP_FEHLER.test(e)), [], 'kein Skriptfehler außer dem bekannten Q03');
}, { allowPageErrors: FEHLER });

test('F17 - Tooltip der Versions-Spline:Standard-Tooltip mit beiden Reihen je Version (kein eigener Formatierer)', async (s) => {
  const { page } = s;
  const heute = await zeitSeite(s);
  const a = strftime(addDays(heute, 10), '%Y/%m/%d');
  const b = strftime(addDays(heute, 20), '%Y/%m/%d');
  assert.equal(await s.hoverPoint('containerSpentHoursByVersion', 0, 0), `[mc-ui] Version A  ${a}Estimated: 10Executed: 4.5`);
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('containerSpentHoursByVersion', 1, 1), `[mc-ui] Version B  ${b}Estimated: 3Executed: 1.5`);
  assert.equal(await s.evalChart('containerSpentHoursByVersion', (ch) => !!ch.options.tooltip.formatter), false);
}, { allowPageErrors: FEHLER });

test('F16 F17 F18 - Q07: ohne das Recht view_time_entries zeigt die Zeit-Seite nur den Hinweis (keine Summen, keine Diagramme), mit dem Recht wieder die Diagramme', async (s) => {
  const { page } = s;
  const stelleZurueck = await s.setRolePermissions('[mc-ui] voll', { remove: ['view_time_entries'] });
  await s.open('time');
  await page.waitForTimeout(1500);
  const hinweis = localeValue('en', 'time_mgmt_error_no_time_entries_permission_text');
  assert.equal((await page.locator('#errorExplanation').innerText()).trim(), hinweis);
  assert.equal(await page.locator('.central_charts h2').count(), 0);
  assert.equal(await page.locator('#containerSpentHours, #containerSpentHoursByVersion').count(), 0);
  assert.deepEqual((await s.charts()).map((x) => x.id), ['progressbar']);
  const quelltext = await page.content();
  assert.ok(!quelltext.includes('[mc-ui] Version A'), 'keine Versionsnamen im HTML');

  await stelleZurueck();
  await zeitSeite(s);
  assert.equal(await page.locator('#errorExplanation').count(), 0);
  assert.deepEqual((await s.chart('containerSpentHours')).series.slice(0, 2).map((r) => r.points.map((p) => p.y)),
    [[2, 6, 9, 15, 16], [0, 5, 7.5, 10.5, 10.5]]);
}, { allowPageErrors: FEHLER });

test('F18 F16 - Projekte ohne Tickets (Leer) und ohne Fälligkeit (Undatiert): Hinweis "No issues with due date registered were found.", nur der Fortschrittsbalken', async (s) => {
  const { page } = s;
  for (const [kennung, werte] of [['mc-ui-leer', [0, 0]], ['mc-ui-undatiert', [1, 0]]]) {
    await s.open('time', kennung);
    await page.waitForTimeout(1500);
    assert.equal((await page.locator('#errorExplanation').innerText()).trim(), 'No issues with due date registered were found.', kennung);
    assert.equal(await page.locator('.central_charts h2').count(), 0);
    assert.equal(await page.locator('#containerSpentHours, #containerSpentHoursByVersion').count(), 0);
    assert.deepEqual((await s.charts()).map((x) => x.id), ['progressbar']);
    assert.deepEqual((await s.charts())[0].series.map((r) => r.points[0].y), werte);
  }
}, { allowPageErrors: FEHLER });

run();
