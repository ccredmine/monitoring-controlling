# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F05 bis F15: Menüleiste, Fortschrittsbalken, Kopfdateien und die Aufgaben-Seite.
# Die Diagramme selbst zeichnet Highcharts im Browser; hier werden die ausgegebenen Daten geprüft.
# Browser-Anteil: Darstellung, Hover/Unterstrich (F05), Klicks auf Säulen, Redmine-Dialog (F13, F14).
class McTasksPageTest < McIntegrationTest
  ASSETS = {
    'stylesheets' => %w[monitoringcontrolling.css],
    'javascripts' => %w[highcharts.js highstock.js exporting.js]
  }.freeze

  def get_tasks(project = @main, user: mc_actor(:all))
    mc_get(:tasks, project, user: user)
    assert_response :success
  end

  # F05 ----------------------------------------------------------------------

  def test_F05_menueleiste_drei_links_auf_allen_seiten
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_response :success
      assert_select 'nav#menu ul li a', 3
      assert_select 'nav#menu a[href=?]', '/home_monitoring_controlling_project/index/mc-main', text: 'Tasks Management'
      assert_select 'nav#menu a[href=?]', '/mc_time_mgmt_project/index/mc-main', text: 'Time Management'
      # Ist-Verhalten: der Pfad der Personal-Seite weicht vom Controllernamen ab
      assert_select 'nav#menu a[href=?]', '/mc_human_resource_project/index/mc-main', text: 'Human Resource Management'
    end
  end

  def test_F05_aktueller_link_hat_klasse_menu_selected
    { tasks: 'Tasks Management', time: 'Time Management', hr: 'Human Resource Management' }.each do |page, text|
      mc_get(page, user: mc_actor(:all))
      assert_select 'nav#menu a.menu_selected', 1
      assert_select 'nav#menu a.menu_selected', text: text
    end
  end

  def test_F05_leiste_auch_ohne_tickets_vorhanden
    leer = mc_project('[mc] Leer', 'mc-leer')
    [:tasks, :time, :hr].each do |page|
      mc_get(page, leer, user: @mc_admin)
      assert_response :success
      assert_select 'nav#menu ul li a', 3
      assert_select 'span#progressbar', 1
    end
  end

  def test_F05_stylesheet_der_leiste
    css = File.read(File.expand_path('../../assets/stylesheets/monitoringcontrolling.css', __dir__))
    assert_includes css, 'menu_selected'
    assert_includes css.downcase, '#0066ff'
    assert_includes css.downcase, '#ea0000'
  end

  # F06 ----------------------------------------------------------------------

  def test_F06_fortschrittsbalken_zaehlt_alle_tickets_des_baums
    get_tasks
    assert_select 'span#progressbar[style*=?]', 'width: 250px'
    assert_includes response.body, "renderTo: 'progressbar'"
    assert_includes response.body, 'height: 25'
    assert_includes response.body, "stacking: 'percent'"
    assert_includes response.body, "color: '#A0A0A0'"
    assert_includes response.body, "color: '#006600'"
    # C2: alle Projekte des Baums, in denen der Benutzer das Recht hat (nicht mc-hidden); archiviertes, geschlossenes und
    # Unterprojekt ohne Modul zählen wie im Altstand mit; offen: M1 M2 M4 M6 S1 SS1 AR1 CL1 NM1; geschlossen: M3 M5 S2
    assert_equal [9.0], mc_series('To be delivered').last
    assert_equal [3.0], mc_series('Delivered').last
  end

  def test_F06_fortschrittsbalken_auch_auf_zeit_und_personalseite
    [:time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_equal [9.0], mc_series('To be delivered').last, "Seite #{page}"
      assert_equal [3.0], mc_series('Delivered').last, "Seite #{page}"
    end
  end

  def test_F06_fortschrittsbalken_unterprojekt_nur_eigener_zweig
    get_tasks(@sub, user: @mc_admin)
    # sub: S1 offen, S2 zu; subsub: SS1 offen
    assert_equal [2.0], mc_series('To be delivered').last
    assert_equal [1.0], mc_series('Delivered').last
  end

  def test_F06_fortschrittsbalken_ohne_tickets_null_null
    leer = mc_project('[mc] Leer', 'mc-leer')
    mc_get(:tasks, leer, user: @mc_admin)
    assert_equal [0.0], mc_series('To be delivered').last
    assert_equal [0.0], mc_series('Delivered').last
  end

  def test_F06_tooltip_text_ist_uebersetzt
    get_tasks
    assert_includes response.body, "+ this.y + ' task(s)'"
  end

  # F07 ----------------------------------------------------------------------

  # Redmine 6 (Propshaft) liefert Plugin-Dateien als /assets/plugin_assets/<plugin>/<name>-<digest>.<endung>
  def asset_pattern(file)
    base = File.basename(file, '.*')
    ext = File.extname(file).delete('.')
    %r{/assets/plugin_assets/redmine_monitoring_controlling/#{Regexp.escape(base)}-[0-9a-f]+\.#{ext}}
  end

  def test_F07_kopfdateien_werden_geladen
    get_tasks
    head = response.body[%r{<head>.*</head>}m]
    ASSETS['stylesheets'].each do |file|
      assert_match(/href="#{asset_pattern(file).source}"/, head)
    end
    ASSETS['javascripts'].each do |file|
      assert_match(/src="#{asset_pattern(file).source}"/, head)
    end
  end

  def test_F07_kopfdateien_auf_allen_drei_seiten
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      ASSETS.each do |dir, files|
        files.each do |file|
          assert_match asset_pattern(file), response.body, "#{page}: #{dir}/#{file}"
        end
      end
    end
  end

  def test_F07_dateien_liegen_im_plugin
    ASSETS.each do |dir, files|
      files.each do |file|
        assert File.file?(File.expand_path("../../assets/#{dir}/#{file}", __dir__)), "#{dir}/#{file} fehlt"
      end
    end
  end

  def test_F07_plugin_laedt_kein_eigenes_jquery_und_keine_thickbox
    # Q03/Q16/Q23: jQuery 1.7.1, jquery-ujs und Thickbox (Skript, Stylesheet, Ladebild) sind entfallen; die Seite nutzt Redmines jQuery
    get_tasks
    head = response.body[%r{<head>.*</head>}m]
    assert_match %r{/assets/jquery-3\.\d+\.\d+-ui-[0-9.]+-[a-f0-9]+\.js}, head, 'Redmine-jQuery fehlt'
    own = head.scan(%r{plugin_assets/redmine_monitoring_controlling/[^"]+})
    %w[jquery.min rails thickbox loadingAnimation].each do |name|
      assert own.none? { |u| u.include?(name) }, "#{name} wird noch geladen: #{own.inspect}"
    end
    %w[javascripts/jquery.min.js javascripts/rails.js javascripts/thickbox.js stylesheets/thickbox.css
       images/loadingAnimation.gif].each do |file|
      assert_not File.exist?(File.expand_path("../../assets/#{file}", __dir__)), "#{file} sollte entfallen sein"
    end
    assert_not_includes response.body, 'thickbox'
    assert_not_includes response.body, 'TB_inline'
  end

  def test_F07_pluginname_der_assets_ist_fest_eingetragen
    # Q15: vorher wurde der Ordnername aus dem Dateipfad von lib/mc_tools.rb gebildet (McTools#returnPluginFolderName),
    # jetzt steht die Plugin-ID fest im Partial; die Methode gibt es nicht mehr
    assert_not_respond_to McTools.new, :returnPluginFolderName
    assert_includes File.read(File.expand_path('../../app/views/mc_menu/_contentHeader.html.erb', __dir__)),
                    ":plugin => 'redmine_monitoring_controlling'"
    get_tasks
    hrefs = css_select('link[href*="plugin_assets"], script[src*="plugin_assets"]').map { |n| n['href'] || n['src'] }
    # (Plugins der Testumgebung, z. B. redmine_contacts, binden eigene Dateien ein; hier zählen nur die des Plugins)
    own = hrefs.select { |h| h.start_with?('/assets/plugin_assets/redmine_monitoring_controlling/') }
    assert_equal 4, own.size, hrefs.inspect
    assert_empty hrefs.grep(%r{plugin_assets/(srv|usr|plugins|home|var)\b}), 'falscher Ordnername aus dem Dateipfad'
  end

  # F08 ----------------------------------------------------------------------

  def test_F08_ueberschrift_mit_anzahl_und_ueberfaelligen
    get_tasks
    # C2: 12 Tickets (nur mc-hidden zählt für dieses Mitglied nicht; archiviert, geschlossen und ohne Modul zählen wie im
    # Altstand mit), 3 offene mit Fälligkeit vor heute (M1, S1, NM1)
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
  end

  def test_F08_abschnittsueberschriften_und_leerer_hinweis
    get_tasks
    assert_select 'h2', text: 'Tasks by Category'
    assert_select 'h2', text: 'Tasks Management'
    assert_select 'p#notice', text: ''
    %w[container containerColumn categoryPie categoryStackedColumn managementissues delayedissues].each do |id|
      assert_select "div##{id}", 1
    end
  end

  def test_F08_kein_eigener_seitentitel
    get_tasks
    assert_select 'title', text: "#{@main.name} - #{Setting.app_title}"
  end

  def test_F08_zaehlung_trennt_projekt_und_baum
    get_tasks(@sub, user: @mc_admin)
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 3 task(s), 1 overdue(s)'
  end

  # F09 ----------------------------------------------------------------------

  def test_F09_kreisdiagramm_je_status_auch_mit_null
    get_tasks
    assert_includes response.body, "renderTo: 'container',"
    assert_includes response.body, %(text: "#{@main.name}")
    expected = 'data: [["New", 8], ["Assigned", 1], ["Resolved", 0], ["Feedback", 0], ["Closed", 3], ["Rejected", 0]]'
    assert_includes mc_squash, mc_squash(expected)
    assert_includes response.body, "this.point.name +'</b>: '+ Highcharts.numberFormat(this.y,0) +' task(s)'"
  end

  def test_F09_status_ohne_tickets_haben_dennoch_eine_scheibe
    mc_get(:tasks, @sub, user: @mc_admin)
    assert_includes mc_squash,
                    mc_squash('data: [["New", 2], ["Assigned", 0], ["Resolved", 0], ["Feedback", 0], ["Closed", 1], ["Rejected", 0]]')
  end

  def test_F09_prozent_nenner_ist_der_ganze_baum
    get_tasks
    # Q09: vorher @totalIssues = 6 (nur das Hauptprojekt) und Prozentspalte 133.33 für "New" (8 von 6);
    # jetzt der ganze berechtigte Baum (C2: 12 Tickets, "New" 8 = 66.67)
    # die Prozentspalte bleibt ungenutzt, die Torte rechnet im Browser
    assert_equal 12, mc_assign(:totalIssues)
    new_status = mc_assign(:statuses).find { |s| s.name == 'New' }
    assert_equal 8, new_status.totalissues.to_i
    assert_in_delta 66.67, new_status.percent.to_f, 0.01
    assert_in_delta 100.0, mc_assign(:statuses).sum { |s| s.percent.to_f }, 0.01
  end

  # F10 ----------------------------------------------------------------------

  def test_F10_saeulen_je_status_mit_anzahl
    get_tasks
    assert_includes response.body, "renderTo: 'containerColumn'"
    { 'New' => 8.0, 'Assigned' => 1.0, 'Resolved' => 0.0, 'Feedback' => 0.0, 'Closed' => 3.0, 'Rejected' => 0.0 }.each do |name, n|
      assert_equal [[n]], mc_series(name), "Status #{name}"
    end
    assert_includes mc_squash, mc_squash('categories: ["New", "Assigned", "Resolved", "Feedback", "Closed", "Rejected"]')
    assert_select 'h2', text: /Tasks by Statuses/
    assert_includes response.body, "text: 'Tasks by Statuses'"
    assert_includes response.body, "text: 'task(s) '"
  end

  def test_F10_klick_oeffnet_ticketliste_mit_statusfilter
    get_tasks
    IssueStatus.find_each do |status|
      assert_includes response.body,
                      "window.open('../../projects/mc-main/issues?set_filter=1&f%5B%5D=status_id&op%5Bstatus_id%5D=%3D" \
                      "&v%5Bstatus_id%5D%5B%5D=#{status.id}&f%5B%5D=&c%5B%5D=status"
    end
  end

  # F11 ----------------------------------------------------------------------

  def test_F11_kreis_je_tracker_nach_position
    get_tasks
    assert_includes response.body, "renderTo: 'categoryPie'"
    # Bug: M1 M3 M5 S1 S2 SS1 AR1 CL1 NM1 = 9; Feature request: M2 M4 M6 = 3 (ohne H1: kein Mitglied in mc-hidden)
    assert_includes mc_squash, mc_squash('data: [["Bug", 9], ["Feature request", 3]]')
  end

  def test_F11_nur_tracker_mit_tickets_erscheinen
    mc_get(:tasks, @subsub, user: @mc_admin)
    assert_includes mc_squash, mc_squash('data: [["Bug", 1]]')
    assert_not_includes mc_squash, mc_squash('["Feature request"')
  end

  # F12 ----------------------------------------------------------------------

  def test_F12_gestapelte_saeulen_offen_und_geschlossen_je_tracker
    get_tasks
    assert_includes response.body, "renderTo: 'categoryStackedColumn'"
    assert_includes response.body, "text: 'Tasks by Category'"
    assert_includes response.body, "stacking: 'percent'"
    assert_includes response.body, "color: '#AA4643'"
    assert_includes response.body, "color: '#4572A7'"
    assert_includes mc_squash, mc_squash('categories: ["Bug","Feature request"]')
    # Reihenfolge im Text: Aufgabenseite zuerst, Fortschrittsbalken danach
    assert_equal [[6.0, 3.0], [9.0]], mc_series('To be delivered')
    assert_equal [[3.0, 0.0], [3.0]], mc_series('Delivered')
  end

  # Q19: Projekt-, Status- und Trackername gehen als JSON in die Skripte (vorher inspect.html_safe bzw. HTML-Maskierung)
  def test_F09_F10_F11_F12_status_tracker_und_projektname_mit_skriptende_bleiben_text
    @main.update_column(:name, ATTACK_TEXT)
    IssueStatus.find_by!(name: 'New').update_column(:name, ATTACK_TEXT.sub('alert(1)', 'alert(2)'))
    Tracker.find_by!(name: 'Bug').update_column(:name, ATTACK_TEXT.sub('alert(1)', 'alert(3)'))
    get_tasks
    assert_not_includes response.body, '</script><svg'
    assert_not_includes response.body, '<svg onload'
    assert_equal response.body.scan(/<script\b/).size, response.body.scan(%r{</script>}).size
    assert_includes response.body, %(text: "\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(1)\\u0026gt;")
    assert_includes mc_squash, mc_squash('data: [["\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(2)\\u0026gt;",8]')
    assert_includes mc_squash, mc_squash('["\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(3)\\u0026gt;",9]')
    # die Reihe der Saeule heisst wie der Status
    assert_includes response.body, %(name: "\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(2)\\u0026gt;",)
    assert_includes mc_squash,
                    mc_squash('categories: ["\\u0026lt;/script\\u0026gt;\\u0026lt;svg onload=alert(3)\\u0026gt;","Feature request"]')
  end

  def test_F09_projektname_mit_hochkomma_kaufmannsund_und_rueckstrich_ist_gueltiger_text
    @main.update_column(:name, "O'Neil & Co\\")
    get_tasks
    # vorher: HTML-Maskierung ("O&#39;Neil &amp; Co") bzw. bei Rückstrich ungültiges JavaScript
    assert_includes response.body, %q(text: "O'Neil \\u0026 Co\\\\")
  end

  # F13 ----------------------------------------------------------------------

  def test_F13_manageable_kreis_und_textblock
    get_tasks
    assert_includes response.body, "renderTo: 'managementissues'"
    assert_includes response.body, "text: 'Manageable Tasks'"
    assert_includes mc_squash, mc_squash('data: [["Manageable(s)", 8], ["Unmanageable(s)", 4]]')
    assert_select 'div.mini_note b', text: 'Manageable(s): 8'
    assert_select 'div.mini_note div', text: 'Tasks with due date.'
    assert_select 'div.mini_note div', text: 'Tasks without due date.'
    assert_select 'a.mc-modal-link[title=?]', 'Unmanageable(s): 4', text: 'Unmanageable(s): 4'
  end

  def test_F13_tooltip_nenner_ist_die_zahl_der_sichtbaren_tickets_des_baums
    get_tasks
    # Q06 (löst Q14): "task(s) of <sichtbare Tickets im Teilbaum>" = 12 (C2: mit AR1, CL1 und NM1)
    # vorher die Tickets des Hauptprojekts (6, "30 task(s) of 2")
    assert_equal 12, mc_assign(:totalIssues)
    assert_includes mc_squash, mc_squash("Highcharts.numberFormat(this.y,0)+ ' task(s) of '+12;")
    assert_not_includes mc_squash, mc_squash("' task(s) of '+6;")
  end

  def test_F13_unmanageable_liste_verweist_auf_tickets
    get_tasks
    expected = [@m4, @s2, @ar1, @ss1] # sortiert nach Ticketnummer (C2: auch das Ticket aus dem archivierten Projekt)
    assert_select 'div#hiddenModalContentUnmanageable a', expected.size
    expected.each do |issue|
      assert_select 'div#hiddenModalContentUnmanageable a[href=?]', "/issues/#{issue.id}", text: "#{issue.id} - #{issue.subject}"
    end
    # F13 (Q03): Dialog von Redmine (showModal) statt Thickbox; der Inhalt steckt in einem versteckten Element mit der Ziel-ID
    assert_select 'a.mc-modal-link[href=?]', '#hiddenModalContentUnmanageable' do |links|
      assert_includes links.first['onclick'], "showModal('hiddenModalContentUnmanageable', '600px', this.dataset.modalTitle)"
    end
    assert_select 'div#hiddenModalContentUnmanageable.hidden'
  end

  def test_F13_liste_enthaelt_ticket_aus_archiviertem_projekt_fuer_den_berechtigten
    # C2: wie im Altstand zählt das archivierte Unterprojekt für den, der die Tickets vor der Archivierung sehen durfte
    get_tasks
    assert_select 'div#hiddenModalContentUnmanageable a', text: "#{@ar1.id} - [mc] AR1"
    assert_includes response.body, '[mc] AR1'
  end

  def test_F13_liste_enthaelt_kein_ticket_aus_archiviertem_projekt_ohne_mitgliedschaft
    # Wer im archivierten Unterprojekt kein Mitglied ist (und dort keine Nichtmitglieder-Rechte hat), sieht AR1 nicht
    Member.where(user_id: mc_actor(:all).id, project_id: @archived.id).destroy_all
    get_tasks
    assert_not_includes response.body, '[mc] AR1'
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 11 task(s), 3 overdue(s)'
  end

  # F14 ----------------------------------------------------------------------

  def test_F14_ueberfaellig_kreis_mit_drei_scheiben
    get_tasks
    assert_includes response.body, "renderTo: 'delayedissues'"
    assert_includes response.body, "text: 'Overdue Tasks'"
    # Ist-Verhalten (Q13): M5 (geschlossen, Fälligkeit in der Zukunft) taucht nirgends auf
    assert_includes mc_squash, mc_squash('data: [["Delivered", 1], ["Overdue", 3], ["To be delivered", 3]]')
    assert_includes mc_squash, mc_squash("' task(s) of '+8+' Manageable(s)'")
  end

  def test_F14_textzeilen_und_link_auf_ueberfaellige
    get_tasks
    assert_select 'div.mini_note b', text: 'Delivered: 1'
    assert_select 'div.mini_note b', text: 'To be delivered: 3'
    assert_select 'a.mc-modal-link[title=?]', 'Overdue(3)', text: 'Overdue: 3'
    assert_select 'a.mc-modal-link[href=?]', '#hiddenModalContentOverdue' do |links|
      assert_includes links.first['onclick'], "showModal('hiddenModalContentOverdue', '600px', this.dataset.modalTitle)"
    end
  end

  def test_F14_liste_ueberfaelliger_nach_faelligkeit_mit_tagen
    get_tasks
    assert_select 'div#hiddenModalContentOverdue a', 3
    links = css_select('div#hiddenModalContentOverdue a').map(&:text)
    assert_equal [@m1, @nm1, @s1].map { |i| "#{i.id} - #{i.subject}" }, links
    assert_equal(['5 day(s) late', '4 day(s) late', '2 day(s) late'],
                 css_select('div#hiddenModalContentOverdue span').map { |n| n.text.strip })
    assert_select 'div#hiddenModalContentOverdue a[href=?]', "/issues/#{@m1.id}"
  end

  def test_F14_liste_enthaelt_kein_ticket_aus_nicht_oeffentlichem_projekt_fuer_nutzer_ohne_zugriff
    # Q02: H1 liegt in "mc-hidden", der Nutzer ist dort kein Mitglied: weder Titel noch Zahl (vorher stand H1 in der Liste)
    get_tasks(@main, user: mc_actor(:tasks))
    assert_select 'div#hiddenModalContentOverdue a', text: "#{@h1.id} - [mc] H1", count: 0
    assert_not_includes response.body, '[mc] H1'
    assert_select 'a.mc-modal-link[title=?]', 'Overdue(3)'
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 12 task(s), 3 overdue(s)'
    get "/issues/#{@h1.id}"
    assert_response :forbidden
  end

  def test_F14_admin_sieht_das_ticket_aus_dem_nicht_oeffentlichen_projekt
    # C2: der Administrator sieht alle 13 Tickets des Baums wie im Altstand (auch archiviert, geschlossen, Unterprojekt ohne Modul)
    get_tasks(@main, user: @mc_admin)
    assert_select 'div#hiddenModalContentOverdue a', text: "#{@h1.id} - [mc] H1"
    assert_select 'div#hiddenModalContentOverdue a', text: "#{@nm1.id} - [mc] NM1"
    assert_select 'a.mc-modal-link[title=?]', 'Overdue(4)'
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 13 task(s), 4 overdue(s)'
    assert_includes response.body, '[mc] AR1' # ohne Fälligkeit: steht in der Liste der nicht planbaren Tickets
    assert_not_includes response.body, '[mc] CL1' # mit Fälligkeit in der Zukunft: steht in keiner Liste
  end

  # F15 ----------------------------------------------------------------------

  def test_F15_projekt_ohne_tickets_zeigt_hinweis_ohne_diagramme
    leer = mc_project('[mc] Leer', 'mc-leer')
    mc_get(:tasks, leer, user: @mc_admin)
    assert_response :success
    assert_select '#errorExplanation', text: 'No issues were found.'
    assert_select 'nav#menu ul li a', 3
    assert_select 'span#progressbar', 1
    assert_select 'div#container', 0
    assert_select 'div.central_charts h2', 0
    assert_not_includes response.body, "renderTo: 'container'"
    assert_nil mc_assign(:statuses)
  end

  def test_F15_oberprojekt_ohne_eigene_tickets_zeigt_diagramme_wegen_tickets_im_unterprojekt
    # Q09: vorher "No issues were found." (@totalIssues zählte nur das Hauptprojekt), jetzt die Diagramme des Baums
    eltern = mc_project('[mc] Eltern', 'mc-eltern')
    kind = mc_project('[mc] Kind', 'mc-kind', parent: eltern)
    mc_issue(kind, 'K1', TRACKER_BUG, STATUS_NEW)
    mc_get(:tasks, eltern, user: @mc_admin)
    assert_response :success
    assert_select '#errorExplanation', 0
    assert_select 'div#container', 1
    assert_select 'div.central_charts h2', text: 'Tasks by Statuses - 1 task(s), 0 overdue(s)'
    assert_equal 1, mc_assign(:totalIssues)
    assert_equal 1, mc_assign(:statuses).find { |s| s.name == 'New' }.totalissues.to_i
    assert_in_delta 100.0, mc_assign(:statuses).find { |s| s.name == 'New' }.percent.to_f, 0.01
    assert_equal [1.0], mc_series('To be delivered').last
  end

  def test_F15_statuses_nil_wenn_leer
    leer = mc_project('[mc] Leer', 'mc-leer')
    mc_get(:tasks, leer, user: @mc_admin)
    assert_equal 0, mc_assign(:totalIssues)
    assert_nil mc_assign(:statuses)
  end
end
