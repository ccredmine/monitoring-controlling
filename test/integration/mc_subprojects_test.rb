# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F26 / C2: Unterprojekte fliessen in alle Zahlen und Listen ein, wenn der Benutzer dort das Seitenrecht hat. Ob das Modul des
# Plugins im Unterprojekt aktiv ist, spielt keine Rolle (massgeblich ist das Modul am aufgerufenen Projekt, wie im Altstand 0.1);
# archivierte Unterprojekte zählen für den, der dort Rechte hatte, geschlossene zählen mit (die Rechte sind `read`).
# Was der Benutzer nicht sehen darf (kein Mitglied, Recht fehlt, private Tickets, Zeitbuchungen), zählt nicht (gewollte Abweichung).
# Die Tests mit Administrator und Vollrechte-Benutzer geben die Zahlen des Altstands wieder und laufen gegen diesen grün.
class McSubprojectsTest < McIntegrationTest
  def test_F26_aufgabenseite_enthaelt_tickets_der_berechtigten_unterprojekte
    mc_get(:tasks, user: mc_actor(:all))
    assert_response :success
    ids = mc_assign(:all_project_issues).map(&:id)
    # ohne H1 (mc-hidden, kein Mitglied); AR1 (archiviert), CL1 (geschlossen) und NM1 (Modul nicht aktiv) zählen mit
    assert_equal [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @ss1, @ar1, @cl1, @nm1].map(&:id).sort, ids.sort
    assert_equal [@main, @sub, @subsub, @archived, @closed, @nomod].map(&:id).sort, mc_assign(:projects_subprojects).map(&:id).sort
  end

  def test_F26_administrator_bekommt_alle_tickets_des_baums
    mc_get(:tasks, user: @mc_admin)
    ids = mc_assign(:all_project_issues).map(&:id)
    assert_equal [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @ss1, @h1, @ar1, @cl1, @nm1].map(&:id).sort, ids.sort
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 13 task(s), 4 overdue(s)'
  end

  def test_F26_tiefes_unterprojekt_wird_rekursiv_einbezogen
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @ss1.id
  end

  def test_F26_archivierte_und_unterprojekte_ohne_modul_zaehlen_wie_im_altstand_mit
    # C2: der Altstand zählte alle Unterprojekte des Baums, auch archivierte und solche ohne das Modul des Plugins
    # Administrator und Benutzer mit Vollrechten in allen Unterprojekten: dieselben Zahlen wie im Altstand
    [mc_voll, @mc_admin].each do |user|
      mc_get(:tasks, user: user)
      ids = mc_assign(:all_project_issues).map(&:id)
      [@ar1, @nm1, @cl1].each { |issue| assert_includes ids, issue.id, "#{issue.subject} für #{user.login}" }
      assert_equal [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @ss1, @h1, @ar1, @cl1, @nm1].map(&:id).sort, ids.sort, user.login
      assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 13 task(s), 4 overdue(s)'
    end
  end

  def test_F26_ohne_mitgliedschaft_im_privaten_unterprojekt_fehlt_dessen_ticket
    # gewollte Abweichung vom Altstand (Q02): H1 aus dem privaten mc-hidden zählt für den Nicht-Mitglied nicht
    mc_get(:tasks, user: mc_actor(:all))
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
  end

  def test_F26_archiviertes_unterprojekt_zaehlt_nicht_ohne_rolle_dort
    # Wer im archivierten Unterprojekt keine Rolle hat (auch keine über Nichtmitglied), sieht die Tickets nicht: weniger Tickets
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @archived.id).destroy_all
    mc_get(:tasks, user: actor)
    assert_not_includes mc_assign(:all_project_issues).map(&:id), @ar1.id
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 11 task(s), 3 overdue(s)'
  end

  def test_F26_archiviertes_unterprojekt_mit_rolle_ohne_seitenrecht_zaehlt_nicht
    # Rolle im archivierten Unterprojekt ohne das Aufgaben-Recht: dort zählt nichts (wie bei einem aktiven Projekt)
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @archived.id).destroy_all
    nur_zeit = Role.generate!(name: '[mc] nur Zeit archiviert', permissions: [PERM_TIME, :view_issues, :view_time_entries],
                              issues_visibility: 'all')
    User.add_to_project(actor, @archived, nur_zeit)
    mc_get(:tasks, user: actor)
    assert_not_includes mc_assign(:all_project_issues).map(&:id), @ar1.id
    mc_get(:time, user: actor)
    assert_response :success
    assert_equal 12, mc_assign(:totalIssues) # auf der Zeit-Seite zählt das archivierte Projekt dagegen mit
  end

  def test_F26_unterprojekt_ohne_modul_zaehlt_fuer_nutzer_ohne_mitgliedschaft_nicht
    Member.where(user_id: mc_actor(:all).id, project_id: @nomod.id).destroy_all
    mc_get(:tasks, user: mc_actor(:all))
    assert_not_includes mc_assign(:all_project_issues).map(&:id), @nm1.id
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 11 task(s), 2 overdue(s)'
  end

  def test_F26_nicht_oeffentliches_unterprojekt_zaehlt_nicht_fuer_den_nutzer_ohne_zugriff
    # Q02: der Nutzer ist in mc-hidden kein Mitglied: H1 weder in den Zahlen noch als Titel im HTML
    mc_get(:tasks, user: mc_actor(:tasks))
    assert_not_includes mc_assign(:all_project_issues).map(&:id), @h1.id
    assert_select 'div.central_charts h2', text: /12 task\(s\), 3 overdue/
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] H1/, count: 0
    assert_not_includes response.body, '[mc] H1'
    assert_not_includes response.body, '[mc] Version C'
    [:time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_not_includes response.body, '[mc] Version C', "Seite #{page}"
      assert_equal 12, mc_assign(:totalIssues), "Seite #{page}"
    end
  end

  def test_F26_nicht_oeffentliches_unterprojekt_zaehlt_fuer_mitglieder_und_administrator
    actor = mc_actor(:tasks)
    User.add_to_project(actor, @hidden, actor.mc_role)
    mc_get(:tasks, user: actor)
    assert_includes mc_assign(:all_project_issues).map(&:id), @h1.id
    assert_select 'div.central_charts h2', text: /13 task\(s\), 4 overdue/
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] H1/
    mc_get(:tasks, user: @mc_admin)
    assert_select 'div.central_charts h2', text: /13 task\(s\), 4 overdue/
  end

  def test_F26_unterprojekt_ohne_das_seitenrecht_zaehlt_nicht
    # Rolle in mc-sub nur mit dem Zeit-Recht: Aufgaben-Seite ohne mc-sub, Zeit-Seite mit
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @sub.id).destroy_all
    zeit = Role.generate!(name: '[mc] nur Zeit', permissions: [PERM_TIME, :view_issues, :view_time_entries], issues_visibility: 'all')
    User.add_to_project(actor, @sub, zeit)
    mc_get(:tasks, user: actor)
    ids = mc_assign(:all_project_issues).map(&:id)
    assert_not_includes ids, @s1.id
    assert_includes ids, @ss1.id
    mc_get(:time, user: actor)
    assert_includes response.body, '[mc] Version B'
  end

  def test_F26_N1_fortschrittsbalken_ist_auf_allen_drei_seiten_gleich
    # N1: der Balken steht auf jeder Seite und gilt für den ganzen Baum; er zählt alle Projekte, in denen der Benutzer
    # irgendein Seitenrecht hat (im Altstand auf allen Seiten gleich). Vorher richtete er sich nach dem Recht der Seite.
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @sub.id).destroy_all
    zeit = Role.generate!(name: '[mc] nur Zeit', permissions: [PERM_TIME, :view_issues, :view_time_entries], issues_visibility: 'all')
    User.add_to_project(actor, @sub, zeit)
    bars = %i[tasks time hr].map do |page|
      mc_get(page, user: actor)
      assert_response :success, page.to_s
      [mc_series('To be delivered').last, mc_series('Delivered').last]
    end
    assert_equal [bars.first] * 3, bars
    assert_equal [[9.0], [3.0]], bars.first # alle 12 sichtbaren Tickets, auch die aus mc-sub (nur Zeit-Recht)
  end

  def test_F26_unterprojekt_mit_aktiviertem_modul_zaehlt_wie_ohne
    # C2: das Modul im Unterprojekt ist ohne Bedeutung, die Zahlen bleiben gleich
    @nomod.enable_module!(:monitoring_controlling_project)
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @nm1.id
    assert_select 'div.central_charts h2', text: /12 task\(s\), 3 overdue/
  end

  def test_F26_modul_am_aufgerufenen_projekt_ist_massgeblich
    # Altstand und neu: ohne das Modul im aufgerufenen Hauptprojekt gibt es keine Seite (auch nicht für den Administrator)
    @main.disable_module!(:monitoring_controlling_project)
    mc_get(:tasks, user: @mc_admin)
    assert_response :forbidden
  end

  def test_F26_projekt_ausserhalb_des_baums_zaehlt_nicht
    fremd = mc_project('[mc] Fremd', 'mc-fremd')
    mc_issue(fremd, 'F1', TRACKER_BUG, STATUS_NEW, due: -3, est: 9.0)
    [mc_voll, @mc_admin].each do |user|
      mc_get(:tasks, user: user)
      assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 13 task(s), 4 overdue(s)', count: 1
    end
    mc_get(:tasks, user: mc_actor(:all))
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
  end

  def test_F26_gezaehlter_nenner_ist_der_ganze_baum_auf_allen_seiten
    # Q09: vorher @totalIssues = 6 (nur mc-main, Text statt ID-Liste), jetzt der berechtigte Baum (C2: 12, wie im Altstand ohne H1)
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_equal 12, mc_assign(:totalIssues), "Seite #{page}"
    end
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: @mc_admin)
      assert_equal 13, mc_assign(:totalIssues), "Seite #{page} (Administrator)"
    end
  end

  def test_F26_unterprojekt_als_hauptprojekt_zaehlt_seinen_zweig
    mc_get(:tasks, @sub, user: @mc_admin)
    assert_equal [@s1, @s2, @ss1].map(&:id).sort, mc_assign(:all_project_issues).map(&:id).sort
  end

  def test_F26_zeitbuchungen_der_unterprojekte_fliessen_in_die_zeitseite
    mc_get(:time, user: mc_actor(:all))
    # S1 (mc-sub) 1.5 steckt in der Summe 13.5 (auch AR1 1.0 aus dem archivierten und NM1 2.0 aus dem Projekt ohne Modul);
    # H1 (mc-hidden) 4.0 nur für den Administrator (17.5, wie im Altstand die Summe aller Buchungen des Baums)
    assert_equal 13.5, mc_series('Executed').first.last
    [mc_voll, @mc_admin].each do |user|
      mc_get(:time, user: user)
      assert_equal 17.5, mc_series('Executed').first.last, user.login
    end
    mc_get(:time, @hidden, user: @mc_admin)
    assert_equal [4.0], mc_series('Executed').first
  end

  def test_F26_zeitbuchungen_aus_archiviertem_projekt_nur_mit_recht_dort
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @archived.id).destroy_all
    mc_get(:time, user: actor)
    assert_equal 12.5, mc_series('Executed').first.last # ohne die 1.0 aus mc-archived
  end

  def test_F26_zeitbuchungen_ohne_recht_view_time_entries_zaehlen_im_unterprojekt_nicht
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @nomod.id).destroy_all
    ohne = Role.generate!(name: '[mc] ohne Zeitrecht', permissions: [PERM_TIME, :view_issues], issues_visibility: 'all')
    User.add_to_project(actor, @nomod, ohne)
    mc_get(:time, user: actor)
    assert_equal 11.5, mc_series('Executed').first.last # ohne die 2.0 aus mc-ohnemod
    assert_equal 11, mc_assign(:totalIssues) # die Zeit-Seite zählt nur Projekte mit dem Recht view_time_entries
  end

  def test_F26_bearbeiter_der_unterprojekte_erscheinen_auf_der_personalseite
    mc_get(:hr, @sub, user: @mc_admin)
    assert_includes response.body, '"Berta"'
    assert_not_includes response.body, '"Anna"'
  end

  def test_F26_unterprojekt_ohne_eigene_tickets_im_oberprojekt_zeigt_diagramme_und_fortschrittsbalken
    # Q09: vorher nur Fortschrittsbalken und "No issues were found."; jetzt auch die Diagramme
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    kind = mc_project('[mc] Kind', 'mc-kind', parent: eltern)
    mc_issue(kind, 'K1', TRACKER_BUG, STATUS_CLOSED)
    mc_get(:tasks, eltern, user: @mc_admin)
    assert_select '#errorExplanation', 0
    assert_select 'div#container', 1
    assert_equal 1, mc_assign(:totalIssues)
    assert_equal [0.0], mc_series('To be delivered').last
    assert_equal [1.0], mc_series('Delivered').last
  end

  def test_F26_unterprojekt_ohne_modul_und_ohne_tickets_modul_im_hauptprojekt_genuegt
    # Hauptprojekt mit Modul, Kind ohne Modul: die Tickets des Kinds zählen für den Administrator mit
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    kind = mc_project('[mc] Kind', 'mc-kind', parent: eltern, modules: %w[issue_tracking time_tracking])
    mc_issue(kind, 'K1', TRACKER_BUG, STATUS_NEW, due: -1, est: 2.0)
    mc_time(Issue.find_by!(subject: '[mc] K1'), 1.5, -1)
    mc_get(:tasks, eltern, user: @mc_admin)
    assert_equal 1, mc_assign(:totalIssues)
    mc_get(:time, eltern, user: @mc_admin)
    assert_equal [1.5], mc_series('Executed').first
  end

  def test_F26_alle_drei_seiten_geben_fuer_administrator_und_vollrechte_benutzer_die_tickets_des_ganzen_baums
    alle = [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @ss1, @h1, @ar1, @cl1, @nm1].map(&:id).sort
    [@mc_admin, mc_voll].each do |user|
      mc_get(:tasks, user: user)
      assert_equal alle, mc_assign(:all_project_issues).map(&:id).sort, user.login
      assert_equal [10, 3], [mc_series('To be delivered').last.first, mc_series('Delivered').last.first].map(&:to_i), user.login
      mc_get(:time, user: user)
      assert_equal 17.5, mc_series('Executed').first.last, user.login
      mc_get(:hr, user: user)
      assert_response :success, user.login
      assert_includes response.body, '"Berta"', user.login
    end
  end

  def test_F26_geschlossenes_unterprojekt_zaehlt_mit
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @cl1.id
  end
end
