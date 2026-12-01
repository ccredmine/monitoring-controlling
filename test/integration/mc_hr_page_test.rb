# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F19 bis F21: Personal-Seite (Tickets je Bearbeiter, nach Status gestapelt).
# Browser-Anteil: Darstellung beider Diagramme,
# Klick auf Säule/Segment öffnet die Ticketliste, Scrollbalken, Tooltips.
class McHrPageTest < McIntegrationTest
  STATUS_NAMES = %w[New Assigned Resolved Feedback Closed Rejected].freeze

  def get_hr(project = @main, user: mc_actor(:all))
    mc_get(:hr, project, user: user)
    assert_response :success
  end

  def categories_of(container)
    list = response.body[/renderTo: '#{container}'.*?categories:\s*(\[[^\n]*\])/m, 1]
    assert list, "Achse von #{container} nicht gefunden"
    JSON.parse(list)
  end

  # F19 ----------------------------------------------------------------------

  def test_F19_ueberschrift_container_und_diagrammtexte
    get_hr
    assert_select 'div.central_charts h2', text: 'Human Resource Management'
    assert_select 'div#containerColumnBar.central_chart', 1
    assert_select 'div#containerStackedBar.central_chart', 1
    assert_select 'p#notice', text: ''
    assert_includes response.body, "text: 'Issues by Assignee'"
    assert_includes response.body, "text: 'Count of Issues'"
    assert_includes response.body, 'margin: [ 50, 50, 100, 80]'
    assert_includes response.body, 'rotation: -45'
  end

  def test_F19_eine_saeule_je_bearbeiter_unzugewiesene_zuerst
    get_hr
    assert_equal %w[unassigned Anna Berta], categories_of('containerColumnBar')
    # Q02/Q20: unzugewiesen: M4 S2 SS1 CL1 = 4, Anna: M1 M2 M6 = 3, Berta: M3 M5 S1 = 3 (H1, AR1, NM1 liegen in Projekten ohne Zugriff)
    expected = %(data: [{"y":4,"user_id":0},{"y":3,"user_id":#{@anna.id}},{"y":3,"user_id":#{@berta.id}}])
    assert_includes mc_squash, mc_squash(expected)
  end

  def test_F19_beschriftung_nachname_wenn_vorname_leer
    @berta.update_column(:firstname, '')
    get_hr
    assert_equal %w[unassigned Beta Anna], categories_of('containerColumnBar')
  end

  def test_F19_klick_oeffnet_ticketliste_des_bearbeiters
    get_hr
    assert_includes response.body,
                    "window.open('../../projects/mc-main/issues?set_filter=1&f%5B%5D=status_id&op%5Bstatus_id%5D=*&f%5B%5D=assigned_to_id" \
                    "&op%5Bassigned_to_id%5D=%3D&v%5Bassigned_to_id%5D%5B%5D=' + event.point.config.user_id"
  end

  def test_F19_beschriftung_in_der_nutzersprache
    mc_language(mc_actor(:all), 'de')
    get_hr
    assert_equal [mc_de(:hr_unassigned_issue_label), 'Anna', 'Berta'], categories_of('containerColumnBar')
    assert_includes response.body, "text: '#{mc_de(:hr_columnbar_title_label)}'"
  end

  def test_F19_unterprojekt_nur_eigener_zweig
    get_hr(@sub, user: @mc_admin)
    assert_equal %w[unassigned Berta], categories_of('containerColumnBar')
    assert_includes mc_squash, mc_squash(%(data: [{"y":2,"user_id":0},{"y":1,"user_id":#{@berta.id}}]))
  end

  # Q01: Bearbeitername (Vorname, bei Gruppen der Gruppenname) darf den Skriptblock nicht verlassen
  def test_F19_vorname_mit_skriptende_bleibt_text_in_beiden_diagrammen
    assert_equal 30, ATTACK_TEXT.length
    @anna.update!(firstname: ATTACK_TEXT) # der Vorname darf höchstens 30 Zeichen haben, der Angriffstext hat genau 30
    get_hr
    assert_not_includes response.body, '</script><svg'
    assert_not_includes response.body, '<svg onload'
    # die Beschriftung bleibt der Name als Text und das Skript ist weiter gültiges JSON/JavaScript
    # Q19: Highcharts bekommt "<" und ">" als &lt; und &gt; (McTools.chart_text), gezeichnet erscheint der Name unverändert
    assert_equal ['unassigned', McTools.chart_text(ATTACK_TEXT), 'Berta'], categories_of('containerColumnBar')
    assert_equal ['unassigned', McTools.chart_text(ATTACK_TEXT), 'Berta'], categories_of('containerStackedBar')
    assert_includes response.body, '\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(1)\\u0026gt;'
    # alle Skriptblöcke der Seite sind weiter geschlossen: gleich viele <script> wie </script>
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
  end

  # Highcharts macht aus <a href="..."> einen Link: der Name geht ohne Markup und ohne href="..." hinein
  def test_F19_vorname_mit_link_wird_nicht_zum_highcharts_link
    @anna.update!(firstname: '<a href="javascript:x">y')
    get_hr
    label = categories_of('containerColumnBar')[1]
    assert_equal "&lt;a href=\u200B\"javascript:x\u200B\"&gt;y", label
    assert_not_includes label, '<'
    assert_not_includes label, 'href="'
  end

  def test_F19_gruppenname_als_bearbeiter_bleibt_text
    Setting.issue_group_assignment = '1' # Gruppen als Bearbeiter zulassen (wird nach dem Test zurückgesetzt)
    role = Role.find_by!(name: '[mc] Mitglied')
    group = Group.generate!(lastname: ATTACK_TEXT)
    Member.create!(project: @main, principal: group, roles: [role])
    @main.reload # Redmine merkt sich die zuweisbaren Benutzer je Projekt
    mc_issue(@main, 'G1', TRACKER_BUG, STATUS_NEW, assignee: group)
    get_hr
    assert_not_includes response.body, '</script><svg'
    assert_includes categories_of('containerColumnBar'), McTools.chart_text(ATTACK_TEXT)
    assert_includes categories_of('containerStackedBar'), McTools.chart_text(ATTACK_TEXT)
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
  end

  # F20 ----------------------------------------------------------------------

  def test_F20_je_status_eine_reihe_und_bearbeiter_als_kategorien
    get_hr
    assert_includes response.body, "renderTo: 'containerStackedBar'"
    assert_includes response.body, "type: 'bar'"
    assert_includes response.body, "text: 'Assignee and issues by situation'"
    assert_includes response.body, "stacking: 'normal'"
    names = response.body.scan(/name:\s*"([^"]*)",\s*data:\s*\[\{"y"/).flatten
    # Die Reihenfolge der Reihen ist die der Datenbankabfrage, nicht die Status-Position; geprüft wird nur,
    # dass es je Status genau eine Reihe gibt (verglichen werden die sortierten Namen)
    assert_equal STATUS_NAMES.sort, names.sort
    assert_equal 6, names.size
    assert_equal %w[unassigned Anna Berta], categories_of('containerStackedBar')
  end

  def test_F20_reihendaten_sind_gueltiges_json_je_bearbeiter_und_status
    get_hr
    ids = [0, @anna.id, @berta.id]
    counts = {
      'New' => [2, 3, 1], 'Assigned' => [1, 0, 0], 'Resolved' => [0, 0, 0],
      'Feedback' => [0, 0, 0], 'Closed' => [1, 0, 2], 'Rejected' => [0, 0, 0]
    }
    block = response.body[%r{renderTo: 'containerStackedBar'.*?</script>}m]
    series = block.scan(/name:\s*"([^"]*)",\s*data:\s*(\[[^\]]*\])/).to_h
    assert_equal counts.keys.sort, series.keys.sort
    counts.each do |name, values|
      status = IssueStatus.find_by!(name: name)
      expected = ids.zip(values).map { |uid, n| { 'y' => n, 'user_id' => uid, 'issue_status_id' => status.id } }
      assert_equal expected, JSON.parse(series.fetch(name)), "Reihe #{name}"
    end
  end

  def test_F20_stapeldaten_sind_nicht_html_maskiert
    get_hr
    block = response.body[%r{renderTo: 'containerStackedBar'.*?</script>}m]
    assert block, 'Skript des gestapelten Balkens nicht gefunden'
    assert_not_includes block, '&quot;'
    assert_match(/data:\s*\[\{"y":\d+,"user_id":\d+,"issue_status_id":\d+\}/, block)
  end

  # Q19: der Statusname geht als JSON in die Reihe (vorher HTML-Maskierung: "R&D" erschien als "R&amp;D")
  def test_F20_statusname_mit_skriptende_und_kaufmannsund_bleibt_text
    IssueStatus.find_by!(name: 'New').update_column(:name, ATTACK_TEXT)
    IssueStatus.find_by!(name: 'Closed').update_column(:name, 'R&D')
    get_hr
    assert_not_includes response.body, '</script><svg'
    block = response.body[%r{renderTo: 'containerStackedBar'.*?</script>}m]
    assert_includes block, %(name: "\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(1)\\u0026gt;",)
    assert_includes block, 'name: "R\\u0026D",'
    assert_not_includes block, '&amp;'
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
  end

  def test_F20_klick_oeffnet_ticketliste_nach_status_und_bearbeiter
    get_hr
    assert_includes response.body,
                    "v%5Bstatus_id%5D%5B%5D=' + event.point.config.issue_status_id + '&f%5B%5D=assigned_to_id&op%5Bassigned_to_id%5D=%3D" \
                    "&v%5Bassigned_to_id%5D%5B%5D=' + event.point.config.user_id"
  end

  # F21 ----------------------------------------------------------------------

  def test_F21_projekt_ohne_tickets_hinweis_aber_skripte_trotzdem
    leer = mc_project('[mc] Leer', 'mc-leer')
    mc_get(:hr, leer, user: @mc_admin)
    assert_response :success
    assert_select '#errorExplanation', text: 'No issues were found.'
    assert_select 'nav#menu ul li a', 3
    assert_select 'span#progressbar', 1
    assert_select 'div#containerColumnBar', 0
    assert_select 'div.central_charts h2', 0
    # Ist-Verhalten: die Highcharts-Skripte werden ohne Container trotzdem ausgegeben
    assert_includes response.body, "renderTo: 'containerColumnBar'"
    assert_includes response.body, "renderTo: 'containerStackedBar'"
  end

  def test_F21_oberprojekt_ohne_eigene_tickets_zeigt_diagramme_wegen_tickets_im_unterprojekt
    # Q09: vorher Hinweis "No issues were found." (@totalIssues zählte nur das Hauptprojekt), jetzt die Diagramme
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    kind = mc_project('[mc] Kind', 'mc-kind', parent: eltern)
    User.add_to_project(@anna, kind, Role.find_by!(name: '[mc] Mitglied'))
    mc_issue(kind, 'K1', TRACKER_BUG, STATUS_NEW, assignee: @anna)
    mc_get(:hr, eltern, user: @mc_admin)
    assert_select '#errorExplanation', 0
    assert_select 'div#containerColumnBar', 1
    assert_select 'div#containerStackedBar', 1
    assert_equal 1, mc_assign(:totalIssues)
    # die Skripte kennen den Bearbeiter aus dem Unterprojekt
    assert_equal ['Anna'], categories_of('containerColumnBar')
  end

  # Q08: Bearbeiter nur, wenn Principal.visible sie liefert -------------------------

  # Öffentliches Projekt "mc-personal" mit Anna als einziger sichtbarer Person. Carla und eine Gruppe sind nur Mitglied im
  # nicht öffentlichen Projekt "mc-geheim" und werden per update_column als Bearbeiter gesetzt (wie nach einem Projektwechsel):
  #   P1 Anna (New) | P2 niemand (New) | P3 Carla (New) | P4 Carla (Closed) | P5 Gruppe (New)
  def personal_world
    @personal = mc_project('[mc] Personal', 'mc-personal')
    geheim = mc_project('[mc] Geheim', 'mc-geheim', public: false)
    role = Role.find_by!(name: '[mc] Mitglied')
    @carla = User.generate!(login: 'mc_carla', firstname: 'Carla', lastname: 'Geheim', mail: 'mc-carla@example.test', language: 'en')
    @gruppe = Group.generate!(lastname: '[mc] Geheimgruppe')
    User.add_to_project(@anna, @personal, role)
    User.add_to_project(@carla, geheim, role)
    Member.create!(project: geheim, principal: @gruppe, roles: [role])
    mc_issue(@personal, 'P1', TRACKER_BUG, STATUS_NEW, assignee: @anna)
    mc_issue(@personal, 'P2', TRACKER_BUG, STATUS_NEW)
    mc_issue(@personal, 'P3', TRACKER_BUG, STATUS_NEW).update_column(:assigned_to_id, @carla.id)
    mc_issue(@personal, 'P4', TRACKER_FEATURE, STATUS_CLOSED).update_column(:assigned_to_id, @carla.id)
    mc_issue(@personal, 'P5', TRACKER_FEATURE, STATUS_NEW).update_column(:assigned_to_id, @gruppe.id)
  end

  def role_user(login, users_visibility)
    role = Role.generate!(name: "[mc] #{login}", permissions: ACTOR_PERMS.fetch(:all), issues_visibility: 'all',
                          users_visibility: users_visibility)
    user = User.generate!(login: login, firstname: 'MC', lastname: login, mail: "#{login}@example.test",
                          password: PASSWORD, password_confirmation: PASSWORD, language: 'en')
    User.add_to_project(user, @personal, role)
    user
  end

  def user_ids
    response.body.scan(/"user_id":(\d+)/).flatten.map(&:to_i).uniq.sort
  end

  def test_F19_F20_bearbeiter_ausserhalb_der_sichtbaren_projekte_erscheinen_nicht
    personal_world
    viewer = role_user('mc_nurmitglieder', 'members_of_visible_projects')
    get_hr(@personal, user: viewer)
    # sichtbar sind: nicht zugewiesen (P2) und Anna (P1); Carla und die Gruppe nur im nicht sichtbaren Projekt
    assert_equal %w[unassigned Anna], categories_of('containerColumnBar')
    assert_equal %w[unassigned Anna], categories_of('containerStackedBar')
    assert_includes mc_squash, mc_squash(%(data: [{"y":1,"user_id":0},{"y":1,"user_id":#{@anna.id}}]))
    assert_equal [0, @anna.id].sort, user_ids
    assert_equal 2, mc_assign(:totalIssues)
    assert_equal({ nil => 1, @anna.id => 1 },
                 mc_assign(:statusesByAssigneds).group_by(&:assigned_to_id).transform_values do |r|
                   r.sum do |x|
                     x.totalassignedbystatuses.to_i
                   end
                 end)
    assert_not_includes response.body, 'Carla'
    assert_not_includes response.body, 'Geheimgruppe'
    assert_not_includes response.body, "\"user_id\":#{@carla.id}"
    assert_not_includes response.body, "\"user_id\":#{@gruppe.id}"
  end

  def test_F19_F20_administrator_und_rolle_alle_benutzer_sehen_alle_bearbeiter
    personal_world
    [@mc_admin, role_user('mc_alle', 'all')].each do |user|
      get_hr(@personal, user: user)
      cats = categories_of('containerColumnBar')
      assert_equal 'unassigned', cats.first, user.login
      assert_equal %w[Anna Carla], cats.select { |n| %w[Anna Carla].include?(n) }, user.login
      assert_equal 4, cats.size, user.login
      assert_includes cats, McTools.chart_text('[mc] Geheimgruppe')
      assert_equal 5, mc_assign(:totalIssues), user.login
      assert_equal [0, @anna.id, @carla.id, @gruppe.id].sort, user_ids
      assert_includes mc_squash, mc_squash(%({"y":2,"user_id":#{@carla.id}}))
    end
  end

  def test_F19_F20_tickets_nicht_sichtbarer_bearbeiter_zaehlen_nicht_als_unassigned
    personal_world
    viewer = role_user('mc_nurmitglieder', 'members_of_visible_projects')
    get_hr(@personal, user: viewer)
    unassigned = mc_assign(:statusesByAssigneds).select { |r| r.assigned_to_id.nil? }
    assert_equal 1, unassigned.sum { |r| r.totalassignedbystatuses.to_i }, 'nur P2 ist wirklich nicht zugewiesen'
    # Status "Closed" hat nur das Ticket von Carla (P4): keine Spalte, kein Segment
    closed = mc_assign(:statusesByAssigneds).select { |r| r.name == 'Closed' }
    assert_equal(0, closed.sum { |r| r.totalassignedbystatuses.to_i })
  end

  def test_F19_F20_nur_tickets_nicht_sichtbarer_bearbeiter_zeigt_den_hinweis
    personal_world
    nur_carla = mc_project('[mc] Nur Fremde', 'mc-nur-fremde')
    User.add_to_project(@anna, nur_carla, Role.find_by!(name: '[mc] Mitglied'))
    mc_issue(nur_carla, 'C1', TRACKER_BUG, STATUS_NEW).update_column(:assigned_to_id, @carla.id)
    viewer = role_user('mc_nurmitglieder', 'members_of_visible_projects')
    User.add_to_project(viewer, nur_carla, Role.find_by!(name: '[mc] mc_nurmitglieder'))
    get_hr(nur_carla, user: viewer)
    assert_equal 0, mc_assign(:totalIssues)
    assert_select '#errorExplanation', text: 'No issues were found.'
    assert_select 'div#containerColumnBar', 0
    assert_not_includes response.body, 'Carla'
    get_hr(nur_carla, user: @mc_admin)
    assert_equal 1, mc_assign(:totalIssues)
    assert_select '#errorExplanation', 0
    assert_includes categories_of('containerColumnBar'), 'Carla'
  end

  def test_F19_F20_gesperrter_bearbeiter_ist_nur_fuer_den_administrator_sichtbar
    # Principal.visible liefert für Nicht-Administratoren nur aktive Konten
    personal_world
    @anna.update_column(:status, User::STATUS_LOCKED)
    get_hr(@personal, user: role_user('mc_alle', 'all'))
    assert_not_includes categories_of('containerColumnBar'), 'Anna'
    get_hr(@personal, user: @mc_admin)
    assert_includes categories_of('containerColumnBar'), 'Anna'
  end
end
