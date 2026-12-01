# Monitoring & Controlling

Redmine-Plugin für Projektleiter: Das Projektmodul „Monitoring & Controlling by Project" zeigt den Stand eines Projekts samt Unterprojekten auf drei Seiten als Diagramme (Tickets, Stunden, Personal).

Plugin-ID: `redmine_monitoring_controlling` · Version: `0.2.1` (siehe `lib/redmine_monitoring_controlling.rb`, `VERSION`) · Änderungen: `update-change.md`

![Seite Tasks Management (Aufnahme aus der ursprünglichen Version des Plugins)](screenshotEn.png)

## Voraussetzungen

- Redmine 6.1.0 oder höher (getestet mit 6.1.6), Ruby 3.4. Auf älteren Redmine-Versionen bricht das Laden mit einer Fehlermeldung ab.
- Kein Basis-Plugin und keine weichen Abhängigkeiten zu anderen Plugins.
- Keine zusätzlichen Gems.

## Installation

1. Das Plugin-Verzeichnis muss `redmine_monitoring_controlling` heißen (Redmine verlangt Verzeichnis = Plugin-ID), auch wenn das Repository `monitoring-controlling` heißt:
   `plugins/redmine_monitoring_controlling/`
2. Es gibt keine Migration. Der Schritt `redmine:plugins:migrate` ist nicht nötig.
3. Redmine neu starten.
4. Projekt → Einstellungen → Module: „Monitoring & Controlling by Project" aktivieren.
5. Administration → Rollen und Rechte: die gewünschten Rechte (siehe Berechtigungen) den Rollen geben.

## Rücknahme

Das Plugin legt keine Tabellen an und schreibt keine Daten. Zum Entfernen genügt es, das Plugin-Verzeichnis zu löschen und Redmine neu zu starten. Das Modul und die Rollenrechte verschwinden von selbst.

## Funktionen

- Drei Seiten im Projektmenü unter „Monitoring & Controlling": Tasks Management, Time Management und Human Resource Management. Eine Menüleiste oberhalb der Diagramme wechselt zwischen ihnen.
- Fortschrittsbalken auf allen drei Seiten (überall gleich): offene gegen gelieferte (geschlossene) Tickets des Projekts samt Unterprojekten.
- Tasks Management: Tickets nach Status (Kreis und Säulen), nach Tracker (Kreis und gestapelte Säulen), verwaltbare und nicht verwaltbare Tickets sowie überfällige, gelieferte und noch zu liefernde Tickets. Die Listen „Unmanageable" und „Overdue" öffnen in einem Redmine-Fenster; ein Klick auf eine Statussäule öffnet die gefilterte Ticketliste.
- Time Management: geplante gegen gebuchte Stunden über die Zeit und je Zielversion.
- Human Resource Management: Tickets je Bearbeiter als Säulen und als gestapelter Balken je Status.
- Unterprojekte gehen mit in die Zahlen ein, wenn der Benutzer dort das Recht der Seite hat; ob das Modul im Unterprojekt aktiv ist, spielt keine Rolle (maßgeblich ist das Modul im aufgerufenen Projekt). Archivierte und geschlossene Unterprojekte zählen mit. Es zählen nur Tickets, Personen und Zeitbuchungen, die der Benutzer in Redmine sehen darf; Administrator und Benutzer mit allen Rechten sehen die Summen des ganzen Baums.
- Oberfläche in Deutsch, Englisch, Französisch, Polnisch, brasilianischem Portugiesisch, Russisch, Türkisch und Chinesisch.
- Die großen Diagramme haben einen Druckknopf. Einen Bild-Export (PNG, JPEG, PDF, SVG) gibt es nicht; das Plugin sendet nichts an einen Fremdserver.

## Berechtigungen

Das Projektmodul heißt `monitoring_controlling_project` („Monitoring & Controlling by Project"). Die Rechte lassen sich nur für Rollen mit Projektmitgliedschaft setzen (nicht für „Nichtmitglied" und „Anonym") und gelten auch in geschlossenen Projekten; archivierte Projekte bleiben gesperrt.

| Berechtigung | Erlaubt | Seite | Modul |
|---|---|---|---|
| `view_home_monitoring_controlling` | Ansehen (lesend) | Tasks Management; hängt auch am Menüeintrag | `monitoring_controlling_project` |
| `view_mc_time_mgmt_project` | Ansehen (lesend) | Time Management | `monitoring_controlling_project` |
| `view_mc_human_resource_mgmt_project` | Ansehen (lesend) | Human Resource Management | `monitoring_controlling_project` |

Jede Seite prüft das eigene Recht. Stunden zeigt die Time-Management-Seite zusätzlich nur, wo der Benutzer Zeitbuchungen sehen darf. Das Plugin schreibt nichts.

Hinweis: Ältere Installationen können die Rechte noch bei „Nichtmitglied" oder „Anonym" gespeichert haben. Sie bleiben wirksam und sollten vom Administrator entfernt werden (Rolle bearbeiten und speichern).

## Einstellungen

Keine. Das Plugin hat keine Einstellungsseite.

## Schnittstellen

Nur drei HTML-Seiten (GET), ohne Gewähr auf Beständigkeit; `:id` ist die Projektkennung oder die Projektnummer:

- `/home_monitoring_controlling_project/index/:id` (Tasks Management)
- `/mc_time_mgmt_project/index/:id` (Time Management)
- `/mc_human_resource_project/index/:id` (Human Resource Management; der Pfad weicht vom Controllernamen `mc_human_resource_mgmt_project` ab)

Eine unbekannte Kennung ergibt die Redmine-404-Seite. Es gibt keine JSON-Schnittstelle.

## Tests

In der Testumgebung: `test-env/scripts/test-variant.sh redmine_monitoring_controlling <Pfad zum Plugin> --slot N --keep` (Ruby), danach `test/browser/run.sh --slot N` (Browser, Playwright), zum Schluss `test-env/scripts/test-variant.sh --down N`.
Direkt in einer Redmine-Instanz: `bundle exec rake redmine:plugins:test NAME=redmine_monitoring_controlling RAILS_ENV=test`.
Testdaten sind synthetisch; Mails gehen nicht hinaus (nur Test-Zustellung). Die Tests sind den Funktionen F01 bis F28 zugeordnet (Testnamen `test_Fxx_...`).

## Version und Änderungen

Eine Quelle: `RedmineMonitoringControlling::VERSION` in `lib/redmine_monitoring_controlling.rb`. `init.rb` liest sie; `update-change.md` trägt dieselbe Version im Kopf und beschreibt die Änderungen für Anwender. Ein Test prüft die Gleichheit.

## Herkunft und Lizenz

Fork des Plugins „Redmine Monitoring Controlling" von Alexander Monteiro (Copyright 2012-2013), Lizenz GNU GPL Version 3, siehe `license.txt`.

Das Plugin bringt die Diagrammbibliotheken Highcharts 2.2.5 und Highstock 1.1.6 mit (`assets/javascripts/`). Ihre Lizenz ist offen: Vor kommerzieller Nutzung klären, ob sie erlaubt ist.
