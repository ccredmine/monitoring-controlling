# frozen_string_literal: true

# Synthetische Testwelt fuer die Browser-Tests von Monitoring & Controlling (nur im Wegwerf-Stapel!).
#
# Aufruf (durch test/browser/run.sh):
#   docker exec -i <redmine-container> bash -lc 'cd /usr/src/redmine && bin/rails runner -' < seed_world.rb
#
# Voraussetzung: die Konten admin, manager, entwickler, reporter und ohnerechte aus seed/test-accounts.yml
# existieren (Seed der Testumgebung). Das Skript ist wiederholbar: Projekte, Rollen, Benutzer und Versionen werden nur
# angelegt, wenn es sie nicht gibt; die Tickets und Zeitbuchungen der mc-ui-Projekte werden bei jedem Lauf geloescht und
# neu angelegt (Faelligkeiten sind relativ zu heute). Mails werden nicht zugestellt. Alle Daten sind erfunden,
# Adressen nur unter example.test.
#
# Welt (Tickets M1..M6, S1, S2 wie in test/test_helper.rb der Ruby-Tests, ohne die verborgenen/archivierten Projekte):
#   mc-ui            "[mc-ui] Hauptprojekt"   Module Tickets, Zeiterfassung, M&C; Tracker 1 und 2 der Installation
#   mc-ui-sub        "[mc-ui] Unterprojekt"   Unterprojekt von mc-ui
#   mc-ui-leer       "[mc-ui] Leer"           Modul aktiv, keine Tickets (F15, F18, F21)
#   mc-ui-undatiert  "[mc-ui] Undatiert"      Modul aktiv, ein Ticket ohne Faelligkeit (F18 mit Tickets)
#   mc-ui-eltern     "[mc-ui] Eltern"       Modul aktiv, keine eigenen Tickets (Q09: Oberprojekt mit Ticket nur im Unterprojekt)
#   mc-ui-kind       "[mc-ui] Kind"         Unterprojekt von mc-ui-eltern, ein Ticket K1 (offen, T+4, 2.0h, Anna)
#   mc-ui-modul      "[mc-ui] Modul"          Modul NICHT aktiv (F02: Aktivieren/Deaktivieren durch den Test)
#   mc-ui-xss        "[mc-ui] Angriff"        Modul aktiv; Bearbeiter, Gruppe und Zielversion mit Skriptende im Namen (Q01, Q05):
#                    Nutzer mc_ui_xss (Vorname = Angriffstext, 30 Zeichen), Gruppe mit Skriptende im Gruppennamen,
#                    Version mit Angriffstext als Namen; Tickets X1 (Nutzer, Version), X2 (Gruppe), X3 (Tracker mit Angriffstext, Nutzer)
#                    (Q19) Projektname mit Link, Fettschrift, "&" und Rueckstrich; der Statusname wird im Test umbenannt
#   mc-ui-privat     "[mc-ui] Privat"       Modul aktiv; Sichtbarkeit (Q06, Q14): Hauptprojekt mit einem oeffentlichen Ticket PR1 (T+1)
#                    und einem privaten PR2 (T+2); Unterprojekt mc-ui-privat-sub mit PS1 (T+3), PS2 (ohne Faelligkeit)
#                    und privatem PS3 (T+4).
#                    manager sieht alle 5, entwickler (Rolle "[mc-ui] Tasks ohne Private", nur nicht private Tickets) 3 (PR1, PS1, PS2).
#   T = heute
#   mc-ui:     M1 Typ1 offen T-5 4.0h Anna vA | M2 Typ2 offen T+3 6.0h Anna vA | M3 Typ1 geschlossen T-10 2.0h Berta
#              M4 Typ2 "In Bearbeitung"(zweiter offener Status) ohne Faelligkeit, nicht zugewiesen
#              M5 Typ1 geschlossen T+7 1.0h Berta | M6 Typ2 offen T+6 5.0h Anna, Unterticket von M2
#   mc-ui-sub: S1 Typ1 offen T-2 3.0h Berta vB | S2 Typ1 geschlossen ohne Faelligkeit, nicht zugewiesen
#   => 8 Tickets, 5 offen, 3 geschlossen, 2 ueberfaellig (M1, S1), 5 mit und 3 ohne Faelligkeit
#   Zeitbuchungen (Stunden, Tag, Ticket): 2.0 T-8 M1 | 3.0 T-6 M3 | 1.5 T-4 S1 | 1.0 T-2 Projekt mc-ui | 2.5 T-1 M2 | 0.5 T M5
# Mitglieder: manager mit Rolle "[mc-ui] voll" (alle drei Rechte, Tickets und Zeitbuchungen ansehen, Projekt bearbeiten) in allen
#   mc-ui-Projekten;
#   entwickler mit "[mc-ui] nur Tasks" (nur das Tasks-Recht) in mc-ui; reporter und ohnerechte sind in keinem Projekt Mitglied.
#   Bearbeiter der Tickets: die erfundenen Konten "Anna Alpha" (mc_ui_anna) und "Berta Beta" (mc_ui_berta),
#   mit Zufallskennwort (niemand meldet sich damit an).

require 'securerandom'

ActionMailer::Base.perform_deliveries = false
admin = User.find_by!(login: 'admin')
User.current = admin

# Die Browser-Tests (F27) stellen die Sprache eines Kontos kurz um und danach zurueck. Bricht ein Lauf dazwischen ab,
# bliebe das Konto in der falschen Sprache. Deshalb steht die Sprache der Testkonten nach dem Seed immer auf Englisch.
User.where(login: %w[admin manager entwickler reporter ohnerechte]).where.not(language: 'en').update_all(language: 'en')

# Gruppen als Bearbeiter (Q01: Gruppenname als Beschriftung der Personal-Seite)
Setting.issue_group_assignment = '1'

# Der Q19-Test benennt den Status "Neu" vorübergehend um (Angriffstext, 30 Zeichen); nach einem abgebrochenen Lauf zurückstellen
IssueStatus.where(name: '</script><svg onload=alert(5)>').update_all(name: 'Neu')

trackers = Tracker.sorted.to_a
raise 'Es werden mindestens zwei Tracker erwartet' if trackers.size < 2

tr1, tr2 = trackers
statuses = IssueStatus.sorted.to_a
st_new = statuses.find { |s| !s.is_closed? }
st_work = statuses.reject(&:is_closed?)[1]
st_closed = statuses.find(&:is_closed?)
IssuePriority.active.sorted.to_a.find(&:is_default) || IssuePriority.active.sorted.first

MC_PERMS = [:view_home_monitoring_controlling, :view_mc_time_mgmt_project, :view_mc_human_resource_mgmt_project].freeze

def mc_role(name, perms, issues_visibility: 'all')
  role = Role.find_by(name: name) || Role.new(name: name)
  role.permissions = perms
  role.issues_visibility = issues_visibility
  role.users_visibility = 'all'
  role.assignable = true
  role.save!
  role
end

full = mc_role('[mc-ui] voll', MC_PERMS + [:view_issues, :view_time_entries, :edit_project])
only_tasks = mc_role('[mc-ui] nur Tasks', [:view_home_monitoring_controlling, :view_issues])
member = mc_role('[mc-ui] Mitglied', [:view_issues])
ohne_private = mc_role('[mc-ui] Tasks ohne Private', [:view_home_monitoring_controlling, :view_issues], issues_visibility: 'default')

def mc_user(login, first, last)
  user = User.find_by(login: login)
  return user if user

  pw = SecureRandom.hex(16)
  user = User.new(login: login, firstname: first, lastname: last, mail: "#{login.tr('_', '-')}@example.test",
                  language: 'en', password: pw, password_confirmation: pw)
  user.mail_notification = 'none'
  user.save!
  user
end

anna = mc_user('mc_ui_anna', 'Anna', 'Alpha')
berta = mc_user('mc_ui_berta', 'Berta', 'Beta')

# Angriffstexte fuer die Ausgabetests (XSS-Regression, rein synthetisch): Skriptende, danach ein Element mit Ereignis.
# Der Vorname darf in Redmine hoechstens 30 Zeichen haben; der erste Text hat genau 30.
XSS_USER = '</script><svg onload=alert(1)>'
XSS_GROUP = '</script><img src=x onerror=alert(2)>'
XSS_VERSION = '</script><svg onload=alert(3)>'
XSS_TRACKER = '</script><svg onload=alert(6)>'
XSS_PROJEKT = '[mc-ui] <a href="javascript:alert(4)">x</a> <b>fett</b> & Test\\'
raise 'Angriffstext fuer den Vornamen hat nicht 30 Zeichen' unless XSS_USER.length == 30

xss_user = mc_user('mc_ui_xss', XSS_USER, 'Angriff')
xss_group = Group.find_by(lastname: XSS_GROUP) || Group.create!(lastname: XSS_GROUP)
# Tracker mit Angriffstext: erscheint nur dort, wo Tickets mit ihm existieren (mc-ui-xss), die Zahlen der anderen Projekte bleiben
xss_tracker = Tracker.find_by(name: XSS_TRACKER) || Tracker.create!(name: XSS_TRACKER, default_status: st_new)

def mc_project(name, identifier, modules:, trackers:, parent: nil)
  project = Project.find_by(identifier: identifier)
  unless project
    project = Project.new(name: name, identifier: identifier, is_public: false)
    project.trackers = trackers
    project.enabled_module_names = modules
    project.parent = parent if parent
    project.save!
  end
  project
end

base_modules = %w[issue_tracking time_tracking]
mc_modules = base_modules + %w[monitoring_controlling_project]
main = mc_project('[mc-ui] Hauptprojekt', 'mc-ui', modules: mc_modules, trackers: [tr1, tr2])
sub = mc_project('[mc-ui] Unterprojekt', 'mc-ui-sub', modules: mc_modules, parent: main, trackers: [tr1, tr2])
leer = mc_project('[mc-ui] Leer', 'mc-ui-leer', modules: mc_modules, trackers: [tr1, tr2])
undat = mc_project('[mc-ui] Undatiert', 'mc-ui-undatiert', modules: mc_modules, trackers: [tr1, tr2])
eltern = mc_project('[mc-ui] Eltern', 'mc-ui-eltern', modules: mc_modules, trackers: [tr1, tr2])
kind = mc_project('[mc-ui] Kind', 'mc-ui-kind', modules: mc_modules, parent: eltern, trackers: [tr1, tr2])
modul = mc_project('[mc-ui] Modul', 'mc-ui-modul', modules: base_modules, trackers: [tr1, tr2])
xss = mc_project(XSS_PROJEKT, 'mc-ui-xss', modules: mc_modules, trackers: [tr1, tr2, xss_tracker])
privat = mc_project('[mc-ui] Privat', 'mc-ui-privat', modules: mc_modules, trackers: [tr1, tr2])
privat_sub = mc_project('[mc-ui] Privat Unter', 'mc-ui-privat-sub', modules: mc_modules, parent: privat, trackers: [tr1, tr2])
projects = [main, sub, leer, undat, eltern, kind, modul, xss, privat, privat_sub]
# Redmine sortiert Projekte gleicher Ebene nach Namen und verschiebt beim Anlegen die Werte lft/rgt der anderen;
# die zuvor angelegten Objekte sind danach veraltet (Version-Pruefung: "undefined method lft for nil")
projects.each(&:reload)
# bei einer schon vorhandenen Welt: Name und Tracker des Angriffsprojekts nachziehen
Project.where(id: xss.id).update_all(name: XSS_PROJEKT)
xss.trackers << xss_tracker unless xss.trackers.include?(xss_tracker)
ids = projects.map(&:id)

# Ausgangszustand von mc-ui-modul: Modul aus (ein abgebrochener Lauf von F02 soll Folgelaeufe nicht stoeren)
modul.enabled_module_names = base_modules
modul.save!

# Mitgliedschaften (idempotent)
def mc_member(user, project, role)
  m = Member.find_by(user_id: user.id, project_id: project.id)
  if m
    m.role_ids = [role.id]
    m.save!
  else
    Member.create!(user: user, project: project, roles: [role])
  end
end

manager = User.find_by!(login: 'manager')
entwickler = User.find_by!(login: 'entwickler')
projects.each { |p| mc_member(manager, p, full) }
mc_member(entwickler, main, only_tasks)
[privat, privat_sub].each { |p| mc_member(entwickler, p, ohne_private) }
[main, sub, undat, kind].each { |p| mc_member(anna, p, member) }
[main, sub, undat].each { |p| mc_member(berta, p, member) }
mc_member(xss_user, xss, member)
Member.find_by(user_id: xss_group.id, project_id: xss.id) || Member.create!(principal: xss_group, project: xss, roles: [member])

# Tickets und Zeitbuchungen neu aufbauen
TimeEntry.where(project_id: ids).delete_all
Issue.where(project_id: ids).order(id: :desc).to_a.each { |i| Issue.find_by(id: i.id)&.destroy }
Version.where(project_id: ids).where('name LIKE ?', '[mc-ui]%').find_each { |v| v.destroy if v.fixed_issues.empty? }

today = Date.today
va = Version.find_by(project_id: main.id, name: '[mc-ui] Version A') ||
     Version.create!(project: main, name: '[mc-ui] Version A', effective_date: today + 10, status: 'open')
vb = Version.find_by(project_id: sub.id, name: '[mc-ui] Version B') ||
     Version.create!(project: sub, name: '[mc-ui] Version B', effective_date: today + 20, status: 'open')
vx = Version.find_by(project_id: xss.id, name: XSS_VERSION) ||
     Version.create!(project: xss, name: XSS_VERSION, effective_date: today + 15, status: 'open')
Version.where(id: vx.id).update_all(effective_date: today + 15)
Version.where(id: va.id).update_all(effective_date: today + 10)
Version.where(id: vb.id).update_all(effective_date: today + 20)

def mc_issue(project, name, tracker, status, author:, due: nil, est: nil, assignee: nil, version: nil, parent: nil, private: false)
  today = Date.today
  issue = Issue.new(project: project, subject: "[mc-ui] #{name}", tracker: tracker, author: author,
                    priority: IssuePriority.active.sorted.to_a.find(&:is_default) || IssuePriority.active.first)
  issue.status = IssueStatus.sorted.to_a.find { |s| !s.is_closed? }
  issue.assigned_to = assignee
  issue.fixed_version = version
  issue.is_private = private
  issue.parent_issue_id = parent.id if parent
  issue.save!
  # Werte direkt setzen, damit Redmines Ableitung vom Elternticket sie nicht ueberschreibt
  Issue.where(id: issue.id).update_all(status_id: status.id, due_date: due && (today + due), start_date: nil, estimated_hours: est)
  issue.reload
end

m1 = mc_issue(main, 'M1', tr1, st_new, author: admin, due: -5, est: 4.0, assignee: anna, version: va)
m2 = mc_issue(main, 'M2', tr2, st_new, author: admin, due: 3, est: 6.0, assignee: anna, version: va)
m3 = mc_issue(main, 'M3', tr1, st_closed, author: admin, due: -10, est: 2.0, assignee: berta)
mc_issue(main, 'M4', tr2, st_work, author: admin)
m5 = mc_issue(main, 'M5', tr1, st_closed, author: admin, due: 7, est: 1.0, assignee: berta)
mc_issue(main, 'M6', tr2, st_new, author: admin, due: 6, est: 5.0, assignee: anna, parent: m2)
Issue.where(id: m2.id).update_all(due_date: today + 3, estimated_hours: 6.0, start_date: nil)
s1 = mc_issue(sub, 'S1', tr1, st_new, author: admin, due: -2, est: 3.0, assignee: berta, version: vb)
mc_issue(sub, 'S2', tr1, st_closed, author: admin)
mc_issue(undat, 'U1', tr1, st_new, author: admin)
mc_issue(kind, 'K1', tr1, st_new, author: admin, due: 4, est: 2.0, assignee: anna)
mc_issue(xss, 'X1', tr1, st_new, author: admin, due: -3, est: 2.0, assignee: xss_user, version: vx)
mc_issue(xss, 'X2', tr1, st_new, author: admin, due: 5, est: 1.0, assignee: xss_group)
mc_issue(xss, 'X3', xss_tracker, st_new, author: admin, due: 6, est: 1.0, assignee: xss_user)
mc_issue(privat, 'PR1', tr1, st_new, author: admin, due: 1)
mc_issue(privat, 'PR2', tr1, st_new, author: admin, due: 2, private: true)
mc_issue(privat_sub, 'PS1', tr1, st_new, author: admin, due: 3)
mc_issue(privat_sub, 'PS2', tr2, st_new, author: admin)
mc_issue(privat_sub, 'PS3', tr1, st_new, author: admin, due: 4, private: true)

def mc_time(project, issue, hours, days, user)
  TimeEntry.create!(project: project, issue: issue, user: user, hours: hours, spent_on: Date.today + days,
                    activity: TimeEntryActivity.active.first || TimeEntryActivity.first)
end

mc_time(main, m1, 2.0, -8, admin)
mc_time(main, m3, 3.0, -6, admin)
mc_time(sub, s1, 1.5, -4, admin)
mc_time(main, nil, 1.0, -2, admin)
mc_time(main, m2, 2.5, -1, admin)
mc_time(main, m5, 0.5, 0, admin)

puts "mc-ui: #{Issue.where(project_id: ids).count} Tickets, #{TimeEntry.where(project_id: ids).count} Zeitbuchungen, " \
     "Tracker #{tr1.name} / #{tr2.name}, Status #{st_new.name} / #{st_work&.name} / #{st_closed.name}"
