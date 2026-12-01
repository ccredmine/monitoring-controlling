---
title: "Monitoring & Controlling – Sicherheit, Sichtbarkeit und Anpassung an Redmine 6.1"
version: "0.2.1"
---

# Monitoring & Controlling

Die drei Seiten des Projektmoduls (Tasks Management, Time Management, Human Resource Management im Projektmenü) zeigen jetzt nur noch Daten, die der angemeldete Benutzer in Redmine ohnehin sehen darf. Das Plugin ist sicherer geworden, nutzt Redmines eigene Bibliotheken und braucht Redmine 6.1.0 oder neuer. Der Bild-Export der Diagramme ist entfallen.

## Neu

- Hat ein Benutzer in einem Projekt nicht das Recht, Zeitbuchungen zu sehen, zeigt die Time-Management-Seite keine Stunden und keine Diagramme, sondern den Hinweis „Sie dürfen in diesem Projekt keine Zeitbuchungen sehen, daher werden keine Stunden angezeigt." Menü und Fortschrittsbalken bleiben. Der Text ist ins Deutsche übersetzt; in den übrigen Sprachen erscheint er vorerst auf Englisch.

## Geändert

- Sichtbarkeit der Tickets: Alle Zahlen, Diagramme, der Fortschrittsbalken und die beiden Ticketlisten („Unmanageable" und „Overdue") zählen nur Tickets, die der Benutzer nach den Regeln seiner Rolle sehen darf. Private Tickets und Tickets, die die Rolle ausblendet (zum Beispiel „nur eigene"), erscheinen nicht mehr. Sieht ein Benutzer keines der Tickets, erscheint der Hinweis „keine Tickets".
- Sichtbarkeit der Unterprojekte: Alle Unterprojekte des Projektbaums (auch auf tieferen Ebenen) gehen in die Zahlen ein, wenn der Benutzer dort das Recht der jeweiligen Seite hat und die Tickets sehen darf. Ob das Modul „Monitoring & Controlling by Project" im Unterprojekt aktiv ist, spielt keine Rolle; maßgeblich ist das Modul im aufgerufenen Projekt. Archivierte und geschlossene Unterprojekte zählen mit (für Benutzer, die dort vor der Archivierung Rechte hatten). Der Administrator und Benutzer mit allen Rechten in allen Unterprojekten sehen damit auf allen drei Seiten dieselben Zahlen wie vor der Version 0.2.0. Weniger sieht, wer im Unterprojekt kein Mitglied ist oder das Recht nicht hat (gewollt). Unterprojekte ohne Ticket- oder Zeiterfassungsmodul und Projekte, die zum Löschen vorgemerkt sind, zählen nicht (Redmines eigene Regeln).
- Fortschrittsbalken: Er zeigt auf allen drei Seiten dieselben Zahlen, nämlich die Tickets aller Projekte, in denen der Benutzer mindestens eines der drei Seitenrechte hat.
- Stunden: Soll- und Ist-Stunden stammen nur aus Projekten, in denen der Benutzer Zeitbuchungen sehen darf, und es zählen nur Buchungen, die er sehen darf (bei der Rolle „nur eigene Zeitbuchungen" also nur seine eigenen).
- Personen: Die Human-Resource-Seite zeigt nur Bearbeiter, die der Benutzer nach Redmines Benutzersichtbarkeit sehen darf. Tickets nicht sichtbarer Bearbeiter erscheinen weder in den Säulen und Balken noch unter „unassigned". Bearbeiter ohne sichtbares Ticket werden nicht aufgeführt. Gesperrte Konten sieht nur der Administrator.
- Prozentangaben: Die Prozentwerte der Statustorte beziehen sich auf alle gezählten Tickets des Projekts samt Unterprojekten. Ein Oberprojekt ohne eigene Tickets zeigt die Diagramme, sobald berechtigte Unterprojekte sichtbare Tickets haben; der Hinweis „keine Tickets" erscheint nur, wenn wirklich keines zu sehen ist.
- Tooltip der Management-Torte: Der Nenner ist jetzt die Zahl der gezählten Tickets des Projektbaums (zum Beispiel „of 8" statt „of 6") und nicht mehr nur die Tickets des Hauptprojekts einschließlich nicht sichtbarer.
- Dialoge: Die Listen „Unmanageable(s)" und „Overdue" öffnen als Redmine-Fenster statt in der bisherigen Thickbox. Inhalt, Titel, Reihenfolge und das rote „… day(s) late" sind gleich. Geschlossen wird mit „x" oder der Esc-Taste, nicht mehr mit einem Klick auf die abgedunkelte Fläche.
- Redmines eigene Hinweise (Tooltips) funktionieren auf den drei Seiten wieder. Das Plugin bringt kein eigenes jQuery und keine eigene Rails-Skriptdatei mehr mit; der bisherige Skriptfehler und die Anfrage auf ein fehlendes Ladebild entfallen. Auch die globale Abstandsregel der Thickbox, die auf die ganze Redmine-Seite wirkte, ist weg.
- Diagramm-Export: Die Exportschaltfläche mit „Download PNG/JPEG/PDF/SVG" ist entfernt. Es bleibt der Druckknopf an den großen Diagrammen. Es wird nichts mehr an einen Fremdserver gesendet.
- Berechtigungen: Die drei Rechte lassen sich nur noch für Rollen mit Projektmitgliedschaft setzen, nicht mehr für „Nichtmitglied" und „Anonym". Die Seiten sind jetzt auch in geschlossenen Projekten erreichbar; bei archivierten Projekten bleibt der Zugriff gesperrt.
- Adresse: Eine unbekannte Projektkennung zeigt jetzt die Redmine-Seite „404".
- Voraussetzung: Das Plugin braucht Redmine 6.1.0 oder neuer; auf älteren Versionen bricht das Laden mit einer Fehlermeldung ab. Das Plugin-Verzeichnis muss `redmine_monitoring_controlling` heißen.

## Behoben

- Sicherheit: Namen von Projekten, Status, Trackern, Bearbeitern, Gruppen und Versionen können kein Skript mehr in die Seite einschleusen. Namen mit „&", Rückstrich oder Hochkomma erscheinen in Titeln und Legenden korrekt statt als „&amp;" oder mit leerem Diagramm. HTML-Auszeichnung in Namen wird als Text gezeigt und nicht mehr als Link oder Fettschrift gezeichnet.
- Das gestapelte Balkendiagramm der Human-Resource-Seite („Assignee and issues by situation") blieb leer und erscheint jetzt: je Status eine Reihe, Segmente je Bearbeiter, ein Klick öffnet die gefilterte Ticketliste.
- Der Fortschrittsbalken in der Menüleiste erscheint jetzt auch auf der Human-Resource-Seite eines Projekts ohne Tickets (zweimal „0.00 %"). Dort bleibt allerdings ein Diagrammfehler im Browser bestehen, der nichts anzeigt.
- Die Adresse mit Projektnummer statt Kennung lieferte einen Serverfehler (HTTP 500) und liefert jetzt die Seite.

## Hinweis für Administratoren

Haken für die drei Rechte, die bereits in den Rollen „Nichtmitglied" oder „Anonym" gespeichert sind, bleiben wirksam, auch wenn sie sich dort nicht mehr setzen lassen. Bitte die Rolle „Nichtmitglied" und die Rolle „Anonym" bearbeiten und speichern, damit die Haken verschwinden.

Die Highcharts-Bibliotheken im Plugin sind alt (Version 2.2.5 und 1.1.6). Ob ihre Lizenz die kommerzielle Nutzung erlaubt, ist offen und sollte geklärt werden.
