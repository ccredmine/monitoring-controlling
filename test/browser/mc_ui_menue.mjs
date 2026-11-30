// Browser-Tests F05 (Menueleiste der Plugin-Seiten) und F07 (Kopfdateien, jQuery-Ueberschreibung).
// Ist-Verhalten, auch wo fehlerhaft (Q03, Q16, Q23). Voraussetzung: Testwelt aus support/seed_world.rb.
import { test, run, assert, TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER, eventually } from './support/harness.mjs';

const FEHLER = [TOOLTIP_FEHLER, STAPEL_FEHLER, HC13_FEHLER];
const LINKS = [
  ['tasks', 'Tasks Management', '/home_monitoring_controlling_project/index/mc-ui'],
  ['time', 'Time Management', '/mc_time_mgmt_project/index/mc-ui'],
  // Ist (Q29): der Pfad der Personal-Seite weicht vom Controllernamen ab
  ['hr', 'Human Resource Management', '/mc_human_resource_project/index/mc-ui'],
];

const stil = (loc) => loc.evaluate((el) => {
  const c = getComputedStyle(el);
  return { bg: c.backgroundColor, color: c.color, borderColor: c.borderBottomColor, borderWidth: c.borderBottomWidth, borderStyle: c.borderBottomStyle, textDecoration: c.textDecorationLine };
});

// ---- F05 ----

test('F05 - Menüleiste: drei Links mit Zielen auf allen drei Seiten, aktueller Link markiert (menu_selected)', async (s) => {
  const { page } = s;
  for (const [seite, text] of LINKS.map((l) => [l[0], l[1]])) {
    await s.open(seite);
    const links = page.locator('nav#menu ul li a');
    assert.equal(await links.count(), 3, `drei Links auf ${seite}`);
    assert.deepEqual(await links.allInnerTexts(), LINKS.map((l) => l[1]));
    assert.deepEqual(await links.evaluateAll((as) => as.map((a) => a.getAttribute('href'))), LINKS.map((l) => l[2]));
    // genau der aktuelle Link traegt menu_selected
    assert.equal(await page.locator('nav#menu a.menu_selected').count(), 1);
    assert.equal((await page.locator('nav#menu a.menu_selected').innerText()).trim(), text);
    // die Leiste liegt in #content unter dem Redmine-Kopf und enthaelt den Platz fuer den Fortschrittsbalken (F06)
    assert.equal(await page.locator('#content nav#menu span#progressbar').count(), 1);
  }
}, { allowPageErrors: FEHLER });

test('F05 - Aussehen: aktueller Link mit blauem 3-px-Unterstrich (#0066FF), übrige Links grau ohne Unterstrich-Farbe', async (s) => {
  const { page } = s;
  await s.open('tasks');
  const aktuell = await stil(page.locator('nav#menu a.menu_selected'));
  assert.equal(aktuell.borderColor, 'rgb(0, 102, 255)');
  assert.equal(aktuell.borderWidth, '3px');
  assert.equal(aktuell.borderStyle, 'solid');
  assert.equal(aktuell.bg, 'rgb(214, 214, 214)');       // #D6D6D6
  assert.equal(aktuell.color, 'rgb(109, 109, 109)');    // #6D6D6D
  const andere = await stil(page.locator('nav#menu a:not(.menu_selected)').first());
  assert.equal(andere.borderColor, 'rgb(237, 237, 237)'); // Unterstrich in Leistenfarbe #EDEDED (unsichtbar)
  assert.equal(andere.borderWidth, '3px');
  assert.equal(andere.bg, 'rgb(237, 237, 237)');
  assert.equal(andere.color, 'rgb(51, 51, 51)');        // #333
  assert.equal(andere.textDecoration, 'none');
  // Leiste selbst: graue Flaeche
  const leiste = await stil(page.locator('nav#menu ul'));
  assert.equal(leiste.bg, 'rgb(237, 237, 237)');
}, { allowPageErrors: FEHLER });

test('F05 - Hover: roter Unterstrich (#EA0000) und dunklerer Hintergrund auf dem überfahrenen Link', async (s) => {
  const { page } = s;
  await s.open('tasks');
  const ziel = page.locator('nav#menu a', { hasText: 'Time Management' });
  const vorher = await stil(ziel);
  assert.equal(vorher.borderColor, 'rgb(237, 237, 237)');
  await ziel.hover();
  await eventually(async () => {
    const hover = await stil(ziel);
    assert.equal(hover.borderColor, 'rgb(234, 0, 0)');  // #EA0000
    assert.equal(hover.borderWidth, '3px');
    assert.equal(hover.bg, 'rgb(214, 214, 214)');
    assert.equal(hover.color, 'rgb(109, 109, 109)');
  });
  // Hover auf dem aktuellen Link: die spaetere Regel a.menu_selected gewinnt, der Unterstrich bleibt blau
  const aktuell = page.locator('nav#menu a.menu_selected');
  await aktuell.hover();
  await eventually(async () => {
    assert.equal((await stil(aktuell)).borderColor, 'rgb(0, 102, 255)');
  });
  // Maus weg: der Unterstrich des anderen Links ist wieder unsichtbar
  await page.mouse.move(5, 5);
  await eventually(async () => { assert.equal((await stil(ziel)).borderColor, 'rgb(237, 237, 237)'); });
}, { allowPageErrors: FEHLER });

test('F05 - Klick auf einen Leistenlink wechselt die Seite und verschiebt die Markierung', async (s) => {
  const { page } = s;
  await s.open('tasks');
  await Promise.all([page.waitForURL('**/mc_time_mgmt_project/index/mc-ui'), page.locator('nav#menu a', { hasText: 'Time Management' }).click()]);
  assert.equal((await page.locator('nav#menu a.menu_selected').innerText()).trim(), 'Time Management');
  await Promise.all([page.waitForURL('**/mc_human_resource_project/index/mc-ui'), page.locator('nav#menu a', { hasText: 'Human Resource Management' }).click()]);
  assert.equal((await page.locator('nav#menu a.menu_selected').innerText()).trim(), 'Human Resource Management');
  await Promise.all([page.waitForURL('**/home_monitoring_controlling_project/index/mc-ui'), page.locator('nav#menu a', { hasText: 'Tasks Management' }).click()]);
  assert.equal((await page.locator('nav#menu a.menu_selected').innerText()).trim(), 'Tasks Management');
}, { allowPageErrors: FEHLER });

test('F05 - Leiste auch ohne Tickets (Projekt "[mc-ui] Leer"): drei Links, Fortschrittsbalken (Personal-Seite: ungezeichnet, F21)', async (s) => {
  const { page } = s;
  for (const [seite] of LINKS) {
    const res = await s.open(seite, 'mc-ui-leer', { progress: seite !== 'hr' });
    assert.equal(res.status(), 200);
    if (seite === 'hr') await page.waitForTimeout(2500); // Negativbeweis: der Balken kommt auch spaeter nicht
    assert.equal(await page.locator('nav#menu ul li a').count(), 3, seite);
    // Ist (F21): auf der Personal-Seite ohne Tickets wirft das Diagramm-Skript (Container fehlt, Highcharts-Fehler 13) und
    // der danach registrierte Fortschrittsbalken wird nicht mehr gezeichnet; der Platz (span#progressbar) bleibt leer
    assert.equal(await page.locator('nav#menu span#progressbar').count(), 1, seite);
    assert.equal(await page.locator('nav#menu span#progressbar svg').count(), seite === 'hr' ? 0 : 1, seite);
  }
}, { allowPageErrors: FEHLER });

test('F05 F24 - Leiste zeigt alle drei Links auch mit nur einem Recht; gesperrte Seiten liefern beim Klick 403', async (s) => {
  const { page } = s;
  await s.open('tasks');
  assert.equal(await page.locator('nav#menu ul li a').count(), 3);
  const res = await Promise.all([
    page.waitForResponse((r) => /mc_time_mgmt_project\/index\/mc-ui$/.test(r.url())),
    page.locator('nav#menu a', { hasText: 'Time Management' }).click(),
  ]);
  assert.equal(res[0].status(), 403);
  await page.goBack();
  const res2 = await Promise.all([
    page.waitForResponse((r) => /mc_human_resource_project\/index\/mc-ui$/.test(r.url())),
    page.locator('nav#menu a', { hasText: 'Human Resource Management' }).click(),
  ]);
  assert.equal(res2[0].status(), 403);
}, { user: 'entwickler', allowPageErrors: FEHLER });

// ---- F07 ----

const KOPFDATEIEN = [
  ['css', 'thickbox'], ['css', 'monitoringcontrolling'],
  ['js', 'jquery.min'], ['js', 'rails'], ['js', 'highcharts'], ['js', 'highstock'], ['js', 'exporting'], ['js', 'thickbox'],
];

test('F07 Q03 - Kopfdateien: alle 8 Plugin-Dateien mit Status 200 in fester Reihenfolge nach Redmines eigenem jQuery, auf allen drei Seiten', async (s) => {
  const { page } = s;
  for (const [seite] of LINKS) {
    s.responses.length = 0;
    await s.open(seite);
    // Reihenfolge im <head> (ohne Hash im Dateinamen)
    const kopf = await page.evaluate(() => [...document.querySelectorAll('head link[rel=stylesheet], head script[src]')].map((e) => e.href || e.src));
    const eigene = kopf.filter((u) => /\/plugin_assets\/redmine_monitoring_controlling\//.test(u))
      .map((u) => u.replace(/.*\/redmine_monitoring_controlling\//, '').replace(/-[0-9a-f]{8,}\.(css|js)$/, '.$1'));
    assert.deepEqual(eigene, ['thickbox.css', 'monitoringcontrolling.css', 'jquery.min.js', 'rails.js', 'highcharts.js', 'highstock.js', 'exporting.js', 'thickbox.js'], seite);
    // alle acht Dateien kamen mit 200
    const antworten = s.responses.filter((r) => /\/plugin_assets\/redmine_monitoring_controlling\/(?!images\/)/.test(r.url));
    assert.equal(antworten.length, 8, `${seite}: Zahl der Plugin-Dateien`);
    assert.deepEqual([...new Set(antworten.map((r) => r.status))], [200]);
    // Redmines eigenes jQuery (3.7.1 + UI) kommt vor den Plugin-Dateien
    const eigenesJq = kopf.findIndex((u) => /jquery-3\.7\.1/.test(u));
    const pluginJq = kopf.findIndex((u) => /redmine_monitoring_controlling\/jquery\.min/.test(u));
    assert.ok(eigenesJq >= 0 && pluginJq > eigenesJq, 'jQuery des Plugins nach Redmines jQuery');
  }
  assert.ok(KOPFDATEIEN.length === 8);
}, { allowPageErrors: FEHLER });

test('F07 Q03 - jQuery 1.7.1 des Plugins überschreibt Redmines jQuery: $ ist 1.7.1, jQuery UI fehlt, Redmine-Skript scheitert an ".tooltip is not a function"', async (s) => {
  const { page } = s;
  for (const [seite] of LINKS) {
    s.pageErrors.length = 0;
    await s.open(seite);
    const jq = await page.evaluate(() => ({
      version: window.jQuery.fn.jquery, dollar: window.$.fn.jquery, same: window.$ === window.jQuery,
      tooltip: typeof window.jQuery.fn.tooltip, ui: typeof window.jQuery.ui, highcharts: window.Highcharts && window.Highcharts.version,
    }));
    assert.equal(jq.version, '1.7.1', seite);
    assert.equal(jq.dollar, '1.7.1');
    assert.equal(jq.same, true);
    assert.equal(jq.tooltip, 'undefined', 'jQuery UI tooltip fehlt');
    assert.equal(jq.ui, 'undefined', 'jQuery UI fehlt');
    // Ist: Redmines Inline-Skript ruft .tooltip() auf dem alten jQuery auf und wirft
    await eventually(async () => {
      assert.ok(s.pageErrors.some((m) => TOOLTIP_FEHLER.test(m)), 'Fehler ".tooltip is not a function" fehlt');
    });
  }
}, { allowPageErrors: FEHLER });

test('F07 Q23 - Ladebild der Thickbox: /plugin_assets/redmine_monitoring_controlling/images/loadingAnimation.gif liefert 404 schon beim Laden der Aufgabenseite', async (s) => {
  const { page } = s;
  await s.open('tasks');
  await eventually(async () => {
    const gif = s.responses.filter((r) => /loadingAnimation\.gif$/.test(r.url));
    assert.ok(gif.length >= 1, 'Anfrage auf das Ladebild fehlt');
    assert.ok(gif.every((r) => r.status === 404), 'Status 404');
    assert.equal(gif[0].url, new URL('/plugin_assets/redmine_monitoring_controlling/images/loadingAnimation.gif', page.url()).href);
  });
  // Konsole: Ressourcenfehler des Browsers
  assert.ok(s.consoleErrors.some((m) => /404/.test(m)));
  // die Datei selbst liegt im Plugin, aber unter anderem Pfad (Propshaft, mit Pruefsumme, ohne images/)
  const verlinkt = await page.evaluate(() => [...document.querySelectorAll('head script[src]')].some((e) => /redmine_monitoring_controlling\/thickbox-/.test(e.src)));
  assert.equal(verlinkt, true);
}, { allowPageErrors: FEHLER });

run();
