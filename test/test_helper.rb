# frozen_string_literal: true

# Lädt Redmines Test-Helfer; die Plugin-Tests laufen mit
#   bundle exec rake redmine:plugins:test NAME=redmine_monitoring_controlling RAILS_ENV=test
# (das Plugin liegt in <redmine>/plugins/redmine_monitoring_controlling/test/).
require File.expand_path("#{File.dirname(__FILE__)}/../../../test/test_helper")

# Die Plugin-Tests dürfen nie Mails verschicken: nur die Test-Zustellung
# (ActionMailer::Base.deliveries), unabhängig von der Konfiguration der Instanz.
ActionMailer::Base.delivery_method = :test
ActionMailer::Base.perform_deliveries = true

# Gemeinsame Testwelt (alles synthetisch, Adressen nur unter example.test).
# Kern-Fixtures von Redmine (Tracker 1 Bug, 2 Feature request, 3 Support request;
# Status 1 New, 2 Assigned, 3 Resolved, 4 Feedback, 5 Closed*, 6 Rejected*; * = geschlossen)
# sind vorhanden und werden mitbenutzt. "heute" = Date.today (wie im Plugin).
#
# Projektbaum (alle Modul "monitoring_controlling_project" aktiv, Tracker Bug und Feature request):
#   @main      "mc-main"      öffentlich, Mitglieder (je Recht ein Benutzer), Hauptprojekt
#   @sub       "mc-sub"       öffentlich, Unterprojekt von @main
#   @subsub    "mc-subsub"    Unterprojekt von @sub
#   @hidden    "mc-hidden"    NICHT öffentlich, keine Mitglieder ausser Berta, Unterprojekt von @main
#   @archived  "mc-archived"  archiviert, Unterprojekt von @main
#   @closed    "mc-closed"    geschlossen, Unterprojekt von @main
#   @nomod     "mc-ohnemod"   Unterprojekt von @main OHNE das Modul "monitoring_controlling_project" (C2: zählt trotzdem mit)
#
# Tickets (Typ, Status, Fälligkeit, Schätzung, Bearbeiter, Version):
#   @main:     M1 Bug New T-5 4.0 Anna vA | M2 Feature New T+3 6.0 Anna vA | M3 Bug Closed T-10 2.0 Berta
#              M4 Feature Assigned - - unzugewiesen | M5 Bug Closed T+7 1.0 Berta
#              M6 Feature New T+6 5.0 Anna, Unterticket von M2
#   @sub:      S1 Bug New T-2 3.0 Berta vB | S2 Bug Closed - - unzugewiesen
#   @hidden:   H1 Bug New T-1 8.0 Berta vC
#   @archived: AR1 Bug New - - unzugewiesen
#   @closed:   CL1 Bug New T+2 - unzugewiesen
#   @subsub:   SS1 Bug New - - unzugewiesen
#   @nomod:    NM1 Bug New T-4 7.0 unzugewiesen
#   => 13 Tickets im Baum, davon fliessen je nach Benutzer nur die Tickets der Projekte ein, in denen er das Seitenrecht hat
#   (C2: das Modul im Unterprojekt und der Status archiviert/geschlossen spielen keine Rolle, wie im Altstand 0.1):
#   Administrator 13 (M*, S*, SS1, H1, AR1, CL1, NM1; 10 offen, 3 geschlossen, 4 überfällig M1 S1 H1 NM1, 9 mit und 4 ohne Fälligkeit);
#   die Mitglieder von mc_actor (Mitglied in @main, @sub, @subsub, @archived, @closed, @nomod, NICHT in @hidden) 12
#   (M*, S*, SS1, AR1, CL1, NM1; 9 offen, 3 geschlossen, 3 überfällig M1 S1 NM1, 8 mit und 4 ohne Fälligkeit).
#   Nicht gezählt wird, was der Benutzer nicht sehen darf (kein Mitglied, Recht fehlt, private Tickets, Zeitbuchungen ohne Recht).
#
# Sichtbarkeitsbaum (Q06, eigener Baum, damit die Zahlen oben unverändert bleiben): @vis "mc-sicht" mit Unterprojekt @vis_sub
# "mc-sicht-sub" (beide öffentlich, Modul aktiv). Mitglieder: Anna und Berta (Bearbeiter), @vis_all (Rolle "alle Tickets"),
# @vis_default (Rolle "alle nicht privaten Tickets", sieht eigene private) und @vis_own (Rolle "nur eigene Tickets", Autor/Bearbeiter);
# alle drei mit allen drei Seitenrechten. Der Administrator sieht alles.
#   @vis:     V1 Bug New T-3 2.0 Anna vV | V2 Feature Closed T+4 3.0 - | V3 Bug New T-2 4.0 Berta vV PRIVAT
#             V4 Feature New - - @vis_own (nicht privat)
#   @vis_sub: W1 Bug New T-1 1.0 Anna vV | W2 Feature Assigned - - - PRIVAT
#   => sichtbar: Administrator und @vis_all 6 | @vis_default 4 (V1 V2 V4 W1) | @vis_own 1 (V4)
# Zeitbuchungen im Sichtbarkeitsbaum: 2.0 T-3 V1 | 5.0 T-2 V3 (privat) | 1.0 T-1 W1 | 0.5 T-1 Projekt @vis ohne Ticket
# Zeitbuchungen (Stunden, Datum, Ticket): 2.0 T-8 M1 | 3.0 T-6 M3 | 1.5 T-4 S1 | 4.0 T-3 H1
#   | 1.0 T-2 Projekt @main ohne Ticket | 2.5 T-1 M2 | 0.5 T M5 | 1.0 T-7 AR1 | 2.0 T-5 NM1
#   (Summe aller 17.5; Mitglieder von mc_actor ohne H1: 13.5)
# Versionen: vA "[mc] Version A" (@main, T+10), vB "[mc] Version B" (@sub, T+20),
#   vC "[mc] Version C" (@hidden, T+30).
# Benutzer: ein Administrator (mc_admin), je Rolle ein Mitglied von @main und der Unterprojekte ausser @hidden
# (mc_actor(:all, :tasks, :time, :hr, :none), Rechte siehe ACTOR_PERMS; im privaten @hidden sind sie kein Mitglied),
# zwei Bearbeiter (Anna, Berta) und ein Nichtmitglied.
module McTestWorld
  PASSWORD = 'mcTest-12345'

  TRACKER_BUG = 1
  TRACKER_FEATURE = 2
  STATUS_NEW = 1
  STATUS_ASSIGNED = 2
  STATUS_CLOSED = 5

  # Angriffstext für die Ausgabe-Tests (XSS-Regression): beendet einen Skriptblock und startet ein Element mit Ereignis;
  # genau 30 Zeichen = grösster Vorname, den Redmine zulässt. Rein synthetisch.
  ATTACK_TEXT = '</script><svg onload=alert(1)>'

  PERM_TASKS = :view_home_monitoring_controlling
  PERM_TIME = :view_mc_time_mgmt_project
  PERM_HR = :view_mc_human_resource_mgmt_project

  # Rolle -> Rechte (jede Rolle kann Tickets ansehen; die Rollen mit Zeit-Seite sehen auch Zeitbuchungen, Q07)
  ACTOR_PERMS = {
    all:   [PERM_TASKS, PERM_TIME, PERM_HR, :view_issues, :view_time_entries],
    tasks: [PERM_TASKS, :view_issues],
    time:  [PERM_TIME, :view_issues, :view_time_entries],
    hr:    [PERM_HR, :view_issues],
    none:  [:view_issues]
  }.freeze

  # Rollen des Sichtbarkeitsbaums (Q06): Name -> Ticketsichtbarkeit der Rolle (alle drei mit allen drei Seitenrechten)
  VIS_ROLES = { all: 'all', default: 'default', own: 'own' }.freeze

  # Seite -> [Pfadanfang, Recht, Controllername]
  PAGES = {
    tasks: ['/home_monitoring_controlling_project/index', PERM_TASKS, 'home_monitoring_controlling_project'],
    time:  ['/mc_time_mgmt_project/index', PERM_TIME, 'mc_time_mgmt_project'],
    hr:    ['/mc_human_resource_project/index', PERM_HR, 'mc_human_resource_mgmt_project']
  }.freeze

  SETTING_KEYS = %w[default_issue_start_date_to_creation_date parent_issue_dates
                    parent_issue_priority parent_issue_done_ratio issue_group_assignment].freeze

  def mc_build_world
    @mc_old_settings = SETTING_KEYS.to_h { |k| [k, Setting.send(k)] }
    Setting.default_issue_start_date_to_creation_date = '0'
    Setting.parent_issue_dates = 'independent'
    Setting.parent_issue_priority = 'independent'
    Setting.parent_issue_done_ratio = 'independent'

    @today = Date.today
    @mc_actors = {}
    @mc_admin = User.generate!(login: 'mc_admin', firstname: 'MC', lastname: 'Admin', mail: 'mc-admin@example.test',
                               password: PASSWORD, password_confirmation: PASSWORD, language: 'en') { |u| u.admin = true }

    @main     = mc_project('[mc] Hauptprojekt', 'mc-main')
    @sub      = mc_project('[mc] Unterprojekt', 'mc-sub', parent: @main)
    @subsub   = mc_project('[mc] Unter-Unterprojekt', 'mc-subsub', parent: @sub)
    @hidden   = mc_project('[mc] Versteckt', 'mc-hidden', parent: @main, public: false)
    @archived = mc_project('[mc] Archiviert', 'mc-archived', parent: @main)
    @closed   = mc_project('[mc] Geschlossen', 'mc-closed', parent: @main)
    @nomod    = mc_project('[mc] Ohne Modul', 'mc-ohnemod', parent: @main, modules: %w[issue_tracking time_tracking])
    [@main, @sub, @subsub, @hidden, @archived, @closed, @nomod].each(&:reload) # Nested-Set-Werte auffrischen

    member_role = Role.generate!(name: '[mc] Mitglied', permissions: [:view_issues], assignable: true)
    @anna = User.generate!(login: 'mc_anna', firstname: 'Anna', lastname: 'Alpha', mail: 'mc-anna@example.test', language: 'en')
    @berta = User.generate!(login: 'mc_berta', firstname: 'Berta', lastname: 'Beta', mail: 'mc-berta@example.test', language: 'en')
    User.add_to_project(@anna, @main, member_role)
    [@main, @sub, @hidden].each { |p| User.add_to_project(@berta, p, member_role) }

    @va = Version.generate!(project: @main, name: '[mc] Version A', effective_date: @today + 10)
    @vb = Version.generate!(project: @sub, name: '[mc] Version B', effective_date: @today + 20)
    @vc = Version.generate!(project: @hidden, name: '[mc] Version C', effective_date: @today + 30)

    @m1 = mc_issue(@main, 'M1', TRACKER_BUG, STATUS_NEW, due: -5, est: 4.0, assignee: @anna, version: @va)
    @m2 = mc_issue(@main, 'M2', TRACKER_FEATURE, STATUS_NEW, due: 3, est: 6.0, assignee: @anna, version: @va)
    @m3 = mc_issue(@main, 'M3', TRACKER_BUG, STATUS_CLOSED, due: -10, est: 2.0, assignee: @berta)
    @m4 = mc_issue(@main, 'M4', TRACKER_FEATURE, STATUS_ASSIGNED)
    @m5 = mc_issue(@main, 'M5', TRACKER_BUG, STATUS_CLOSED, due: 7, est: 1.0, assignee: @berta)
    @m6 = mc_issue(@main, 'M6', TRACKER_FEATURE, STATUS_NEW, due: 6, est: 5.0, assignee: @anna, parent: @m2)
    @s1 = mc_issue(@sub, 'S1', TRACKER_BUG, STATUS_NEW, due: -2, est: 3.0, assignee: @berta, version: @vb)
    @s2 = mc_issue(@sub, 'S2', TRACKER_BUG, STATUS_CLOSED)
    @h1 = mc_issue(@hidden, 'H1', TRACKER_BUG, STATUS_NEW, due: -1, est: 8.0, assignee: @berta, version: @vc)
    @ar1 = mc_issue(@archived, 'AR1', TRACKER_BUG, STATUS_NEW)
    @cl1 = mc_issue(@closed, 'CL1', TRACKER_BUG, STATUS_NEW, due: 2)
    @ss1 = mc_issue(@subsub, 'SS1', TRACKER_BUG, STATUS_NEW)
    @nm1 = mc_issue(@nomod, 'NM1', TRACKER_BUG, STATUS_NEW, due: -4, est: 7.0)

    mc_time(@m1, 2.0, -8)
    mc_time(@m3, 3.0, -6)
    mc_time(@s1, 1.5, -4)
    mc_time(@h1, 4.0, -3)
    mc_time(nil, 1.0, -2, project: @main)
    mc_time(@m2, 2.5, -1)
    mc_time(@m5, 0.5, 0)
    mc_time(@ar1, 1.0, -7)
    mc_time(@nm1, 2.0, -5)

    mc_build_visibility_world(member_role)

    @archived.update_column(:status, Project::STATUS_ARCHIVED)
    @closed.update_column(:status, Project::STATUS_CLOSED)
  end

  # Sichtbarkeitsbaum (Q06), siehe Kopfkommentar
  def mc_build_visibility_world(member_role)
    @vis     = mc_project('[mc] Sicht', 'mc-sicht')
    @vis_sub = mc_project('[mc] Sicht Unter', 'mc-sicht-sub', parent: @vis)
    [@vis, @vis_sub].each(&:reload)
    [@anna, @berta].each { |u| [@vis, @vis_sub].each { |p| User.add_to_project(u, p, member_role) } }

    @vis_users = VIS_ROLES.to_h do |name, visibility|
      role = Role.generate!(name: "[mc] Sicht #{name}", permissions: ACTOR_PERMS.fetch(:all), issues_visibility: visibility,
                            users_visibility: 'all', assignable: true)
      user = User.generate!(login: "mc_vis_#{name}", firstname: 'MC', lastname: "Sicht#{name.to_s.capitalize}",
                            mail: "mc-vis-#{name}@example.test", password: PASSWORD, password_confirmation: PASSWORD,
                            language: 'en')
      [@vis, @vis_sub].each { |p| User.add_to_project(user, p, role) }
      [name, user]
    end
    @vis_all = @vis_users[:all]
    @vis_default = @vis_users[:default]
    @vis_own = @vis_users[:own]
    @vis_version = Version.generate!(project: @vis, name: '[mc] Version V', effective_date: @today + 10, sharing: 'descendants')

    @v1 = mc_issue(@vis, 'V1', TRACKER_BUG, STATUS_NEW, due: -3, est: 2.0, assignee: @anna, version: @vis_version)
    @v2 = mc_issue(@vis, 'V2', TRACKER_FEATURE, STATUS_CLOSED, due: 4, est: 3.0)
    @v3 = mc_issue(@vis, 'V3', TRACKER_BUG, STATUS_NEW, due: -2, est: 4.0, assignee: @berta, version: @vis_version, private: true)
    @v4 = mc_issue(@vis, 'V4', TRACKER_FEATURE, STATUS_NEW, assignee: @vis_own)
    @w1 = mc_issue(@vis_sub, 'W1', TRACKER_BUG, STATUS_NEW, due: -1, est: 1.0, assignee: @anna, version: @vis_version)
    @w2 = mc_issue(@vis_sub, 'W2', TRACKER_FEATURE, STATUS_ASSIGNED, private: true)
    mc_time(@v1, 2.0, -3)
    mc_time(@v3, 5.0, -2)
    mc_time(@w1, 1.0, -1)
    mc_time(nil, 0.5, -1, project: @vis)
  end

  def mc_restore_settings
    @mc_old_settings&.each { |k, v| Setting.send("#{k}=", v) }
  end

  def mc_project(name, identifier, parent: nil, public: true, modules: %w[issue_tracking time_tracking monitoring_controlling_project],
                 trackers: [TRACKER_BUG, TRACKER_FEATURE])
    project = Project.generate!(name: name, identifier: identifier, is_public: public) do |p|
      p.trackers = Tracker.where(id: trackers).to_a
      p.enabled_module_names = modules
      p.parent = parent if parent
    end
    parent&.reload
    project
  end

  # due: Tage relativ zu heute (nil = ohne Fälligkeit); Status wird nach dem Anlegen direkt gesetzt
  def mc_issue(project, name, tracker, status, due: nil, est: nil, assignee: nil, version: nil, parent: nil, private: false)
    issue = Issue.generate!(project: project, subject: "[mc] #{name}", tracker_id: tracker, status_id: STATUS_NEW,
                            author: @mc_admin, due_date: due && (@today + due), estimated_hours: est,
                            assigned_to: assignee, fixed_version: version, parent_issue_id: parent&.id,
                            is_private: private)
    issue.update_column(:status_id, status) unless status == STATUS_NEW
    issue.reload
  end

  def mc_time(issue, hours, days, project: nil)
    TimeEntry.generate!(project: project || issue.project, issue: issue, user: @mc_admin, hours: hours,
                        spent_on: @today + days)
  end

  # Unterprojekte, in denen ein mc_actor Mitglied ist (nicht @hidden; archiviert, geschlossen und ohne Modul zählen mit)
  def mc_actor_projects
    [@main, @sub, @subsub, @archived, @closed, @nomod]
  end

  # Mitglied von @main und der Unterprojekte (ausser @hidden) mit genau den Rechten der Rolle (siehe ACTOR_PERMS)
  def mc_actor(name)
    @mc_actors[name] ||= begin
      role = Role.generate!(name: "[mc] #{name}", permissions: ACTOR_PERMS.fetch(name), issues_visibility: 'all',
                            users_visibility: 'all')
      user = User.generate!(login: "mc_#{name}", firstname: 'MC', lastname: name.to_s.capitalize,
                            mail: "mc-#{name}@example.test", password: PASSWORD, password_confirmation: PASSWORD,
                            language: 'en')
      mc_actor_projects.each { |project| User.add_to_project(user, project, role) }
      user.define_singleton_method(:mc_role) { role }
      user
    end
  end

  # Benutzer mit allen Rechten (Rolle wie mc_actor(:all)) in jedem Projekt des Baums, auch im privaten @hidden: sieht wie der
  # Administrator alles, daher gelten für ihn die Zahlen des Altstands (C2)
  def mc_voll
    @mc_voll ||= begin
      role = Role.generate!(name: '[mc] voll', permissions: ACTOR_PERMS.fetch(:all), issues_visibility: 'all', users_visibility: 'all')
      user = User.generate!(login: 'mc_voll', firstname: 'MC', lastname: 'Voll', mail: 'mc-voll@example.test',
                            password: PASSWORD, password_confirmation: PASSWORD, language: 'en')
      (mc_actor_projects + [@hidden]).each { |project| User.add_to_project(user, project, role) }
      user
    end
  end

  # Angemeldeter Benutzer ohne Mitgliedschaft
  def mc_outsider
    @mc_outsider ||= User.generate!(login: 'mc_outsider', firstname: 'MC', lastname: 'Outsider',
                                    mail: 'mc-outsider@example.test', password: PASSWORD,
                                    password_confirmation: PASSWORD, language: 'en')
  end

  # Pfad einer Plugin-Seite (:tasks, :time, :hr) für ein Projekt (Kennung oder Projekt)
  def mc_path(page, project = @main)
    ident = project.respond_to?(:identifier) ? project.identifier : project
    "#{PAGES.fetch(page).first}/#{ident}"
  end

  # Zahlen der Datenreihe 'name' (alle Fundstellen im Text, je Fundstelle ein Array)
  def mc_series(name, body = response.body)
    re = /name:\s*['"]#{Regexp.escape(name)}['"],\s*(?:marker:\s*\{[^}]*\},\s*)?data:\s*\[([^\]]*)\]/m
    body.scan(re).map { |(data)| data.scan(/-?\d+(?:\.\d+)?/).map(&:to_f) }
  end

  # Text ohne jeden Leerraum (für Vergleiche über Zeilenumbrüche hinweg)
  def mc_squash(body = response.body)
    body.gsub(/\s+/, '')
  end

  def mc_en(key, **)
    ::I18n.t(key, locale: :en, **)
  end

  def mc_de(key, **)
    ::I18n.t(key, locale: :de, **)
  end

  # Ein Text so, wie ERB ihn in HTML ausgibt
  def mc_html(text)
    CGI.escapeHTML(text)
  end
end

class McIntegrationTest < Redmine::IntegrationTest
  include McTestWorld

  setup do
    mc_build_world
    ActionMailer::Base.deliveries.clear
  end

  teardown do
    mc_restore_settings
  end

  # Meldet an (eine vorhandene Sitzung wird vorher verworfen)
  def mc_login(user, password = McTestWorld::PASSWORD)
    reset!
    log_user(user.login, password)
  end

  def mc_login_admin
    mc_login(@mc_admin)
  end

  # Seite abrufen (angemeldet als user; ohne user: anonym)
  def mc_get(page, project = @main, user: nil)
    if user
      mc_login(user)
    else
      reset!
    end
    get mc_path(page, project)
  end

  # Instanzvariable des Controllers der letzten Anfrage (assigns gibt es in Redmine 6 nicht mehr)
  def mc_assign(name)
    @controller.instance_variable_get("@#{name}")
  end

  # Sprache eines Benutzers setzen (Redmine nimmt sie bei der Anmeldung aus dem Konto)
  def mc_language(user, lang)
    user.update_column(:language, lang)
    user
  end
end

class McUnitTest < ActiveSupport::TestCase
  include McTestWorld

  setup do
    mc_build_world
  end

  teardown do
    mc_restore_settings
  end
end
