// Browser-Tests F27 (Mehrsprachigkeit): Menü, Überschriften, Diagrammtitel, Reihennamen, Datumsformat und Fehlertexte je Sprache
// der Plugin-Sprachdateien (de, en, fr, pl, pt-BR, ru, tr, zh) und die Rückfallsprache ohne Plugin-Übersetzung (es).
// Ist-Verhalten, auch wo fehlerhaft (Q26: feste Texte "Progress", "Tarefas por Situação", "Tarefas atrasadas", Highcharts-Menütexte
// englisch). Die Sprache des Kontos "manager" wird je Test umgestellt und am Ende (auch bei Abbruch) zurückgestellt.
// Erwartete Texte stammen aus config/locales/<Sprache>.yml des Plugins (support/common.mjs: localeValue).
import { test, run, assert, HC13_FEHLER } from './support/harness.mjs';
import { svgTexts, serverToday, addDays, strftime, localeValue } from './support/common.mjs';

const SPRACHEN = ['de', 'en', 'fr', 'pl', 'pt-BR', 'ru', 'tr', 'zh'];

/** Text der Sprachdatei; fehlt der Schlüssel dort, gilt wie in Redmine der englische Text (Rückfall). */
function text(lang, key) {
  try { return localeValue(lang, key); } catch (e) { return localeValue('en', key); }
}

async function seiteLaden(s, seite, ident, charts) {
  const res = await s.open(seite, ident, { charts });
  await s.page.waitForTimeout(1500);  // Seite verschiebt sich, solange Diagramme noch laden
  return res;
}

async function pruefeSprache(s, lang) {
  const { page } = s;
  const L = (key) => text(lang, key);
  if (lang !== 'en') await s.setLanguage('manager', lang);

  // ---- Aufgaben-Seite ----
  let res = await seiteLaden(s, 'tasks', 'mc-ui', 7);
  assert.equal(await page.locator('html').getAttribute('lang'), lang, 'Sprache der Seite (html lang)');
  assert.deepEqual(await page.locator('nav#menu ul li a').allInnerTexts(), [L('mc_tasksmgmt_menu_label'), L('mc_timemgmt_menu_label'), L('mc_humanresourcemgmt_menu_label')]);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), `${L('statuses_issue_label_title')} - 8 ${L('tasks_label')}, 2 ${L('overdue_text')}`);
  assert.deepEqual((await page.locator('.double_charts h2').allInnerTexts()).map((t) => t.trim()), [L('categories_issue_label_title'), L('task_management_label_title')]);
  const diagramme = Object.fromEntries((await s.charts()).map((c) => [c.id, c]));
  assert.equal(diagramme.containerColumn.title, L('statuses_issue_label_title'));
  assert.equal(diagramme.categoryStackedColumn.subtitle, L('categories_issue_label_title'));
  assert.deepEqual(diagramme.categoryStackedColumn.series.map((r) => r.name), [L('tobedelivered_label'), L('delivered_label')]);
  assert.equal(diagramme.managementissues.title, L('task_manageable_chart_title'));
  assert.deepEqual(diagramme.managementissues.series[0].points.map((p) => p.name), [L('manageable_label'), L('unmanageable_label')]);
  assert.equal(diagramme.delayedissues.title, L('task_manageable_chart_overdue_title'));
  assert.deepEqual(diagramme.delayedissues.series[0].points.map((p) => p.name), [L('delivered_label'), L('overdue_label'), L('tobedelivered_label')]);
  // Fortschrittsbalken: Reihennamen übersetzt, Kategorie fest "Progress" (Q26)
  assert.deepEqual(diagramme.progressbar.series.map((r) => r.name), [L('tobedelivered_label'), L('delivered_label')]);
  assert.deepEqual(diagramme.progressbar.categories, ['Progress']);
  // Q26: feste portugiesische Reihennamen in jeder Sprache
  assert.equal(diagramme.managementissues.series[0].name, 'Tarefas por Situação');
  assert.equal(diagramme.delayedissues.series[0].name, 'Tarefas atrasadas');
  const hinweise = (await page.locator('.mini_note').first().innerText()).replace(/\s+/g, ' ');
  assert.ok(hinweise.includes(L('manageable_text_tip')) && hinweise.includes(L('unmanageable_text_tip')), hinweise);
  assert.equal(await s.hoverPoint('managementissues', 0, 1), `${L('unmanageable_label')}: 2 ${L('tasksof_label')} 8`); // Q06: Nenner = sichtbare Tickets des ganzen Baums (vorher 6)
  await page.mouse.move(2, 2);
  assert.equal(await s.hoverPoint('container', 0, 0), `Neu: 4 ${L('tasks_label')}`);
  // Dialog der Überfälligen: Titel und Verzugstage übersetzt
  await page.locator('a.mc-modal-link', { hasText: new RegExp(`^${L('overdue_label').replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}: 2$`) }).click();
  const dialog = page.locator('.ui-dialog.modal', { has: page.locator('#hiddenModalContentOverdue') });
  await dialog.waitFor({ state: 'visible' });
  assert.equal((await dialog.locator('.ui-dialog-title').innerText()).trim(), `${L('overdue_label')}(2)`);
  const verzug = (await page.locator('#hiddenModalContentOverdue').innerText()).replace(/\s+/g, ' ');
  assert.ok(verzug.includes(`5 ${L('days_late_text')}`) && verzug.includes(`2 ${L('days_late_text')}`), verzug);
  await dialog.locator('.ui-dialog-titlebar-close').click();

  // ---- Zeit-Seite ----
  res = await seiteLaden(s, 'time', 'mc-ui', 3);
  const heute = serverToday(res);
  const format = L('default_date_format');
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), L('time_mgmt_label_title'));
  const zeit = Object.fromEntries((await s.charts()).map((c) => [c.id, c]));
  assert.equal(zeit.containerSpentHours.subtitle, L('time_mgmt_label_title'));
  assert.deepEqual(zeit.containerSpentHours.series.slice(0, 2).map((r) => r.name), [L('time_mgmt_estimated_label'), L('time_mgmt_spent_label')]);
  assert.deepEqual(zeit.containerSpentHours.categories, [-10, -5, -2, 3, 7].map((n) => strftime(addDays(heute, n), format)), `Datumsformat ${format}`);
  assert.equal(zeit.containerSpentHoursByVersion.subtitle, L('time_mgmt_version_label_title'));
  assert.deepEqual(zeit.containerSpentHoursByVersion.categories, [`[mc-ui] Version A <br/> ${strftime(addDays(heute, 10), format)}`, `[mc-ui] Version B <br/> ${strftime(addDays(heute, 20), format)}`]);
  const zeitTexte = await svgTexts(page, '#containerSpentHoursByVersion');
  assert.ok(zeitTexte.includes(L('time_mgmt_areaspline_yaxis_label')), `Achsentitel: ${zeitTexte.join(' | ')}`);
  // Zahlenformat ist nicht sprachabhängig (Q26: numberFormat ohne Gebietsschema): immer "13.00" mit Punkt
  assert.ok(zeitTexte.includes(`13.00 ${L('time_mgmt_hours_label')}68.42 %`), zeitTexte.join(' | '));
  assert.equal(await s.hoverPoint('containerSpentHours', 0, 0), `${L('time_mgmt_estimated_label')}${strftime(addDays(heute, -10), format)} : 2.00 ${L('time_mgmt_hours_label')}`);
  await seiteLaden(s, 'time', 'mc-ui-undatiert');
  assert.equal((await page.locator('#errorExplanation').innerText()).trim(), L('time_mgmt_error_no_issues_duedate_found_text'));

  // ---- Personal-Seite ----
  await seiteLaden(s, 'hr', 'mc-ui', 2);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), L('hr_mgmt_label_title'));
  const hr = (await s.charts()).find((c) => c.id === 'containerColumnBar');
  assert.equal(hr.title, L('hr_columnbar_title_label'));
  assert.deepEqual(hr.categories, [L('hr_unassigned_issue_label'), 'Anna', 'Berta']);
  const hrTexte = await svgTexts(page, '#containerColumnBar');
  assert.ok(hrTexte.includes(L('hr_columnbar_yaxis_label')), hrTexte.join(' | '));
  await seiteLaden(s, 'hr', 'mc-ui-leer');
  assert.equal((await page.locator('#errorExplanation').innerText()).trim(), L('time_mgmt_error_no_issues_found_text'));
}

for (const lang of SPRACHEN) {
  test(`F27 - Sprache ${lang}: Menü, Überschriften, Diagrammtitel, Reihennamen, Datumsformat, Tooltips, Dialog und Fehlertexte aus der Sprachdatei (feste Texte Q26)`, async (s) => {
    await pruefeSprache(s, lang);
  }, { allowPageErrors: [HC13_FEHLER] });
}

test('F27 - Sprache ohne Plugin-Übersetzung (es): Menü, Überschriften und Diagramme fallen auf Englisch zurück, Redmine-Oberfläche spanisch', async (s) => {
  const { page } = s;
  await s.setLanguage('manager', 'es');
  const L = (key) => localeValue('en', key);
  const res = await s.open('tasks', 'mc-ui', { charts: 7 });
  await page.waitForTimeout(1500);
  assert.equal(await page.locator('html').getAttribute('lang'), 'es');
  assert.deepEqual(await page.locator('nav#menu ul li a').allInnerTexts(), [L('mc_tasksmgmt_menu_label'), L('mc_timemgmt_menu_label'), L('mc_humanresourcemgmt_menu_label')]);
  assert.equal((await page.locator('.central_charts h2').innerText()).trim(), `${L('statuses_issue_label_title')} - 8 ${L('tasks_label')}, 2 ${L('overdue_text')}`);
  const diagramme = Object.fromEntries((await s.charts()).map((c) => [c.id, c]));
  assert.equal(diagramme.managementissues.title, L('task_manageable_chart_title'));
  // Redmines eigene Oberfläche ist spanisch (Projektmenü "Peticiones"), das Plugin liefert englische Texte
  const hauptmenue = await page.locator('#main-menu a').allInnerTexts();
  assert.ok(hauptmenue.includes('Peticiones'), hauptmenue.join(' | '));
  await s.open('time', 'mc-ui', { charts: 3 });
  await page.waitForTimeout(1500);
  const heute = serverToday(res);
  const zeit = (await s.charts()).find((c) => c.id === 'containerSpentHours');
  assert.deepEqual(zeit.categories, [-10, -5, -2, 3, 7].map((n) => strftime(addDays(heute, n), L('default_date_format'))));
});

run();
