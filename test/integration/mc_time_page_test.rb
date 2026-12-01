# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F16 bis F18: Zeit-Seite (Soll-Ist-Stunden nach Fälligkeit und nach Zielversion).
# Browser-Anteil: Darstellung der Flächen-/Spline-Diagramme, Beschriftungsdrehung, Tooltips, Kreis-Einsatz.
class McTimePageTest < McIntegrationTest
  FORMAT = '%Y/%m/%d'

  def get_time(project = @main, user: mc_actor(:all))
    mc_get(:time, project, user: user)
    assert_response :success
  end

  def day(offset, format = FORMAT)
    (@today + offset).strftime(format)
  end

  # Texte der Kategorienachse eines Diagramms (Container-Name)
  def categories_of(container)
    list = response.body[/renderTo: '#{container}'.*?categories:\s*(\[.*?\])\s*,\s*labels/m, 1]
    assert list, "Achse von #{container} nicht gefunden"
    JSON.parse(list)
  end

  # F16 ----------------------------------------------------------------------

  def test_F16_ueberschrift_und_container
    get_time
    assert_select 'div.central_charts h2', text: 'Due hours and Spent hours'
    assert_select 'div#containerSpentHours.central_chart', 1
    assert_select 'div#containerSpentHoursByVersion.central_chart', 1
    assert_select 'p#notice', text: ''
    assert_includes response.body, "type: 'areaspline'"
    assert_includes response.body, "text: 'Time (hours)'"
    assert_includes response.body, "text: 'Due hours and Spent hours'"
    assert_includes response.body, 'rotation: 90'
    assert_includes response.body, %(text: "#{@main.name}")
  end

  def test_F16_x_achse_jedes_faelligkeitsdatum_ohne_unterticket_aufsteigend
    get_time
    # C2: M3 T-10, M1 T-5, NM1 T-4 (Projekt ohne Modul zählt mit), S1 T-2, CL1 T+2 (geschlossenes Projekt), M2 T+3, M5 T+7
    # (H1 liegt in mc-hidden ohne Zugriff); M6 (T+6) hat ein Elternticket
    assert_equal [-10, -5, -4, -2, 2, 3, 7].map { |d| day(d) }, categories_of('containerSpentHours')
  end

  def test_F16_unterticket_ist_nicht_in_der_zeitachse
    get_time
    # Ist-Verhalten (Q12): Tickets mit Elternticket werden ausgefiltert, M6 (T+6, 5 Std.) fehlt
    assert_not_includes categories_of('containerSpentHours'), day(6)
    assert_equal [2.0, 6.0, 13.0, 16.0, 16.0, 22.0, 23.0], mc_series('Estimated').first
  end

  def test_F16_reihe_geplant_kumuliert_bis_zum_datum
    get_time
    # 2 (M3), +4 (M1), +7 (NM1), +3 (S1), +0 (CL1, ohne Schätzung), +6 (M2), +1 (M5)
    assert_equal [2.0, 6.0, 13.0, 16.0, 16.0, 22.0, 23.0], mc_series('Estimated').first
  end

  def test_F16_reihe_gebucht_summe_aller_buchungen_bis_zum_datum
    get_time
    # Buchungen (ohne die 4.0 aus mc-hidden): -8: 2.0, -7: 1.0 (AR1), -6: 3.0, -5: 2.0 (NM1), -4: 1.5, -2: 1.0 (Projekt), -1: 2.5, 0: 0.5;
    # Stand an den Fälligkeitstagen -10, -5, -4 (NM1), -2, +2 (CL1), +3, +7
    assert_equal [0.0, 8.0, 9.5, 10.5, 13.5, 13.5, 13.5], mc_series('Executed').first
  end

  def test_F16_kreis_einsatz_nimmt_letzten_wert
    get_time
    assert_equal %w[23.0 13.0], response.body.scan(/name: 'Estimated',\s*y: ([\d.]+)/).flatten
    assert_equal %w[13.5 6.0], response.body.scan(/name: 'Executed',\s*y: ([\d.]+)/).flatten
    assert_includes response.body, "color: '#4572A7'"
    assert_includes response.body, "color: '#AA4643'"
  end

  def test_F16_datumsformat_folgt_der_sprache
    mc_language(mc_actor(:all), 'de')
    get_time
    format = mc_de(:default_date_format)
    assert_not_equal FORMAT, format
    assert_equal [-10, -5, -4, -2, 2, 3, 7].map { |d| day(d, format) }, categories_of('containerSpentHours')
    assert_select 'div.central_charts h2', text: mc_de(:time_mgmt_label_title)
  end

  def test_F16_unterprojekt_nur_eigener_zweig
    get_time(@sub, user: @mc_admin)
    assert_equal [day(-2)], categories_of('containerSpentHours')
    assert_equal [3.0], mc_series('Estimated').first
    assert_equal [1.5], mc_series('Executed').first
  end

  def test_F16_F17_projektname_geht_als_json_in_beide_titel
    @main.update_column(:name, 'Fish & Chips')
    get_time
    # Q19: vorher HTML-Maskierung, der Titel erschien als "Fish &amp; Chips"; jetzt JSON ("&" als \\u0026, im Browser "&")
    assert_equal 2, response.body.scan('text: "Fish \\u0026 Chips"').size
    assert_not_includes response.body, "text: 'Fish &amp; Chips'"
  end

  def test_F16_F17_projektname_mit_skriptende_bleibt_text
    @main.update_column(:name, ATTACK_TEXT)
    get_time
    assert_not_includes response.body, '</script><svg'
    assert_equal 2, response.body.scan(%(text: "\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(1)\\u0026gt;")).size
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
  end

  # F17 ----------------------------------------------------------------------

  def test_F17_x_achse_je_zielversion_nach_datum_sortiert
    get_time
    # Q02: Version C gehört zu mc-hidden (kein Zugriff)
    assert_equal ["[mc] Version A <br/> #{day(10)}", "[mc] Version B <br/> #{day(20)}"],
                 categories_of('containerSpentHoursByVersion')
    assert_includes response.body, "type: 'spline'"
    assert_includes response.body, "text: 'Versions by Hours'"
    assert_includes response.body, "symbol: 'square'"
    assert_includes response.body, "symbol: 'diamond'"
  end

  def test_F17_reihen_geplant_und_gebucht_je_version
    get_time
    # A: M1 4 + M2 6 = 10, gebucht 2.0 + 2.5 = 4.5; B: S1 3, gebucht 1.5 (Version C in mc-hidden fehlt, Q02)
    assert_equal [10.0, 3.0], mc_series('Estimated').last
    assert_equal [4.5, 1.5], mc_series('Executed').last
  end

  def test_F17_kreis_einsatz_summe_aller_versionen
    get_time
    # zweiter Kreis (Versionen): geplant 10 + 3, gebucht 4.5 + 1.5
    assert_equal '13.0', response.body.scan(/name: 'Estimated',\s*y: ([\d.]+)/).flatten.last
    assert_equal '6.0', response.body.scan(/name: 'Executed',\s*y: ([\d.]+)/).flatten.last
  end

  def test_F17_ticket_ohne_version_und_ticket_nach_versionsdatum_zaehlen_nicht
    # ein Ticket ohne Zielversion und ein Ticket mit Fälligkeit nach dem Versionsdatum (Version A: T+10) fallen heraus
    ohne = mc_issue(@main, 'OhneVersion', TRACKER_BUG, STATUS_NEW, due: -3, est: 50.0)
    spaet = mc_issue(@main, 'Spaet', TRACKER_BUG, STATUS_NEW, due: 15, est: 100.0, version: @va)
    assert_nil ohne.fixed_version_id
    assert_equal @va.id, spaet.fixed_version_id
    get_time
    assert_equal [10.0, 3.0], mc_series('Estimated').last
  end

  # Q05: der Versionsname darf den Skriptblock nicht verlassen, er bleibt als Text in der Achsenbeschriftung
  def test_F17_versionsname_mit_skriptende_bleibt_text
    @va.update_column(:name, ATTACK_TEXT)
    get_time
    assert_not_includes response.body, '</script><svg'
    assert_not_includes response.body, '<svg onload'
    assert_includes response.body, '\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(1)\\u0026gt; \\u003cbr/\\u003e'
    assert_equal ["#{McTools.chart_text(ATTACK_TEXT)} <br/> #{day(10)}", "[mc] Version B <br/> #{day(20)}"],
                 categories_of('containerSpentHoursByVersion')
    # alle Skriptblöcke der Seite sind weiter geschlossen: gleich viele <script> wie </script>
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
  end

  def test_F17_versionsname_mit_link_wird_nicht_zum_highcharts_link
    @va.update_column(:name, '<a href="javascript:x">y</a>')
    get_time
    label = categories_of('containerSpentHoursByVersion').first
    assert_equal "&lt;a href=\u200B\"javascript:x\u200B\"&gt;y&lt;/a&gt; <br/> #{day(10)}", label
    assert_not_includes label.sub(' <br/> ', ''), '<'
  end

  # Q07: Stunden nur mit dem Recht view_time_entries -----------------------------

  # Benutzer mit Rolle (Rechte frei wählbar) im Hauptprojekt und im Unterprojekt mc-sub (dort optional eine andere Rolle)
  def time_user(login, permissions, sub_permissions: permissions, visibility: 'all')
    user = User.generate!(login: login, firstname: 'MC', lastname: login, mail: "#{login}@example.test",
                          password: PASSWORD, password_confirmation: PASSWORD, language: 'en')
    role = Role.generate!(name: "[mc] #{login}", permissions: permissions, issues_visibility: 'all', time_entries_visibility: visibility)
    sub_role = Role.generate!(name: "[mc] #{login} sub", permissions: sub_permissions, issues_visibility: 'all',
                              time_entries_visibility: visibility)
    User.add_to_project(user, @main, role)
    User.add_to_project(user, @sub, sub_role)
    user
  end

  def test_F16_F17_ohne_view_time_entries_im_hauptprojekt_nur_hinweis_keine_summen
    # Q07: vorher Soll- und Ist-Stunden für jeden mit dem Zeit-Seitenrecht, jetzt Hinweis wie bei F18
    user = time_user('mc_ohnezeit', [PERM_TIME, :view_issues])
    get_time(@main, user: user)
    assert_select '#errorExplanation', text: mc_en(:time_mgmt_error_no_time_entries_permission_text), count: 1
    assert_select 'div#containerSpentHours', 0
    assert_select 'div#containerSpentHoursByVersion', 0
    assert_select 'div.central_charts h2', 0
    assert_select 'nav#menu ul li a', 3
    assert_select 'span#progressbar', 1
    assert_not_includes response.body, "renderTo: 'containerSpentHours"
    assert_empty mc_series('Estimated')
    assert_empty mc_series('Executed')
    assert_equal [], mc_assign(:issuesSpentHours)
    assert_equal [], mc_assign(:spentHoursByVersion)
    # keine Daten aus den Tickets im HTML (Versionsnamen, Datumsachse)
    assert_not_includes response.body, '[mc] Version'
    assert_not_includes response.body, day(-10)
  end

  def test_F16_F17_ohne_zeiterfassungsmodul_im_hauptprojekt_nur_hinweis
    @main.disable_module!(:time_tracking)
    get_time(@main, user: @mc_admin)
    assert_select '#errorExplanation', text: mc_en(:time_mgmt_error_no_time_entries_permission_text), count: 1
    assert_select 'div#containerSpentHours', 0
  end

  def test_F16_F17_mit_view_time_entries_summen_wie_bisher
    user = time_user('mc_mitzeit', [PERM_TIME, :view_issues, :view_time_entries])
    get_time(@main, user: user)
    assert_select '#errorExplanation', 0
    assert_equal [2.0, 6.0, 9.0, 15.0, 16.0], mc_series('Estimated').first
    assert_equal [0.0, 5.0, 7.5, 10.5, 10.5], mc_series('Executed').first
  end

  def test_F16_F17_unterprojekt_ohne_view_time_entries_geht_nicht_in_die_summen_ein
    # Hauptprojekt mit Recht, mc-sub (S1: 3.0 Std. geplant, 1.5 gebucht, Version B) ohne
    user = time_user('mc_subohnezeit', [PERM_TIME, :view_issues, :view_time_entries], sub_permissions: [PERM_TIME, :view_issues])
    get_time(@main, user: user)
    assert_equal [-10, -5, 3, 7].map { |d| day(d) }, categories_of('containerSpentHours')
    assert_equal [2.0, 6.0, 12.0, 13.0], mc_series('Estimated').first
    assert_equal [0.0, 5.0, 9.0, 9.0], mc_series('Executed').first
    assert_equal ["[mc] Version A <br/> #{day(10)}"], categories_of('containerSpentHoursByVersion')
    assert_equal [10.0], mc_series('Estimated').last
    assert_equal [4.5], mc_series('Executed').last
    assert_not_includes response.body, '[mc] Version B'
  end

  def test_F16_F17_rolle_nur_eigene_zeitbuchungen_summiert_nur_eigene
    # alle Buchungen der Testwelt stammen vom Administrator: ein Benutzer mit "nur eigene" sieht keine gebuchten Stunden,
    # die geplanten Stunden bleiben
    user = time_user('mc_eigenezeit', [PERM_TIME, :view_issues, :view_time_entries], visibility: 'own')
    get_time(@main, user: user)
    assert_equal [2.0, 6.0, 9.0, 15.0, 16.0], mc_series('Estimated').first
    assert_equal [0.0, 0.0, 0.0, 0.0, 0.0], mc_series('Executed').first
    assert_equal [0.0, 0.0], mc_series('Executed').last
    mc_time(@m1, 1.25, -7).update_column(:user_id, user.id)
    get_time(@main, user: user)
    assert_equal [0.0, 1.25, 1.25, 1.25, 1.25], mc_series('Executed').first
  end

  def test_F16_F17_administrator_sieht_alle_stunden
    get_time(@main, user: @mc_admin)
    assert_select '#errorExplanation', 0
    assert_equal 17.5, mc_series('Executed').first.last # Summe aller Buchungen des Baums, wie im Altstand
  end

  def test_F16_F17_administrator_und_vollrechte_benutzer_sehen_die_summen_des_altstands
    # Altstand: Soll und Ist über alle Unterprojekte (auch archiviert, ohne Modul, geschlossen); Vollrechte-Benutzer ohne mc-hidden
    # Administrator: zusätzlich H1 (T-1, 8.0 geplant, 4.0 gebucht am T-3)
    [@mc_admin, mc_voll].each do |user|
      get_time(@main, user: user)
      assert_equal [2.0, 6.0, 13.0, 16.0, 24.0, 24.0, 30.0, 31.0], mc_series('Estimated').first, user.login
      assert_equal [0.0, 8.0, 9.5, 14.5, 17.0, 17.5, 17.5, 17.5], mc_series('Executed').first, user.login
    end
  end

  def test_F16_F17_ohne_mitgliedschaft_im_privaten_unterprojekt_fehlen_dessen_stunden
    # gewollte Abweichung vom Altstand (Q02): H1 (8.0 geplant, 4.0 gebucht) zählt nicht
    get_time(@main, user: mc_actor(:all))
    assert_equal [2.0, 6.0, 13.0, 16.0, 16.0, 22.0, 23.0], mc_series('Estimated').first
    assert_equal [0.0, 8.0, 9.5, 10.5, 13.5, 13.5, 13.5], mc_series('Executed').first
  end

  # F18 ----------------------------------------------------------------------

  def test_F18_projekt_ohne_tickets_mit_faelligkeit
    mc_get(:time, @subsub, user: @mc_admin)
    assert_response :success
    assert_select '#errorExplanation', text: 'No issues with due date registered were found.'
    assert_select 'div#containerSpentHours', 0
    assert_select 'div.central_charts h2', 0
    assert_not_includes response.body, "renderTo: 'containerSpentHours'"
    assert_select 'nav#menu ul li a', 3
    assert_select 'span#progressbar', 1
  end

  def test_F18_projekt_ganz_ohne_tickets
    leer = mc_project('[mc] Leer', 'mc-leer')
    mc_get(:time, leer, user: @mc_admin)
    assert_response :success
    assert_select '#errorExplanation', text: 'No issues with due date registered were found.'
  end

  def test_F18_nur_unterticket_hat_faelligkeit_zeigt_hinweis
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    parent = mc_issue(eltern, 'Eltern', TRACKER_BUG, STATUS_NEW)
    mc_issue(eltern, 'Kind', TRACKER_BUG, STATUS_NEW, due: 3, est: 2.0, parent: parent)
    mc_get(:time, eltern, user: @mc_admin)
    # Ist-Verhalten (Q12): Tickets mit Elternticket zählen nicht
    assert_select '#errorExplanation', text: 'No issues with due date registered were found.'
  end

  def test_F18_prueft_nicht_die_gesamtzahl_der_tickets
    # Hauptprojekt hat Tickets (@totalIssues > 0), trotzdem Hinweis, weil keines Fälligkeit hat
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    mc_issue(eltern, 'Ohne', TRACKER_BUG, STATUS_NEW)
    mc_get(:time, eltern, user: @mc_admin)
    assert_equal 1, mc_assign(:totalIssues)
    assert_select '#errorExplanation', text: 'No issues with due date registered were found.'
  end
end
