# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F26: Unterprojekte werden in alle Zahlen und Listen einbezogen (ohne Prüfung von Status und Sichtbarkeit).
class McSubprojectsTest < McIntegrationTest
  def test_F26_aufgabenseite_enthaelt_tickets_aller_unterprojekte
    mc_get(:tasks, user: mc_actor(:all))
    assert_response :success
    ids = mc_assign(:all_project_issues).map(&:id)
    assert_equal [@m1, @m2, @m3, @m4, @m5, @m6, @s1, @s2, @h1, @ar1, @cl1, @ss1].map(&:id).sort, ids.sort
    assert_equal [@main, @sub, @subsub, @hidden, @archived, @closed].map(&:id).sort, mc_assign(:projects_subprojects).map(&:id).sort
  end

  def test_F26_tiefes_unterprojekt_wird_rekursiv_einbezogen
    mc_get(:tasks, user: mc_actor(:all))
    assert_includes mc_assign(:all_project_issues).map(&:id), @ss1.id
  end

  def test_F26_archivierte_und_geschlossene_unterprojekte_zaehlen_mit
    mc_get(:tasks, user: mc_actor(:all))
    ids = mc_assign(:all_project_issues).map(&:id)
    # Ist-Verhalten: AR1 (archiviert) und CL1 (geschlossen) stecken in den Zahlen
    assert_includes ids, @ar1.id
    assert_includes ids, @cl1.id
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
  end

  def test_F26_nicht_oeffentliches_unterprojekt_fliesst_in_die_zahlen_des_nutzers_ohne_zugriff
    # Ist-Verhalten (Q02): der Nutzer ist in mc-hidden kein Mitglied, H1 zählt und wird aufgelistet
    mc_get(:tasks, user: mc_actor(:tasks))
    assert_includes mc_assign(:all_project_issues).map(&:id), @h1.id
    assert_select 'div.central_charts h2', text: /12 task\(s\), 3 overdue/
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] H1/
  end

  def test_F26_projekt_ausserhalb_des_baums_zaehlt_nicht
    fremd = mc_project('[mc] Fremd', 'mc-fremd')
    mc_issue(fremd, 'F1', TRACKER_BUG, STATUS_NEW, due: -3, est: 9.0)
    mc_get(:tasks, user: mc_actor(:all))
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
  end

  def test_F26_gezaehlter_nenner_ist_der_ganze_baum_auf_allen_seiten
    # Q09: vorher @totalIssues = 6 (nur mc-main, Text statt ID-Liste), jetzt 12 (ganzer Baum, wie die übrigen Zahlen)
    %i[tasks time hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_equal 12, mc_assign(:totalIssues), "Seite #{page}"
    end
  end

  def test_F26_unterprojekt_als_hauptprojekt_zaehlt_seinen_zweig
    mc_get(:tasks, @sub, user: @mc_admin)
    assert_equal [@s1, @s2, @ss1].map(&:id).sort, mc_assign(:all_project_issues).map(&:id).sort
  end

  def test_F26_zeitbuchungen_der_unterprojekte_fliessen_in_die_zeitseite
    mc_get(:time, user: mc_actor(:all))
    # S1 (mc-sub) 1.5 und H1 (mc-hidden) 4.0 stecken in der Summe 14.5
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
