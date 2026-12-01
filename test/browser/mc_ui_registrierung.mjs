// Browser-Tests F01 bis F04: Plugin-Liste, Projekt-Modul, Rollenrechte, Reiter im Projektmenue.
// Ist-Verhalten, auch wo fehlerhaft. Voraussetzung: Testwelt aus support/seed_world.rb (siehe run.sh).
import { test, run, assert, url, eventually, HC13_FEHLER } from './support/harness.mjs';

const MENU_LINK = '#main-menu a.redmine-monitoring-controlling';
const MODUL_BOX = '#project_enabled_module_names_monitoring_controlling_project';
const SEITEN = ['tasks', 'time', 'hr'];

// ---- F01 ----

test('F01 - Admin-Pluginliste: Eintrag mit Autor, Version, Plugin-URL, zweisprachiger Beschreibung und ohne Konfigurieren-Link', async (s) => {
  const { page } = s;
  const res = await s.goto('/admin/plugins');
  assert.equal(res.status(), 200);
  const row = page.locator('tr#plugin-redmine_monitoring_controlling');
  assert.equal(await row.count(), 1);
  assert.equal((await row.locator('td.name span.name').innerText()).trim(), 'Redmine (Monitoring & Controlling | Monitoramento & Controle)');
  const beschreibung = await row.locator('td.name span.description').innerText();
  assert.match(beschreibung, /Este plugin foi criado para auxiliar no Monitoramento e Controle dos projetos/);
  assert.match(beschreibung, /This plugin is a graphic tool to Monitoring and Controlling projects on redmine\./);
  const autor = row.locator('td.author a');
  assert.equal((await autor.innerText()).trim(), 'Alexander Monteiro');
  assert.equal(await autor.getAttribute('href'), 'https://github.com/leanderkretschmer');
  assert.equal((await row.locator('td.version').innerText()).trim(), '0.2.1');
  const plugin = row.locator('td.name span.url a');
  assert.equal(await plugin.getAttribute('href'), 'https://github.com/ccredmine/monitoring-controlling.git');
  // Ist: die Settings-Zeile in init.rb ist auskommentiert, daher kein Konfigurieren-Link
  assert.equal(await row.locator('td.configure a').count(), 0);
}, { user: 'admin' });

test('F01 - Pluginliste ist nur fuer Admins sichtbar (Projektverwalter ohne Admin: 403)', async (s) => {
  const res = await s.goto('/admin/plugins');
  assert.equal(res.status(), 403);
});

// ---- F02 ----

/** Setzt das Modul im Formular der Projekteinstellungen und speichert (Seite /projects/<id>/settings/modules). */
async function modulSchalten(page, ident, an) {
  const res = await page.goto(url(`/projects/${ident}/settings/modules`), { waitUntil: 'domcontentloaded' });
  assert.equal(res.status(), 200);
  await page.setChecked(MODUL_BOX, an);
  await Promise.all([
    page.waitForLoadState('domcontentloaded'),
    page.locator(`form:has(${MODUL_BOX}) input[type=submit][name=commit]`).first().click(),
  ]);
  await page.locator('#flash_notice').waitFor();
}

test('F02 - Modul-Checkbox "Monitoring & Controlling by Project" in den Projekteinstellungen, Aktivieren und Deaktivieren schaltet Reiter und Seiten (Rückstellung)', async (s) => {
  const { page } = s;
  const stelle = async () => { await s.as('admin', (a) => modulSchalten(a.page, 'mc-ui-modul', false)); };
  s.cleanups.push(stelle);

  // L03: auf diesem Stapel antwortet /projects/<id>/settings/modules mit 200 (kein 500), die Checkbox ist erreichbar
  for (const pfad of ['/projects/mc-ui-modul/settings/modules', '/projects/mc-ui-modul/settings']) {
    const res = await s.goto(pfad);
    assert.equal(res.status(), 200, pfad);
    assert.equal(await page.locator(MODUL_BOX).count(), 1, `Checkbox auf ${pfad}`);
  }
  const box = page.locator(MODUL_BOX);
  assert.equal(await box.getAttribute('name'), 'project[enabled_module_names][]');
  assert.equal(await box.getAttribute('value'), 'monitoring_controlling_project');
  assert.equal(await box.isChecked(), false, 'Ausgangszustand: Modul aus');
  assert.match(await page.locator('fieldset#project_modules label', { has: box }).innerText(), /Monitoring & Controlling by Project/);

  // Ausgangszustand: kein Reiter, alle drei Seiten gesperrt (403), auch fuer Admin
  await s.goto('/projects/mc-ui-modul');
  assert.equal(await page.locator(MENU_LINK).count(), 0);
  for (const seite of SEITEN) assert.equal((await s.goto(s.path(seite, 'mc-ui-modul'))).status(), 403, `${seite} ohne Modul`);

  // Aktivieren und Speichern
  await modulSchalten(page, 'mc-ui-modul', true);
  assert.equal(await page.locator(MODUL_BOX).isChecked(), true, 'nach Speichern angehakt');
  await s.goto('/projects/mc-ui-modul');
  const reiter = page.locator(MENU_LINK);
  assert.equal(await reiter.count(), 1);
  assert.equal(await reiter.getAttribute('href'), '/home_monitoring_controlling_project/index/mc-ui-modul');
  for (const seite of SEITEN) assert.equal((await s.goto(s.path(seite, 'mc-ui-modul'))).status(), 200, `${seite} mit Modul`);

  // Deaktivieren sperrt wieder
  await modulSchalten(page, 'mc-ui-modul', false);
  await s.goto('/projects/mc-ui-modul');
  assert.equal(await page.locator(MENU_LINK).count(), 0);
  for (const seite of SEITEN) assert.equal((await s.goto(s.path(seite, 'mc-ui-modul'))).status(), 403, `${seite} nach Deaktivieren`);
}, { user: 'admin', allowPageErrors: [HC13_FEHLER] });

test('F02 - Projektverwalter ohne Recht "Module auswaehlen" sieht die Modul-Checkbox nicht (Rolle "[mc-ui] voll")', async (s) => {
  // Ist (Redmine-Regel, nicht Plugin): edit_project allein genuegt nicht; die Checkbox erscheint nur mit select_project_modules
  const { page } = s;
  const res = await s.goto('/projects/mc-ui-modul/settings/modules');
  assert.equal(res.status(), 200);
  assert.equal(await page.locator(MODUL_BOX).count(), 0);
});

// ---- F03 ----

const RECHTE = [
  ['view_home_monitoring_controlling', 'View M&C Tasks Management'],
  ['view_mc_time_mgmt_project', 'View M&C Time Management'],
  ['view_mc_human_resource_mgmt_project', 'View M&C Human Resource Management'],
];

async function rolleOeffnen(page, name) {
  await page.goto(url('/roles'), { waitUntil: 'domcontentloaded' });
  const href = await page.locator('table.roles td.name a', { hasText: new RegExp(`^${name.replace(/[[\]]/g, '\\$&')}$`) }).first().getAttribute('href');
  await page.goto(url(href), { waitUntil: 'domcontentloaded' });
}

test('F03 - Rollenmaske: drei Rechte-Checkboxen im Block "Monitoring & Controlling by Project", Haken je Rolle', async (s) => {
  const { page } = s;
  const erwartet = {
    '[mc-ui] voll': [true, true, true],
    '[mc-ui] nur Tasks': [true, false, false],
    '[mc-ui] Mitglied': [false, false, false],
  };
  for (const [rolle, haken] of Object.entries(erwartet)) {
    await rolleOeffnen(page, rolle);
    for (const [i, [recht, text]] of RECHTE.entries()) {
      const box = page.locator(`input[type=checkbox][name="role[permissions][]"][value="${recht}"]`);
      assert.equal(await box.count(), 1, `${rolle}: ${recht}`);
      assert.equal(await box.isChecked(), haken[i], `${rolle}: ${recht} angehakt`);
      assert.equal((await box.locator('xpath=ancestor::label').innerText()).trim(), text);
      // alle drei Rechte stehen im Block (fieldset) des Moduls
      const block = box.locator('xpath=ancestor::fieldset[1]');
      assert.match(await block.locator('legend').innerText(), /Monitoring & Controlling by Project/);
    }
    // jedes Recht in genau einem Block, drei Rechte je Block
    const block = page.locator('fieldset', { has: page.locator('legend', { hasText: 'Monitoring & Controlling by Project' }) }).last();
    assert.equal(await block.locator('input[name="role[permissions][]"]').count(), 3);
  }
}, { user: 'admin' });

test('F03 Q20 - Rollenmaske von "Non member" und "Anonymous": die drei Rechte werden nicht mehr angeboten (require: :member), andere Rechte schon', async (s) => {
  const { page } = s;
  for (const rolle of ['Non member', 'Anonymous']) {
    await rolleOeffnen(page, rolle);
    assert.ok(await page.locator('input[type=checkbox][name="role[permissions][]"][value="view_issues"]').count() >= 1, `${rolle}: Maske geladen`);
    for (const [recht] of RECHTE) {
      assert.equal(await page.locator(`input[type=checkbox][name="role[permissions][]"][value="${recht}"]`).count(), 0, `${rolle}: ${recht}`);
    }
    assert.equal(await page.locator('fieldset legend', { hasText: 'Monitoring & Controlling by Project' }).count(), 0, `${rolle}: kein Modulblock`);
  }
}, { user: 'admin' });

test('F24 Q20 - geschlossenes Projekt: die drei Seiten bleiben erreichbar (read: true), vorher 403; nach dem Wiederöffnen unverändert', async (s) => {
  const status = async (seite) => (await s.goto(s.path(seite, 'mc-ui-leer'))).status();
  // "Schliessen" und "Wiederöffnen" liegen im Menü "Mehr" der Projektübersicht (Admin)
  const schalten = async (klasse) => s.as('admin', async (a) => {
    await a.goto('/projects/mc-ui-leer');
    const link = a.page.locator(`.contextual a.${klasse}`).first();
    if (!(await link.count())) return;
    await a.page.locator('.contextual .drdn-trigger').first().click();
    await Promise.all([a.page.waitForLoadState('domcontentloaded'), link.click()]);
    await a.page.locator(`.contextual a.${klasse === 'icon-lock' ? 'icon-unlock' : 'icon-lock'}`).first().waitFor({ state: 'attached' });
  });
  s.cleanups.push(() => schalten('icon-unlock'));
  for (const seite of SEITEN) assert.equal(await status(seite), 200, `${seite} im aktiven Projekt`);
  await schalten('icon-lock');
  for (const seite of SEITEN) assert.equal(await status(seite), 200, `${seite} im geschlossenen Projekt`);
  await schalten('icon-unlock');
  for (const seite of SEITEN) assert.equal(await status(seite), 200, `${seite} nach dem Wiederöffnen`);
}, { user: 'manager', allowPageErrors: [HC13_FEHLER] });

test('F03 F24 - Recht aktivieren wirkt auf genau eine Seite und wird zurückgestellt (Rolle "[mc-ui] nur Tasks")', async (s) => {
  const { page } = s;
  const status = async (seite) => (await s.goto(s.path(seite))).status();
  assert.equal(await status('tasks'), 200);
  assert.equal(await status('time'), 403);
  assert.equal(await status('hr'), 403);

  const stelleZurueck = await s.setRolePermissions('[mc-ui] nur Tasks', { add: ['view_mc_time_mgmt_project', 'view_time_entries'] }); // Q07: Diagramme der Zeit-Seite nur mit view_time_entries
  await eventually(async () => {
    assert.equal(await status('time'), 200);
  });
  assert.equal(await status('hr'), 403, 'Recht gilt nur fuer die eigene Seite');
  await s.open('time');
  await s.waitCharts(3); // Fortschrittsbalken + zwei Diagramme
  assert.equal((await s.charts()).filter((c) => c.id !== 'progressbar').length, 2);

  await stelleZurueck();
  assert.equal(await status('time'), 403, 'nach Rueckstellung wieder gesperrt');
  assert.equal(await status('tasks'), 200);
  // die Rollenmaske zeigt den Ausgangszustand
  await s.as('admin', async (a) => {
    await rolleOeffnen(a.page, '[mc-ui] nur Tasks');
    const haken = [];
    for (const [recht] of RECHTE) haken.push(await a.page.isChecked(`input[name="role[permissions][]"][value="${recht}"]`));
    assert.deepEqual(haken, [true, false, false]);
  });
}, { user: 'entwickler',  });

// ---- F04 ----

test('F04 - Projektmenü: Reiter "Monitoring & Controlling" führt auf die Tasks-Seite und ist auf allen drei Plugin-Seiten aktiv', async (s) => {
  const { page } = s;
  await s.goto('/projects/mc-ui');
  const reiter = page.locator(MENU_LINK);
  assert.equal(await reiter.count(), 1);
  assert.equal((await reiter.innerText()).trim(), 'Monitoring & Controlling');
  assert.equal(await reiter.getAttribute('href'), '/home_monitoring_controlling_project/index/mc-ui');
  assert.equal(await reiter.getAttribute('class').then((c) => /\bselected\b/.test(c)), false, 'auf der Projektseite nicht aktiv');

  await Promise.all([page.waitForURL('**/home_monitoring_controlling_project/index/mc-ui'), reiter.click()]);
  for (const seite of SEITEN) {
    await s.goto(s.path(seite));
    const aktiv = page.locator(`${MENU_LINK}.selected`);
    assert.equal(await aktiv.count(), 1, `Reiter aktiv auf ${seite}`);
    // der Reiter zeigt immer auf die Tasks-Seite, auch wenn er auf Zeit-/Personal-Seite markiert ist
    assert.equal(await aktiv.getAttribute('href'), '/home_monitoring_controlling_project/index/mc-ui');
  }
}, {  });

test('F04 - Reiter nur mit aktivem Modul und Recht view_home_monitoring_controlling (Rolle nur Tasks sieht ihn; ohne Modul, Nichtmitglied, ohne Rechte nicht)', async (s) => {
  const { page } = s;
  // Entwickler (nur Tasks-Recht): Reiter sichtbar, obwohl Zeit- und Personal-Recht fehlen
  await s.as('entwickler', async (e) => {
    await e.goto('/projects/mc-ui');
    assert.equal(await e.page.locator(MENU_LINK).count(), 1);
  });
  // Manager im Projekt ohne Modul: kein Reiter
  await s.goto('/projects/mc-ui-modul');
  assert.equal(await page.locator(MENU_LINK).count(), 0);
  // Nichtmitglieder sehen das private Projekt nicht (kein Reiter, kein Seitenzugriff)
  for (const konto of ['reporter', 'ohnerechte']) {
    await s.as(konto, async (n) => {
      await n.goto('/projects/mc-ui');
      assert.equal(await n.page.locator(MENU_LINK).count(), 0, konto);
      assert.equal((await n.goto(n.path('tasks'))).status(), 403, `${konto}: Tasks-Seite`);
    });
  }
}, {  });

run();
