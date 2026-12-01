// Gemeinsame Hilfen und erwartete Zahlen der mc-ui-Testwelt (siehe seed_world.rb) fuer die Browser-Tests.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const PLUGIN_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');

// Namen der Teststapel-Installation (deutsche Status, Tracker "Fehler" und "Feature" der Testumgebung).
export const STATUS = { neu: 'Neu', arbeit: 'In Bearbeitung', geloest: 'Gelöst', feedback: 'Feedback', erledigt: 'Erledigt', abgewiesen: 'Abgewiesen' };
export const TRACKER = { fehler: 'Fehler', feature: 'Feature' };
export const PROJEKT = '[mc-ui] Hauptprojekt';
// Q19: Namen mit Angriffstext aus support/seed_world.rb (Projekt mc-ui-xss); der Statusname ist die vorübergehende Umbenennung von "Neu"
export const XSS_PROJEKT = '[mc-ui] <a href="javascript:alert(4)">x</a> <b>fett</b> & Test\\';
export const XSS_STATUS = '</script><svg onload=alert(5)>';
export const XSS_TRACKER = '</script><svg onload=alert(6)>';
/**
 * Text, wie ihn die Seite an Highcharts übergibt (McTools.chart_text): "<" und ">" als &lt; und &gt;, vor jedem Anführungszeichen ein
 * unsichtbares Leerzeichen (U+200B). Gezeichnet erscheint der Originaltext (gezeichnet(...) entfernt das unsichtbare Zeichen wieder).
 */
export const chartText = (text) => text.replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '\u200b"');
export const gezeichnet = (texte) => texte.map((t) => t.replace(/\u200b/g, ''));

/** Datum "heute" des Servers (Header Date der Antwort, GMT; der Container laeuft in UTC) als Date um 0 Uhr UTC. */
export function serverToday(res) {
  const d = new Date(res.headers()['date']);
  return new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
}
export const addDays = (d, n) => new Date(d.getTime() + n * 86400000);
/** Formatiert ein Datum wie Rubys strftime fuer %Y %m %d (genug fuer die default_date_format-Werte der Sprachdateien). */
export function strftime(d, pattern) {
  const p2 = (n) => String(n).padStart(2, '0');
  return pattern.replace('%Y', d.getUTCFullYear()).replace('%m', p2(d.getUTCMonth() + 1)).replace('%d', p2(d.getUTCDate()));
}

/** Liest einen Schluessel (zweite Ebene) aus config/locales/<lang>.yml des Plugins (einfacher Zeilenleser, keine YAML-Bibliothek noetig). */
export function localeValue(lang, key) {
  const text = fs.readFileSync(path.join(PLUGIN_DIR, 'config/locales', `${lang}.yml`), 'utf8');
  const m = text.match(new RegExp(`^\\s+${key}:\\s*"(.*)"\\s*$`, 'm'));
  if (!m) throw new Error(`Schluessel ${key} fehlt in ${lang}.yml`);
  return m[1];
}

/** Text der SVG-Texte eines Diagramm-Containers (Titel, Beschriftungen, Achsen, Legende). */
export const svgTexts = (page, scope) => page.evaluate((sc) =>
  [...document.querySelectorAll(`${sc} .highcharts-container text`)].map((t) => t.textContent.trim()).filter(Boolean), scope);
