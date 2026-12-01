# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Q06: Alle Zahlen, Diagrammdaten und Listen der drei Seiten und des Fortschrittsbalkens folgen Redmines Ticketsichtbarkeit
# (private Tickets, Rolle "alle nicht privaten Tickets", Rolle "nur eigene Tickets"). Testwelt: Sichtbarkeitsbaum @vis/@vis_sub
# (siehe Kopf von test_helper.rb):
#   Administrator und @vis_all sehen V1 V2 V3 V4 W1 W2 (6, davon 3 überfällig V1 V3 W1)
#   @vis_default sieht V1 V2 V4 W1 (4, überfällig V1 W1); V3 und W2 sind privat
#   @vis_own sieht nur V4 (1; Bearbeiter), nichts davon überfällig
class McVisibilityTest < McIntegrationTest
  def get_page(page, user, project = @vis)
    mc_get(page, project, user: user)
    assert_response :success
  end

  # Achsentexte eines Diagramms der Zeit-Seite (nach der Liste folgt "labels") bzw. der Personal-Seite (personal: true)
  def categories_of(container, personal: false)
    tail = personal ? '' : '\\s*,\\s*labels'
    list = response.body[/renderTo: '#{container}'.*?categories:\s*(\[.*?\])#{tail}/m, 1]
    assert list, "Achse von #{container} nicht gefunden"
    JSON.parse(list)
  end

  def day(offset)
    (@today + offset).strftime('%Y/%m/%d')
  end

  # Fortschrittsbalken (letzte Fundstelle der Reihen): [offen, geschlossen]
  def progress
    [mc_series('To be delivered').last.first, mc_series('Delivered').last.first]
  end

  # Aufgaben-Seite ---------------------------------------------------------------

  def test_F08_F09_F10_F11_F12_F13_F14_F06_administrator_und_manager_sehen_alle_tickets
    [@mc_admin, @vis_all].each do |user|
      get_page(:tasks, user)
      assert_equal 6, mc_assign(:totalIssues), user.login
      assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 6 task(s), 3 overdue(s)'
      assert_equal [@v1, @v2, @v3, @v4, @w1, @w2].map(&:id), mc_assign(:all_project_issues).map(&:id)
      assert_equal({ 'New' => 4, 'Assigned' => 1, 'Resolved' => 0, 'Feedback' => 0, 'Closed' => 1, 'Rejected' => 0 },
                   mc_assign(:statuses).to_h { |s| [s.name, s.totalissues.to_i] })
      assert_in_delta 100.0, mc_assign(:statuses).sum { |s| s.percent.to_f }, 0.01
      assert_equal([['Bug', 3, 0, 3], ['Feature request', 3, 1, 2]],
                   mc_assign(:issuesbycategory).map { |c| [c.name, c.totalbycategory, c.totaldone, c.totalundone] })
      assert_equal([[1, 4], [2, 2]], mc_assign(:managementissues).map { |m| [m.id, m.totalissues] })
      assert_equal([[1, 0], [2, 3], [3, 0]], mc_assign(:overdueissueschart).map { |o| [o.id, o.totalissuedelayed] })
      assert_equal [@v1, @v3, @w1].map(&:id), mc_assign(:overdueissues).map(&:id)
      assert_equal [@v4, @w2].map(&:id), mc_assign(:unmanagementissues).map(&:id)
      assert_select 'div#hiddenModalContentOverdue a', 3
      assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] V3/
      assert_select 'div#hiddenModalContentUnmanageable a', 2
      assert_select 'div#hiddenModalContentUnmanageable a', text: /\[mc\] W2/
      assert_equal [5.0, 1.0], progress
    end
  end

  def test_F08_F09_F10_F11_F12_F13_F14_F06_nicht_private_tickets_fuer_rolle_ohne_private
    get_page(:tasks, @vis_default)
    assert_equal 4, mc_assign(:totalIssues)
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 4 task(s), 2 overdue(s)'
    assert_equal [@v1, @v2, @v4, @w1].map(&:id), mc_assign(:all_project_issues).map(&:id)
    assert_equal({ 'New' => 3, 'Assigned' => 0, 'Resolved' => 0, 'Feedback' => 0, 'Closed' => 1, 'Rejected' => 0 },
                 mc_assign(:statuses).to_h { |s| [s.name, s.totalissues.to_i] })
    assert_in_delta 100.0, mc_assign(:statuses).sum { |s| s.percent.to_f }, 0.01
    assert_equal([['Bug', 2, 0, 2], ['Feature request', 2, 1, 1]],
                 mc_assign(:issuesbycategory).map { |c| [c.name, c.totalbycategory, c.totaldone, c.totalundone] })
    assert_equal([[1, 3], [2, 1]], mc_assign(:managementissues).map { |m| [m.id, m.totalissues] })
    assert_equal([[1, 0], [2, 2], [3, 0]], mc_assign(:overdueissueschart).map { |o| [o.id, o.totalissuedelayed] })
    assert_equal [@v1, @w1].map(&:id), mc_assign(:overdueissues).map(&:id)
    assert_equal [@v4.id], mc_assign(:unmanagementissues).map(&:id)
    assert_select 'div#hiddenModalContentOverdue a', 2
    assert_select 'div#hiddenModalContentUnmanageable a', 1
    assert_equal [3.0, 1.0], progress
    # die privaten Tickets kommen nirgends im HTML vor (Listen, Tooltips, Diagrammdaten)
    assert_not_includes response.body, '[mc] V3'
    assert_not_includes response.body, '[mc] W2'
  end

  def test_F08_F09_F10_F11_F12_F13_F14_F06_nur_eigene_tickets
    get_page(:tasks, @vis_own)
    assert_equal 1, mc_assign(:totalIssues)
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 1 task(s), 0 overdue(s)'
    assert_equal [@v4.id], mc_assign(:all_project_issues).map(&:id)
    assert_equal 1, mc_assign(:statuses).find { |s| s.name == 'New' }.totalissues.to_i
    assert_equal([['Feature request', 1, 0, 1]],
                 mc_assign(:issuesbycategory).map { |c| [c.name, c.totalbycategory, c.totaldone, c.totalundone] })
    assert_equal([[1, 0], [2, 1]], mc_assign(:managementissues).map { |m| [m.id, m.totalissues] })
    assert_equal([[1, 0], [2, 0], [3, 0]], mc_assign(:overdueissueschart).map { |o| [o.id, o.totalissuedelayed] })
    assert_equal [], mc_assign(:overdueissues)
    assert_equal [@v4.id], mc_assign(:unmanagementissues).map(&:id)
    assert_equal [1.0, 0.0], progress
    %w[V1 V2 V3 W1 W2].each { |name| assert_not_includes response.body, "[mc] #{name}" }
  end

  def test_F13_F14_tooltip_nenner_zaehlen_nur_sichtbare_tickets_des_ganzen_baums
    # Q06 (löst Q14): Nenner der "Manageable Tasks" = sichtbare Tickets im Teilbaum (nicht @project.issues.count, das auch private
    # Tickets des Hauptprojekts und nicht die des Unterprojekts zählte); Nenner der "Overdue Tasks" = sichtbare Manageable-Tickets
    {
      @mc_admin    => [6, 4], # V1 V2 V3 V4 + W1 W2: 6 Tickets, 4 mit Fälligkeit (V1 V2 V3 W1)
      @vis_all     => [6, 4],
      @vis_default => [4, 3], # ohne die privaten V3 und W2
      @vis_own     => [1, 0]
    }.each do |user, (total, manageable)|
      get_page(:tasks, user)
      assert_includes mc_squash, mc_squash("Highcharts.numberFormat(this.y,0)+ ' task(s) of '+#{total};"), user.login
      assert_includes mc_squash, mc_squash("Highcharts.numberFormat(this.y,0)+ ' task(s) of '+#{manageable}+' Manageable(s)';"), user.login
    end
  end

  def test_F15_F21_projekt_in_dem_der_benutzer_kein_ticket_sieht_zeigt_den_hinweis
    # nur eigene Tickets: in @vis_sub ist kein Ticket sichtbar (W1 und W2 gehören anderen)
    get_page(:tasks, @vis_own, @vis_sub)
    assert_equal 0, mc_assign(:totalIssues)
    assert_nil mc_assign(:statuses)
    assert_select '#errorExplanation', text: 'No issues were found.'
    assert_select 'div#container', 0
    assert_equal [0.0, 0.0], progress
    get_page(:hr, @vis_own, @vis_sub)
    assert_select '#errorExplanation', text: 'No issues were found.'
  end

  def test_F08_privates_ticket_mit_dem_benutzer_als_bearbeiter_ist_sichtbar
    # Rolle "alle nicht privaten Tickets": eigene private Tickets (Bearbeiter) sieht der Benutzer trotzdem
    mc_issue(@vis, 'V5', TRACKER_BUG, STATUS_NEW, due: -7, est: 1.0, assignee: @vis_default, private: true)
    get_page(:tasks, @vis_default)
    assert_equal 5, mc_assign(:totalIssues)
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 5 task(s), 3 overdue(s)'
    assert_select 'div#hiddenModalContentOverdue a', text: /\[mc\] V5/
    assert_not_includes response.body, '[mc] V3'
  end

  def test_F08_recht_aenderung_wirkt_sofort_rolle_sieht_alle_tickets
    @vis_default.memberships.each { |m| m.roles.each { |r| r.update!(issues_visibility: 'all') } }
    get_page(:tasks, @vis_default)
    assert_equal 6, mc_assign(:totalIssues)
  end

  # Zeit-Seite -------------------------------------------------------------------

  def test_F16_F17_administrator_sieht_alle_stunden
    due_days = [-3, -2, -1, 4].map { |d| day(d) }
    [@mc_admin, @vis_all].each do |user|
      get_page(:time, user)
      assert_equal 6, mc_assign(:totalIssues)
      assert_equal due_days, categories_of('containerSpentHours')
      # geplant kumuliert V1 2, V3 +4, W1 +1, V2 +3; gebucht kumuliert 2, +5 (V3), +1 +0.5, unverändert
      assert_equal [2.0, 6.0, 7.0, 10.0], mc_series('Estimated').first
      assert_equal [2.0, 7.0, 8.5, 8.5], mc_series('Executed').first
      assert_equal ["[mc] Version V <br/> #{day(10)}"], categories_of('containerSpentHoursByVersion')
      assert_equal [7.0], mc_series('Estimated').last
      assert_equal [8.0], mc_series('Executed').last
      assert_equal [5.0, 1.0], progress
    end
  end

  def test_F16_F17_private_tickets_fehlen_in_geplanten_und_gebuchten_stunden
    get_page(:time, @vis_default)
    assert_equal 4, mc_assign(:totalIssues)
    # V3 (T-2, 4.0 Std., 5.0 Std. gebucht) ist privat: Achse ohne T-2; die Buchung auf V3 zählt nicht, Buchungen ohne Ticket schon
    assert_equal [-3, -1, 4].map { |d| day(d) }, categories_of('containerSpentHours')
    assert_equal [2.0, 3.0, 6.0], mc_series('Estimated').first
    assert_equal [2.0, 3.5, 3.5], mc_series('Executed').first
    assert_equal ["[mc] Version V <br/> #{day(10)}"], categories_of('containerSpentHoursByVersion')
    assert_equal [3.0], mc_series('Estimated').last
    assert_equal [3.0], mc_series('Executed').last
    assert_equal [3.0, 1.0], progress
    assert_not_includes response.body, '[mc] V3'
  end

  def test_F16_F18_nur_eigene_tickets_ohne_faelligkeit_zeigt_hinweis
    get_page(:time, @vis_own)
    assert_equal 1, mc_assign(:totalIssues)
    assert_select '#errorExplanation', text: 'No issues with due date registered were found.'
    assert_select 'div#containerSpentHours', 0
    assert_equal [1.0, 0.0], progress
  end

  # Personal-Seite ---------------------------------------------------------------

  def hr_counts
    mc_assign(:statusesByAssigneds).group_by(&:assigned_to_id).transform_values { |rows| rows.sum { |r| r.totalassignedbystatuses.to_i } }
  end

  def test_F19_F20_administrator_sieht_alle_bearbeiter
    [@mc_admin, @vis_all].each do |user|
      get_page(:hr, user)
      assert_equal 6, mc_assign(:totalIssues)
      assert_equal %w[unassigned Anna Berta MC], categories_of('containerColumnBar', personal: true)
      assert_includes mc_squash,
                      mc_squash(%(data: [{"y":2,"user_id":0},{"y":2,"user_id":#{@anna.id}},) +
                                 %({"y":1,"user_id":#{@berta.id}},{"y":1,"user_id":#{@vis_own.id}}]))
      assert_equal({ nil => 2, @anna.id => 2, @berta.id => 1, @vis_own.id => 1 }, hr_counts)
      assert_equal [5.0, 1.0], progress
    end
  end

  def test_F19_F20_private_tickets_fehlen_je_bearbeiter_und_status
    get_page(:hr, @vis_default)
    assert_equal 4, mc_assign(:totalIssues)
    # Berta hat nur das private V3, sie fehlt ganz; unzugewiesen: V2 (W2 ist privat)
    assert_equal %w[unassigned Anna MC], categories_of('containerColumnBar', personal: true)
    assert_equal %w[unassigned Anna MC], categories_of('containerStackedBar', personal: true)
    assert_includes mc_squash, mc_squash(%(data: [{"y":1,"user_id":0},{"y":2,"user_id":#{@anna.id}},{"y":1,"user_id":#{@vis_own.id}}]))
    assert_equal({ nil => 1, @anna.id => 2, @vis_own.id => 1 }, hr_counts)
    # je Status: Assigned (nur W2, privat) hat keinen Treffer
    assigned = mc_assign(:statusesByAssigneds).select { |r| r.name == 'Assigned' }
    assert_equal(0, assigned.sum { |r| r.totalassignedbystatuses.to_i })
    assert_equal [3.0, 1.0], progress
    assert_not_includes response.body, 'Berta'
  end

  def test_F19_F20_nur_eigene_tickets
    get_page(:hr, @vis_own)
    assert_equal 1, mc_assign(:totalIssues)
    assert_equal %w[MC], categories_of('containerColumnBar', personal: true)
    assert_equal({ @vis_own.id => 1 }, hr_counts)
    assert_not_includes response.body, 'Anna'
    assert_equal [1.0, 0.0], progress
  end
end
