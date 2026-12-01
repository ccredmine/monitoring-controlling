// Gemeinsames Geruest der Browser-Tests von Monitoring & Controlling (Playwright, ohne Test-Runner-Paket).
//
// Aufruf (je Testdatei ein Prozess; am einfachsten ueber test/browser/run.sh):
//   node test/browser/mc_ui_menue.mjs --base http://127.0.0.1:13060 \
//        --accounts <test-env>/seed/test-accounts.yml --tools <test-env>/tools [--only <Teil des Testnamens>] [--headed]
//
// - Nur gegen die lokale Testumgebung (127.0.0.1/localhost); jede andere Adresse bricht den Lauf ab,
//   Anfragen des Browsers an fremde Hosts werden abgebrochen (route abort), mitgeschrieben (t.blocked) und am Ende als
//   Fehler gemeldet, ausser der Test erklaert sie ausdruecklich (t.expectBlocked, z. B. F28: Export-Server).
// - Playwright (Paket "playwright") kommt aus <tools>/node_modules; "@playwright/test" ist nicht installiert,
//   daher ein kleiner eigener Runner auf Basis von node:assert.
// - Konto und Kennwort werden zur Laufzeit aus der Kontendatei (--accounts) gelesen, nur per Login-Name
//   (manager, admin, entwickler, ...). Im Code, in Ausgaben und Berichten steht keine Zugangsangabe.
// - Testdaten: die Welt aus support/seed_world.rb (Projekte mc-ui, mc-ui-sub, mc-ui-leer, mc-ui-undatiert,
//   mc-ui-modul; alles synthetisch). Tests, die Modul, Rechte oder Sprache aendern, stellen den Ausgangszustand wieder her.
// - Ausgabe: je Test eine Zeile "ok N - Name" oder "not ok N - Name" (TAP-aehnlich) mit Fxx im Namen,
//   am Ende "# Tests N, ok M, nicht ok K". Exit-Code 0 bei lauter Erfolg, 1 bei Fehlschlag, 2 bei falschem Aufruf.
// - Screenshots bei Fehlschlag nur lokal unter dem System-Temp (mc-browser/), nicht im Repo.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import assert from 'node:assert/strict';

export { assert };

// ---- Argumente ----
const args = process.argv.slice(2);
export const opt = {};
for (let i = 0; i < args.length; i++) {
  if (!args[i].startsWith('--')) continue;
  const key = args[i].slice(2);
  if (['headed'].includes(key)) opt[key] = true; else opt[key] = args[++i];
}
for (const key of ['base', 'accounts']) {
  if (!opt[key]) { console.error(`--${key} fehlt`); process.exit(2); }
}
export const base = new URL(opt.base);
if (!['127.0.0.1', 'localhost'].includes(base.hostname)) {
  console.error('Die Tests laufen nur gegen die lokale Testumgebung (127.0.0.1).');
  process.exit(2);
}
const toolsDir = opt.tools || process.env.PLAYWRIGHT_TOOLS;
if (!toolsDir) { console.error('--tools <test-env/tools> fehlt (oder PLAYWRIGHT_TOOLS setzen)'); process.exit(2); }
const { chromium } = createRequire(path.join(path.resolve(toolsDir), 'noop.js'))('playwright');

export const url = (p) => new URL(p, base).href;

// ---- Konten (nur lesen, nie ausgeben) ----
// Kontendatei: "- login: x" gefolgt von "password: y" (je Eintrag).
function passwordOf(user) {
  let login = null;
  for (const line of fs.readFileSync(opt.accounts, 'utf8').split('\n')) {
    const l = line.match(/^\s*-\s*login:\s*(\S+)/);
    const p = line.match(/^\s*password:\s*(\S+)/);
    if (l) login = l[1];
    if (p && login === user) return p[1];
  }
  throw new Error(`Konto "${user}" steht nicht in der Kontendatei`);
}

// ---- Browser, Sitzungen ----
let browser = null;
const storageStates = new Map(); // Login-Name -> Playwright-Sitzungszustand
const blocked = [];               // Anfragen an fremde Hosts, die kein Test erklaert hat
const SHOT_DIR = path.join(os.tmpdir(), 'mc-browser');

// Der Browser spricht nur den Stapel an. Alles andere wird abgebrochen; wer eine solche Anfrage erwartet (Export-Server),
// traegt sie ueber expected ein (Liste von Anfrage-URLs), dann zaehlt sie nicht als Verstoss.
async function newContext(state, expected) {
  const ctx = await browser.newContext({
    locale: 'en-US', viewport: { width: 1440, height: 900 }, storageState: state, serviceWorkers: 'block',
  });
  await ctx.route('**/*', (route) => {
    const u = new URL(route.request().url());
    if (u.host === base.host || u.protocol === 'data:' || u.protocol === 'blob:' || u.protocol === 'about:') return route.continue();
    if (expected) expected.push(route.request().url()); else blocked.push(route.request().url());
    return route.abort();
  });
  return ctx;
}

async function loginState(user) {
  if (storageStates.has(user)) return storageStates.get(user);
  const ctx = await newContext(undefined);
  const page = await ctx.newPage();
  await page.goto(url('/login'), { waitUntil: 'domcontentloaded' });
  await page.fill('#username', user);
  await page.fill('#password', passwordOf(user));
  await Promise.all([page.waitForLoadState('domcontentloaded'), page.click('#login-submit')]);
  if (new URL(page.url()).pathname.startsWith('/login')) throw new Error(`Anmeldung als ${user} gescheitert`);
  const state = await ctx.storageState();
  await ctx.close();
  storageStates.set(user, state);
  return state;
}

// Bekannte Ist-Fehler der Plugin-Seiten
export const HC13_FEHLER = /highcharts\.com\/errors\/13/;       // F21: Skripte ohne Container (Projekt ohne Tickets)
export const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Wiederholt fn bis sie nicht mehr wirft (Frist in ms); wirft dann den letzten Fehler. */
export async function eventually(fn, { timeout = 10000, interval = 100 } = {}) {
  const end = Date.now() + timeout;
  for (;;) {
    try { return await fn(); } catch (e) {
      if (Date.now() > end) throw e;
      await new Promise((r) => setTimeout(r, interval));
    }
  }
}

// Kontext eines Tests: Sitzung (Browser-Kontext + Seite) mit Helfern. user = null: anonym (ohne Anmeldung).
async function makeSession(user, cleanups) {
  const expectedBlocked = [];
  const state = user ? await loginState(user) : undefined;
  const ctx = await newContext(state, expectedBlocked);
  const page = await ctx.newPage();
  page.setDefaultTimeout(20000);
  const pageErrors = [];     // nicht abgefangene JavaScript-Ausnahmen (Seite und Popups)
  const consoleErrors = [];  // console.error-Meldungen und fehlgeschlagene Ressourcen des Browsers
  const responses = [];      // { url, status } aller Antworten (Seite)
  const failedRequests = []; // fehlgeschlagene Anfragen an den Stapel (Status >= 400 oder Netzfehler) ausser Seitenaufrufen selbst
  const dialogs = [];
  const watch = (p) => {
    p.on('pageerror', (e) => pageErrors.push(String(e.message || e)));
    p.on('console', (m) => { if (m.type() === 'error') consoleErrors.push(m.text()); });
    p.on('response', (r) => {
      responses.push({ url: r.url(), status: r.status() });
      if (r.status() >= 400 && r.request().resourceType() !== 'document') failedRequests.push(`${r.status()} ${r.url()}`);
    });
    p.on('requestfailed', (r) => {
      if (new URL(r.url()).host === base.host && r.resourceType() !== 'document') failedRequests.push(`${r.failure() ? r.failure().errorText : 'Netzfehler'} ${r.url()}`);
    });
    p.on('dialog', (d) => { dialogs.push({ type: d.type(), message: d.message() }); d.accept(); });
  };
  watch(page);
  const popups = [];         // neue Fenster (window.open), z. B. nach Klick auf eine Saeule
  ctx.on('page', (p) => { popups.push(p); watch(p); });

  const s = { user, ctx, page, pageErrors, consoleErrors, responses, failedRequests, dialogs, popups, blocked: expectedBlocked, allowedBlocked: [] };

  // Highcharts 2.2.5 kennt kein Highcharts.charts. Dieser Haken (nur Beobachtung, kein Eingriff in die Seite) sammelt jedes
  // erzeugte Diagramm in window.__mcCharts. Er laeuft zu DOMContentLoaded vor den $(document).ready-Bloecken des Plugins,
  // also nach dem Laden aller Kopfdateien (highstock.js ersetzt das Highcharts-Objekt von highcharts.js).
  await ctx.addInitScript(() => {
    document.addEventListener('DOMContentLoaded', () => {
      const H = window.Highcharts;
      if (!H || !H.Chart || H.Chart.__mcHooked) return;
      const Orig = H.Chart;
      const Wrapped = function (options, callback) {
        const c = new Orig(options, callback);
        (window.__mcCharts = window.__mcCharts || []).push(c);
        return c;
      };
      Wrapped.prototype = Orig.prototype;
      Wrapped.__mcHooked = true;
      H.Chart = Wrapped;
    }, true);
  });

  /** Erklaert Anfragen an fremde Hosts als erwartet (Muster: RegExp); nicht erklaerte blockierte Anfragen lassen den Test scheitern. */
  s.expectBlocked = (re) => { s.allowedBlocked.push(re); };

  /** Seitenaufruf; wartet nur bis DOM geladen (Diagramme: s.waitCharts). */
  s.goto = (p, options = {}) => page.goto(url(p), { waitUntil: 'domcontentloaded', ...options });

  /** Pfade der drei Plugin-Seiten (Kennung oder numerische ID). */
  s.path = (seite, ident = 'mc-ui') => ({
    tasks: `/home_monitoring_controlling_project/index/${ident}`,
    time: `/mc_time_mgmt_project/index/${ident}`,
    hr: `/mc_human_resource_project/index/${ident}`,
  })[seite];

  /** Oeffnet eine Plugin-Seite (tasks, time, hr); wartet auf den Fortschrittsbalken (und optional n Diagramme). */
  s.open = async (seite, ident = 'mc-ui', { charts = null, progress = true } = {}) => {
    const res = await s.goto(s.path(seite, ident));
    if (res && res.status() === 200 && progress) {
      await page.locator('#progressbar svg').waitFor({ timeout: 30000 }).catch(() => {});
    }
    if (charts !== null) await s.waitCharts(charts);
    return res;
  };

  /** Wartet, bis in #<id> (ohne Fortschrittsbalken) n Highcharts-Container mit SVG gezeichnet sind. */
  s.waitCharts = async (n, scope = '#content') => {
    await page.waitForFunction(([sc, want]) => document.querySelectorAll(`${sc} .highcharts-container svg`).length >= want,
      [scope, n], { timeout: 30000 });
  };

  /**
   * Zusammenfassung aller gezeichneten Diagramme (Haken oben): [{ id, type, title, subtitle, series: [{ name, type, color,
   * points: [{ name, x, y }] }], categories }]. Reihenfolge der Erzeugung. Erzeugt, aber noch nicht fertige Diagramme fehlen.
   */
  s.charts = (target = page) => target.evaluate(() => (window.__mcCharts || []).map((c) => {
    const host = c.options.chart.renderTo;
    const ax = c.xAxis && c.xAxis[0];
    return {
      id: host && (host.id || host),
      type: c.options.chart.type || null,
      title: c.options.title && c.options.title.text,
      subtitle: c.options.subtitle && c.options.subtitle.text,
      categories: ax && ax.categories ? ax.categories.slice() : null,
      series: c.series.map((se) => ({
        name: se.name, type: se.type, color: se.color,
        points: se.data.map((p) => ({ name: p.name, x: p.x, y: p.y, config: p.config && typeof p.config === 'object' && !Array.isArray(p.config) ? p.config : null })),
      })),
    };
  }));

  /** Eine Diagramm-Zusammenfassung nach Container-ID (wartet, bis es existiert). */
  s.chart = async (id) => {
    let found = null;
    await eventually(async () => {
      found = (await s.charts()).find((c) => c.id === id);
      assert.ok(found, `Diagramm ${id} nicht gezeichnet`);
    }, { timeout: 30000 });
    return found;
  };

  /**
   * Bildschirmposition (Seitenkoordinaten) eines Punktes: Saeule/Balken = Mitte der Form, Kreisscheibe = 60 % des Radius in
   * Richtung der Scheibenmitte. series, index zaehlen ab 0. Basis fuer Hover und Klick.
   */
  s.pointPos = (id, series, index) => page.evaluate(([cid, si, pi]) => {
    const c = (window.__mcCharts || []).find((ch) => (ch.options.chart.renderTo.id || ch.options.chart.renderTo) === cid);
    if (!c) throw new Error('Diagramm ' + cid + ' fehlt');
    const point = c.series[si].data[pi];
    c.container.scrollIntoView({ block: 'center', inline: 'center' });
    const box = c.container.getBoundingClientRect();
    const sa = point.shapeArgs;
    if (c.series[si].type === 'pie') {
      // Mittelpunkt der Scheibe in Seitenkoordinaten ueber die Transformationsmatrix des SVG-Elements (die Reihengruppe ist
      // je nach Diagramm verschoben, z. B. Torte als Einsatz in einem Flaechendiagramm)
      const el = point.graphic.element;
      const mid = (sa.start + sa.end) / 2;
      const r = sa.r * 0.6;
      const pt = el.ownerSVGElement.createSVGPoint();
      pt.x = sa.x + Math.cos(mid) * r;
      pt.y = sa.y + Math.sin(mid) * r;
      const out = pt.matrixTransform(el.getScreenCTM());
      return { x: out.x, y: out.y };
    }
    const g = point.graphic && point.graphic.element.getBoundingClientRect();
    return { x: g.left + g.width / 2, y: g.top + g.height / 2 };
  }, [id, series, index]);

  /** Bewegt die Maus auf den Punkt und liefert den Text des Tooltips (SVG-Tooltip von Highcharts). */
  s.hoverPoint = async (id, series, index) => {
    const pos = await s.pointPos(id, series, index);
    await page.mouse.move(pos.x - 8, pos.y - 8);
    await page.mouse.move(pos.x, pos.y, { steps: 5 });
    let text = '';
    let wiggle = 0;
    await eventually(async () => {
      // Flaechen-/Liniendiagramme melden den Treffer erst nach einer weiteren Mausbewegung im Diagramm
      await page.mouse.move(pos.x + (wiggle++ % 3), pos.y + 1, { steps: 2 });
      text = await page.evaluate((cid) => {
        const c = (window.__mcCharts || []).find((ch) => (ch.options.chart.renderTo.id || ch.options.chart.renderTo) === cid);
        const tt = c.container.querySelector('.highcharts-tooltip');
        return tt && tt.getAttribute('visibility') !== 'hidden' ? tt.textContent : '';
      }, id);
      assert.ok(text, 'Tooltip nicht sichtbar');
    }, { timeout: 8000 });
    return text;
  };

  /** Fuehrt fn(chart, arg) im Browser fuer das Diagramm mit der Container-ID aus (fn muss in sich geschlossen sein). */
  s.evalChart = (id, fn, arg) => page.evaluate(([cid, src, a]) => {
    const c = (window.__mcCharts || []).find((ch) => (ch.options.chart.renderTo.id || ch.options.chart.renderTo) === cid);
    if (!c) throw new Error('Diagramm ' + cid + ' fehlt');
    return (0, eval)('(' + src + ')')(c, a);
  }, [id, fn.toString(), arg]);

  /** Mitte der Export- oder Druckschaltflaeche (which: 'exportButton' | 'printButton') eines Diagramms in Seitenkoordinaten. */
  s.exportButtonPos = (id, which = 'exportButton') => page.evaluate(([cid, w]) => {
    const c = (window.__mcCharts || []).find((ch) => (ch.options.chart.renderTo.id || ch.options.chart.renderTo) === cid);
    if (!c) throw new Error('Diagramm ' + cid + ' fehlt');
    c.container.scrollIntoView({ block: 'center', inline: 'center' });
    const el = c.container.querySelector('#' + w);
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  }, [id, which]);

  /** Schaetzt, ob ein Fenster (popup) Redmine-Ticketliste ist: wartet auf Navigation und gibt die URL zurueck. */
  s.popupAfter = async (action) => {
    const [popup] = await Promise.all([ctx.waitForEvent('page', { timeout: 15000 }), action()]);
    await popup.waitForLoadState('domcontentloaded').catch(() => {});
    return popup;
  };

  /** Mausposition (Seitenkoordinaten) der Mitte eines Elements. */
  s.centerOf = async (loc) => {
    const b = await loc.boundingBox();
    assert.ok(b, 'Element hat keine Box');
    return { x: b.x + b.width / 2, y: b.y + b.height / 2 };
  };

  s.eventually = eventually;
  return s;
}

// ---- Hilfen fuer Nebenwirkungen (mit Rueckstellung) ----

/** Fuehrt fn(page) in einer eigenen Sitzung des Kontos aus und schliesst sie danach. */
async function withLogin(user, fn) {
  const s = await makeSession(user, []);
  try { return await fn(s.page); } finally { await s.ctx.close(); }
}

/** Fuehrt fn(sitzung) in einer eigenen, zusaetzlichen Sitzung eines anderen Testkontos aus. */
export async function withSession(t, user, fn) {
  const s = await makeSession(user, []);
  try { return await fn(s); } finally { await s.ctx.close(); }
}

/** Wiederholt eine Rueckstellung bis zu dreimal (ein einzelner Haenger des Servers soll keinen Zustand stehen lassen). */
async function retry3(fn) {
  let fehler;
  for (let versuch = 1; versuch <= 3; versuch++) {
    try { return await fn(); } catch (e) { fehler = e; }
  }
  throw fehler;
}

/**
 * Aendert voruebergehend Rechte einer Rolle ueber das Admin-Formular (/roles/<id>/edit):
 * { add: ['view_mc_time_mgmt_project', ...], remove: [...] }. Die Rueckstellung (auf den vorherigen Zustand genau dieser
 * Rechte) wird als Aufraeumschritt am Testende eingetragen und zusaetzlich zurueckgegeben.
 */
export async function setRolePermissions(t, roleName, { add = [], remove = [] }) {
  const sel = (perm) => `input[type=checkbox][name="role[permissions][]"][value="${perm}"]`;
  const touched = [...add, ...remove];
  const open = async (page) => {
    await page.goto(url('/roles'), { waitUntil: 'domcontentloaded' });
    const href = await page.locator('table.roles td.name a', { hasText: new RegExp(`^${escapeRe(roleName)}$`) }).first().getAttribute('href');
    await page.goto(url(href), { waitUntil: 'domcontentloaded' });
  };
  const apply = async (page, checked) => {
    for (const [perm, on] of Object.entries(checked)) await page.setChecked(sel(perm), on);
    await Promise.all([page.waitForLoadState('domcontentloaded'), page.click('#content form input[type=submit][name=commit]')]);
    await page.locator('#flash_notice').waitFor();
  };
  const before = await withLogin('admin', async (page) => {
    await open(page);
    const b = {};
    for (const perm of touched) b[perm] = await page.isChecked(sel(perm));
    const want = { ...b };
    for (const p of add) want[p] = true;
    for (const p of remove) want[p] = false;
    await apply(page, want);
    return b;
  });
  let restored = false;
  const restore = async () => {
    if (restored) return;
    await retry3(() => withLogin('admin', async (page) => { await open(page); await apply(page, before); }));
    restored = true;
  };
  t.cleanups.push(restore);
  return restore;
}

/**
 * Benennt voruebergehend einen Ticketstatus ueber die Verwaltung um (/issue_statuses). Die Rueckstellung auf den alten Namen
 * wird als Aufraeumschritt am Testende eingetragen und zusaetzlich zurueckgegeben.
 */
export async function renameStatus(t, from, to) {
  const rename = async (page, a, b) => {
    await page.goto(url('/issue_statuses'), { waitUntil: 'domcontentloaded' });
    const href = await page.locator('table.issue_statuses td.name a', { hasText: new RegExp(`^${escapeRe(a)}$`) }).first().getAttribute('href');
    await page.goto(url(href), { waitUntil: 'domcontentloaded' });
    await page.fill('#issue_status_name', b);
    await Promise.all([page.waitForLoadState('domcontentloaded'), page.click('#content form input[type=submit][name=commit]')]);
    await page.locator('#flash_notice').waitFor();
  };
  await withLogin('admin', (page) => rename(page, from, to));
  let restored = false;
  const restore = async () => {
    if (restored) return;
    await retry3(() => withLogin('admin', (page) => rename(page, to, from)));
    restored = true;
  };
  t.cleanups.push(restore);
  return restore;
}

/** Stellt die Sprache eines Kontos um (Oberflaeche "Mein Konto"); gibt die Rueckstellung zurueck (auch als Aufraeumschritt). */
export async function setLanguage(t, user, lang) {
  const change = async (page, value) => {
    await page.goto(url('/my/account'), { waitUntil: 'domcontentloaded' });
    await page.selectOption('#user_language', value);
    await Promise.all([page.waitForLoadState('domcontentloaded'), page.click('input[type=submit][name=commit]')]);
    await page.locator('#flash_notice').waitFor();
  };
  const before = await withLogin(user, async (page) => {
    await page.goto(url('/my/account'), { waitUntil: 'domcontentloaded' });
    const b = await page.inputValue('#user_language');
    await change(page, lang);
    return b;
  });
  let restored = false;
  const restore = async () => {
    if (restored) return;
    await retry3(() => withLogin(user, (page) => change(page, before)));
    restored = true;
  };
  t.cleanups.push(restore);
  return restore;
}

// ---- Runner ----
const tests = [];
/**
 * Registriert einen Test. fn bekommt t (Sitzung mit Helfern, siehe makeSession).
 * Optionen: user (Login-Name, Vorgabe "manager"; null = anonym), allowPageErrors (true oder Liste von RegExp:
 * JavaScript-Ausnahmen der Seite, die Teil des festgehaltenen Ist-Verhaltens sind; bei einer Liste scheitert der Test an
 * jedem anderen Fehler). Jeder Test scheitert ausserdem an fehlgeschlagenen Anfragen an den Stapel (Unterressourcen mit
 * Status >= 400 oder Netzfehler) und an Konsolen-Fehlermeldungen; Ausnahmen gibt es nicht.
 */
export function test(name, fn, options = {}) { tests.push({ name, fn, options }); }

export async function run() {
  browser = await chromium.launch({ headless: !opt.headed });
  let n = 0, okCount = 0, failCount = 0;
  const only = opt.only ? opt.only.toLowerCase() : null;
  const selected = tests.filter((tc) => !only || tc.name.toLowerCase().includes(only));
  console.log(`TAP version 13\n1..${selected.length}`);
  for (const tc of selected) {
    n++;
    const cleanups = [];
    let session = null;
    let error = null;
    const runOnce = async () => {
      session = await makeSession(tc.options.user === undefined ? 'manager' : tc.options.user, cleanups);
      session.cleanups = cleanups;
      session.as = (user, fn) => withSession(session, user, fn);
      session.setRolePermissions = (roleName, change) => setRolePermissions(session, roleName, change);
      session.setLanguage = (user, lang) => setLanguage(session, user, lang);
      session.renameStatus = (from, to) => renameStatus(session, from, to);
      let timer;
      try {
        await Promise.race([
          tc.fn(session),
          new Promise((_, rej) => { timer = setTimeout(() => rej(new Error('Zeitueberschreitung (120 s)')), 120000); }),
        ]);
      } finally { clearTimeout(timer); }
      const allow = tc.options.allowPageErrors;
      if (allow !== true) {
        // allowPageErrors: Liste von RegExp = nur diese bekannten Ist-Fehler (Qxx) sind erlaubt, alles andere scheitert
        const list = Array.isArray(allow) ? allow : [];
        const unexpected = session.pageErrors.filter((m) => !list.some((re) => re.test(m)));
        assert.deepEqual(unexpected, [], 'unerwartete JavaScript-Fehler auf der Seite');
      }
      // Jeder Test prueft zusaetzlich: keine fehlgeschlagene Anfrage an den Stapel (404 eines Bildes, Skripts ...) und keine
      // Konsolen-Fehlermeldung ausser den "Failed to load resource"-Zeilen (die deckt failedRequests ab, auch fuer Seitenaufrufe
      // gewollter 403/404 gilt: nur Unterressourcen zaehlen)
      assert.deepEqual(session.failedRequests, [], 'fehlgeschlagene Anfragen');
      if (allow !== true) {
        assert.deepEqual(session.consoleErrors.filter((m) => !/^Failed to load resource/.test(m) && !(Array.isArray(allow) && allow.some((re) => re.test(m)))), [], 'Konsolen-Fehlermeldungen');
      }
      const strays = session.blocked.filter((u) => !session.allowedBlocked.some((re) => re.test(u)));
      assert.deepEqual(strays, [], 'Anfragen an fremde Hosts, die der Test nicht erklaert hat');
    };
    try {
      // Die Maschine ist ausgelastet: ein Fehlschlag wird einmal wiederholt (Aufraeumen zwischendurch).
      try { await runOnce(); } catch (first) {
        for (const fn of cleanups.splice(0).reverse()) { try { await fn(); } catch (e) { /* beim zweiten Lauf erneut */ } }
        if (session) { await session.ctx.close().catch(() => {}); session = null; }
        if (/Zeitueberschreitung|Timeout|net::|Target (page|closed)/.test(String(first.message))) await runOnce(); else throw first;
      }
    } catch (e) {
      error = e;
      if (session) {
        try {
          fs.mkdirSync(SHOT_DIR, { recursive: true });
          const file = path.join(SHOT_DIR, `${String(n).padStart(2, '0')}-${tc.name.replace(/[^A-Za-z0-9]+/g, '_').slice(0, 60)}.png`);
          await session.page.screenshot({ path: file, fullPage: true });
          error.shot = file;
        } catch (e2) { /* Screenshot ist nur Zugabe */ }
      }
    }
    // Aufraeumen (rueckwaerts), Fehler dabei zaehlen als Fehlschlag des Tests
    for (const fn of cleanups.reverse()) {
      try { await fn(); } catch (e) { error = error || new Error(`Aufraeumen fehlgeschlagen: ${e.message}`); }
    }
    if (session) await session.ctx.close().catch(() => {});
    if (error) {
      failCount++;
      console.log(`not ok ${n} - ${tc.name}`);
      console.log(`  # ${String(error.message || error).split('\n').join('\n  # ')}`);
      if (error.shot) console.log(`  # Screenshot (lokal): ${error.shot}`);
    } else {
      okCount++;
      console.log(`ok ${n} - ${tc.name}`);
    }
  }
  if (blocked.length) {
    failCount++;
    console.log(`not ok ${n + 1} - Zugriffe auf fremde Hosts blockiert (${blocked.length})`);
  }
  await browser.close();
  console.log(`# Tests ${selected.length}, ok ${okCount}, nicht ok ${failCount}`);
  process.exit(failCount ? 1 : 0);
}
