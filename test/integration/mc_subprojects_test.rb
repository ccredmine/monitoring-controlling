# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F26: Unterprojekte fliessen nur in alle Zahlen und Listen ein, wenn der Benutzer dort das Seitenrecht hat und das Modul
# aktiv ist (Q02; archivierte Projekte nie, geschlossene seit Q20: die Rechte sind `read`).
class McSubprojectsTest < McIntegrationTest
  def test_F26_aufgabenseite_enthaelt_tickets_der_berechtigten_unterprojekte
    mc_get(:tasks, user: mc_actor(:all))
    assert_response :success
    ids = mc_assign(:all_project_issues).map(&:id)
    # Q02: ohne H1 (mc-hidden, kein Mitglied), AR1 (archiviert), NM1 (Modul nicht aktiv); Q20: CL1 (geschlossen) zählt mit
    assert_equal [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @ss1, @cl1].map(&:id).sort, ids.sort
    assert_equal [@main, @sub, @subsub, @closed].map(&:id).sort, mc_assign(:projects_subprojects).map(&:id).sort
  end

  def test_F26_tiefes_unterprojekt_wird_rekursiv_einbezogen
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @ss1.id
  end

  def test_F26_archivierte_und_unterprojekte_ohne_modul_zaehlen_nicht_mit_geschlossene_schon
    # Q02: vorher stand AR1 (archiviert) in den Zahlen (und alle Unterprojekte ohne Modul)
    # Q20: die Rechte sind `read`, deshalb zählt das geschlossene mc-closed (CL1) wieder mit (vorher nie)
    mc_get(:tasks, user: mc_actor(:all))
    ids = mc_assign(:all_project_issues).map(&:id)
    [@ar1, @nm1].each { |issue| assert_not_includes ids, issue.id }
    assert_includes ids, @cl1.id
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 10 task(s), 2 overdue(s)'
    # auch der Administrator bekommt die archivierten und die ohne Modul nicht
    mc_get(:tasks, user: @mc_admin)
    ids = mc_assign(:all_project_issues).map(&:id)
    [@ar1, @nm1].each { |issue| assert_not_includes ids, issue.id }
    assert_includes ids, @cl1.id
  end

  def test_F26_nicht_oeffentliches_unterprojekt_zaehlt_nicht_fuer_den_nutzer_ohne_zugriff
    # Q02: der Nutzer ist in mc-hidden kein Mitglied: H1 weder in den Zahlen noch als Titel im HTML (vorher 12 Tickets, H1 in der Liste)
    mc_get(:tasks, user: mc_actor(:tasks))
    assert_not_includes mc_assign(:all_project_issues).map(&:id), @h1.id
    assert_select 'div.central_charts h2', text: /10 task\(s\), 2 overdue/
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] H1/, count: 0
    assert_not_includes response.body, '[mc] H1'
    assert_not_includes response.body, '[mc] Version C'
    [:time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_not_includes response.body, '[mc] Version C', "Seite #{page}"
      assert_equal 10, mc_assign(:totalIssues), "Seite #{page}"
    end
  end

  def test_F26_nicht_oeffentliches_unterprojekt_zaehlt_fuer_mitglieder_und_administrator
    actor = mc_actor(:tasks)
    User.add_to_project(actor, @hidden, actor.mc_role)
    mc_get(:tasks, user: actor)
    assert_includes mc_assign(:all_project_issues).map(&:id), @h1.id
    assert_select 'div.central_charts h2', text: /11 task\(s\), 3 overdue/
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] H1/
    mc_get(:tasks, user: @mc_admin)
    assert_select 'div.central_charts h2', text: /11 task\(s\), 3 overdue/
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

  def test_F26_unterprojekt_mit_aktiviertem_modul_zaehlt
    @nomod.enable_module!(:monitoring_controlling_project)
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @nm1.id
    assert_select 'div.central_charts h2', text: /11 task\(s\), 3 overdue/
  end

  def test_F26_projekt_ausserhalb_des_baums_zaehlt_nicht
    fremd = mc_project('[mc] Fremd', 'mc-fremd')
    mc_issue(fremd, 'F1', TRACKER_BUG, STATUS_NEW, due: -3, est: 9.0)
    mc_get(:tasks, user: mc_actor(:all))
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 10 task(s), 2 overdue(s)'
  end

  def test_F26_gezaehlter_nenner_ist_der_ganze_baum_auf_allen_seiten
    # Q09: vorher @totalIssues = 6 (nur mc-main, Text statt ID-Liste), jetzt der berechtigte Baum (Q02/Q20: 10, wie die übrigen Zahlen)
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_equal 10, mc_assign(:totalIssues), "Seite #{page}"
    end
  end

  def test_F26_unterprojekt_als_hauptprojekt_zaehlt_seinen_zweig
    mc_get(:tasks, @sub, user: @mc_admin)
    assert_equal [@s1, @s2, @ss1].map(&:id).sort, mc_assign(:all_project_issues).map(&:id).sort
  end

  def test_F26_zeitbuchungen_der_unterprojekte_fliessen_in_die_zeitseite
    mc_get(:time, user: mc_actor(:all))
    # S1 (mc-sub) 1.5 steckt in der Summe 10.5; H1 (mc-hidden) 4.0 nur für den Administrator (14.5, Q02)
    assert_equal 10.5, mc_series('Executed').first.last
    mc_get(:time, user: @mc_admin)
    assert_equal 14.5, mc_series('Executed').first.last
    mc_get(:time, @hidden, user: @mc_admin)
    assert_equal [4.0], mc_series('Executed').first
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
end
