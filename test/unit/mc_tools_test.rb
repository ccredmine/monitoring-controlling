# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Hilfsklasse McTools (lib/mc_tools.rb): Unterprojektliste je Benutzerrecht (F26, Q02), Fortschrittsbalken-Zahlen (F06),
# Pluginname fest im Partial statt Methode (F07, Q15), Projekt-ID statt Kennung (F23, Q11).
class McToolsTest < McUnitTest
  def tools
    @tools ||= McTools.new
  end

  # C2: Unterprojekte nur mit dem Seitenrecht des Benutzers; Modul im Unterprojekt und Status (aktiv, geschlossen, archiviert)
  # spielen keine Rolle; das Hauptprojekt immer
  def test_F26_return_ids_liefert_komma_liste_ueber_den_berechtigten_baum
    expected = [@main, @archived, @closed, @nomod, @sub, @subsub, @hidden].map(&:id).join(', ')
    assert_equal expected, tools.return_ids(@main.id, PERM_TASKS, @mc_admin)
  end

  def test_F26_return_ids_enthaelt_archivierte_und_projekte_ohne_modul_wie_im_altstand
    # Altstand: jedes Unterprojekt stand über parent_id in der Liste; neu nur noch die, in denen der Benutzer das Recht hat
    [@mc_admin, mc_actor(:all)].each do |user|
      ids = tools.return_ids(@main.id, PERM_TASKS, user).split(', ').map(&:to_i)
      [@archived, @closed, @nomod, @sub, @subsub].each { |project| assert_includes ids, project.id, "#{project.identifier} für #{user.login}" }
      assert_equal ids.uniq, ids
    end
    assert_includes tools.return_id_list(@main.id, PERM_TASKS, @mc_admin), @hidden.id,
                    'der Administrator darf das nicht öffentliche Projekt sehen'
  end

  def test_F26_return_ids_nicht_oeffentliches_unterprojekt_nur_fuer_mitglieder
    # Q02: mc_actor ist in mc-hidden kein Mitglied
    actor = mc_actor(:all)
    assert_equal [@main, @archived, @closed, @nomod, @sub, @subsub].map(&:id), tools.return_id_list(@main.id, PERM_TASKS, actor)
    User.add_to_project(actor, @hidden, actor.mc_role)
    actor.reload # Redmine merkt sich die Rollen je Projekt am Benutzerobjekt
    assert_equal [@main, @archived, @closed, @nomod, @sub, @subsub, @hidden].map(&:id), tools.return_id_list(@main.id, PERM_TASKS, actor)
  end

  def test_F26_return_ids_prueft_das_recht_der_seite_je_unterprojekt
    # Q02: Rolle in mc-sub nur mit dem Zeit-Recht: dort zählt mc-sub nur für die Zeit-Seite
    actor = mc_actor(:all)
    Member.where(user_id: actor.id, project_id: @sub.id).destroy_all
    zeit = Role.generate!(name: '[mc] nur Zeit', permissions: [PERM_TIME, :view_issues], issues_visibility: 'all')
    User.add_to_project(actor, @sub, zeit)
    rest = [@main, @archived, @closed, @nomod, @subsub].map(&:id)
    assert_equal rest, tools.return_id_list(@main.id, PERM_TASKS, actor), 'Aufgaben-Seite: kein Recht in mc-sub'
    assert_equal (rest + [@sub.id]).sort, tools.return_id_list(@main.id, PERM_TIME, actor).sort
    assert_equal rest, tools.return_id_list(@main.id, PERM_HR, actor)
  end

  def test_F26_return_ids_archiviertes_projekt_nur_mit_rolle_dort
    actor = mc_actor(:all)
    assert_includes tools.return_id_list(@main.id, PERM_TASKS, actor), @archived.id
    Member.where(user_id: actor.id, project_id: @archived.id).destroy_all
    actor = User.find(actor.id)
    assert_not_includes tools.return_id_list(@main.id, PERM_TASKS, actor), @archived.id
    # Rolle im archivierten Projekt ohne das Recht der Seite: dort zählt es nicht
    nur_zeit = Role.generate!(name: '[mc] nur Zeit archiviert', permissions: [PERM_TIME, :view_issues], issues_visibility: 'all')
    User.add_to_project(actor, @archived, nur_zeit)
    actor = User.find(actor.id)
    assert_not_includes tools.return_id_list(@main.id, PERM_TASKS, actor), @archived.id
    assert_includes tools.return_id_list(@main.id, PERM_TIME, actor), @archived.id
  end

  def test_F26_return_ids_projekt_zur_loeschung_vorgemerkt_bleibt_draussen
    @sub.update_column(:status, Project::STATUS_SCHEDULED_FOR_DELETION)
    assert_not_includes tools.return_id_list(@main.id, PERM_TASKS, @mc_admin), @sub.id
  end

  def test_F26_project_condition_listet_projekte_mit_dem_recht_und_beliebigem_modul
    ids = Project.where(McTools.project_condition(mc_actor(:all), PERM_TASKS)).pluck(:id)
    assert_includes ids, @main.id
    assert_includes ids, @archived.id
    assert_not_includes ids, @nomod.id, 'ohne skip_module verlangt die Bedingung das Modul des Plugins (Redmine-Regel)'
    ids = Project.where(McTools.project_condition(mc_actor(:all), PERM_TASKS, skip_module: true)).pluck(:id)
    assert_includes ids, @nomod.id
    assert_not_includes ids, @hidden.id
  end

  def test_F26_project_condition_mit_mehreren_rechten_genuegt_eines
    actor = mc_actor(:time)
    assert_empty Project.where(McTools.project_condition(actor, PERM_TASKS, skip_module: true)).pluck(:id) & [@main.id, @sub.id]
    ids = Project.where(McTools.project_condition(actor, McTools.menu_permissions, skip_module: true)).pluck(:id)
    assert_includes ids, @main.id
    assert_includes ids, @sub.id
    assert_equal '1=0', McTools.project_condition(actor, [])
  end

  def test_F26_menu_permissions_sind_die_drei_seitenrechte
    assert_equal [PERM_TASKS, PERM_TIME, PERM_HR], McTools.menu_permissions
  end

  def test_F26_include_archived_nur_fuer_lesende_rechte
    sql = "projects.status IN (1, 5) AND x"
    assert_equal 'projects.status IN (1, 5, 9) AND x', McTools.include_archived(sql, PERM_TASKS)
    # ein schreibendes Recht (z. B. issues hinzufügen) bleibt unverändert
    assert_equal sql, McTools.include_archived(sql, :add_issues)
    # fehlt die erwartete Zeile, bleibt die Bedingung unverändert (archivierte Projekte fallen dann heraus)
    assert_equal 'a = 1', McTools.include_archived('a = 1', PERM_TASKS)
  end

  def test_F26_rights_user_gibt_rollen_in_archivierten_projekten_dazu
    actor = mc_actor(:all)
    assert_not_includes actor.project_ids_by_role.values.flatten, @archived.id, 'Redmine selbst lässt archivierte Projekte aus'
    rights = McTools::RightsUser.new(actor)
    assert_includes rights.project_ids_by_role[actor.mc_role], @archived.id
    assert_includes rights.project_ids_by_role[actor.mc_role], @sub.id
    assert_equal actor.id, rights.id
    assert_not rights.admin?
  end

  def test_F26_rights_user_nichtmitglied_bekommt_keine_rolle_im_nicht_oeffentlichen_projekt
    rights = McTools::RightsUser.new(mc_outsider)
    assert_not_includes rights.project_ids_by_role.values.flatten, @hidden.id, 'nicht öffentliches Projekt: keine Rolle'
    # Die Rolle "Nichtmitglied" ohne projektbezogene Sonderrechte gilt über User#builtin_role, nicht über project_ids_by_role
    assert_empty rights.project_ids_by_role.values.flatten
  end

  def test_F26_nichtmitglied_sieht_oeffentliches_archiviertes_projekt_ueber_die_nichtmitglieder_rolle
    ids = ->(user) { Project.where(McTools.project_condition(user, :view_issues)).pluck(:id) }
    assert_includes ids.call(mc_outsider), @archived.id, 'öffentlich, archiviert, Nichtmitglied darf Tickets sehen'
    assert_not_includes ids.call(mc_outsider), @hidden.id, 'nicht öffentlich'
  end

  def test_F26_return_ids_nichtmitglied_bekommt_nur_das_hauptprojekt
    assert_equal [@main.id], tools.return_id_list(@main.id, PERM_TASKS, mc_outsider)
  end

  def test_F26_return_ids_modul_im_unterprojekt_ist_ohne_bedeutung
    # C2: wie im Altstand zählt das Unterprojekt mit oder ohne das Modul des Plugins (das Modul am aufgerufenen Projekt prüft authorize)
    assert_includes tools.return_id_list(@main.id, PERM_TASKS, @mc_admin), @nomod.id
    @nomod.enable_module!(:monitoring_controlling_project)
    assert_includes tools.return_id_list(@main.id, PERM_TASKS, @mc_admin), @nomod.id
    @nomod.disable_module!(:monitoring_controlling_project)
    assert_includes tools.return_id_list(@main.id, PERM_TASKS, mc_actor(:all)), @nomod.id
  end

  def test_F26_return_ids_ohne_recht_nur_das_projekt_selbst
    assert_equal [@main.id], tools.return_id_list(@main.id, nil, @mc_admin)
  end

  def test_F26_return_ids_teilbaum_und_blatt
    assert_equal "#{@sub.id}, #{@subsub.id}", tools.return_ids(@sub.id, PERM_TASKS, @mc_admin)
    assert_equal @subsub.id.to_s, tools.return_ids(@subsub.id, PERM_TASKS, @mc_admin)
    assert_kind_of String, tools.return_ids(@subsub.id, PERM_TASKS, @mc_admin)
  end

  def test_F26_return_ids_unbekannte_id_gibt_nur_die_id_zurueck
    assert_equal '987654', tools.return_ids(987_654, PERM_TASKS, @mc_admin)
  end

  def test_F26_sub_projects_direkte_kinder
    assert_equal [@sub, @hidden, @archived, @closed, @nomod].map(&:id).sort, tools.subProjects(@main.id).map(&:id).sort
    assert_equal [@subsub.id], tools.subProjects(@sub.id).map(&:id)
    assert_equal [], tools.subProjects(@subsub.id)
  end

  def test_F26_sub_projects_wandelt_id_in_zahl_um
    assert_equal [@sub, @hidden, @archived, @closed, @nomod].map(&:id).sort,
                 tools.subProjects("#{@main.id} OR 1=1").map(&:id).sort
  end

  def test_F26_return_id_list_ist_ein_array_aus_zahlen_in_derselben_reihenfolge
    # Q09: echte ID-Liste (Array), gleiche Projekte und Reihenfolge wie return_ids
    ids = tools.return_id_list(@main.id, PERM_TASKS, @mc_admin)
    assert_kind_of Array, ids
    assert(ids.all?(Integer))
    assert_equal ids.join(', '), tools.return_ids(@main.id, PERM_TASKS, @mc_admin)
    assert_equal [@main, @archived, @closed, @nomod, @sub, @subsub, @hidden].map(&:id), ids
    assert_equal [@subsub.id], tools.return_id_list(@subsub.id, PERM_TASKS, @mc_admin)
  end

  def test_F26_page_permission_ordnet_controller_und_recht_zu
    assert_equal PERM_TASKS, McTools.page_permission('home_monitoring_controlling_project')
    assert_equal PERM_TIME, McTools.page_permission('mc_time_mgmt_project')
    assert_equal PERM_HR, McTools.page_permission('mc_human_resource_mgmt_project')
    assert_nil McTools.page_permission('issues')
  end

  def test_F26_issue_where_mit_id_liste_zaehlt_den_berechtigten_baum
    ids = tools.return_id_list(@main.id, PERM_TASKS, @mc_admin)
    list = ids.join(', ')
    # Q09: vorher Issue.where(project_id: ["a, b, c"]) = project_id = a (6 Tickets); mit Array alle Tickets des Baums
    # C2: Administrator alle 13 Tickets des Baums (wie im Altstand)
    assert_equal 13, Issue.where(project_id: ids).count
    assert_equal 6, Issue.where(project_id: [list]).count,
                 'der Text als Einzelwert zählt weiterhin nur das erste Projekt (Grund der Korrektur)'
    assert_equal 13, Issue.find_by_sql("select * from issues where project_id in (#{list})").size
  end

  def test_F06_zaehlung_offen_und_geschlossen_ueber_den_baum
    assert_equal 10, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, @mc_admin)
    assert_equal 3, tools.returnTotalOfClosedTasks(@main.id, PERM_TASKS, @mc_admin)
  end

  def test_F06_zaehlung_teilbaum_und_einzelprojekt
    assert_equal 2, tools.returnTotalOfOpenTasks(@sub.id, PERM_TASKS, @mc_admin)
    assert_equal 1, tools.returnTotalOfClosedTasks(@sub.id, PERM_TASKS, @mc_admin)
    assert_equal 1, tools.returnTotalOfOpenTasks(@hidden.id, PERM_TASKS, @mc_admin)
    assert_equal 0, tools.returnTotalOfClosedTasks(@hidden.id, PERM_TASKS, @mc_admin)
    assert_equal 1, tools.returnTotalOfOpenTasks(@subsub.id, PERM_TASKS, @mc_admin)
    assert_equal 0, tools.returnTotalOfClosedTasks(@subsub.id, PERM_TASKS, @mc_admin)
  end

  # Q06: der Fortschrittsbalken zählt nur Tickets, die der Benutzer nach Redmines Ticketsichtbarkeit sehen darf
  def test_F06_zaehlung_folgt_der_ticketsichtbarkeit
    # Sichtbarkeitsbaum: Administrator und "alle Tickets" 5 offen 1 geschlossen; "nicht private" ohne V3 und W2: 3 offen 1 geschlossen;
    # "nur eigene": nur V4 (Bearbeiter)
    { @mc_admin => [5, 1], @vis_all => [5, 1], @vis_default => [3, 1], @vis_own => [1, 0] }.each do |user, (open, closed)|
      assert_equal open, tools.returnTotalOfOpenTasks(@vis.id, PERM_TASKS, user), "offen #{user.login}"
      assert_equal closed, tools.returnTotalOfClosedTasks(@vis.id, PERM_TASKS, user), "geschlossen #{user.login}"
    end
  end

  def test_F06_zaehlung_ohne_tickets_ist_null
    leer = mc_project('[mc] Leer', 'mc-leer')
    assert_equal 0, tools.returnTotalOfOpenTasks(leer.id, PERM_TASKS, @mc_admin)
    assert_equal 0, tools.returnTotalOfClosedTasks(leer.id, PERM_TASKS, @mc_admin)
  end

  def test_F06_zaehlung_richtet_sich_nach_is_closed_des_status
    @m4.update_column(:status_id, 6) # Rejected, geschlossen
    assert_equal 9, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, @mc_admin)
    assert_equal 4, tools.returnTotalOfClosedTasks(@main.id, PERM_TASKS, @mc_admin)
  end

  def test_F06_zaehlung_nur_mit_recht_im_unterprojekt
    # Altstand: alle 13 Tickets des Baums; neu: ohne mc-hidden (kein Mitglied), archiviert, geschlossen und ohne Modul zählen mit
    actor = mc_actor(:tasks)
    assert_equal 9, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, actor)
    assert_equal 3, tools.returnTotalOfClosedTasks(@main.id, PERM_TASKS, actor)
    assert_equal 10, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, @mc_admin)
    assert_not_includes Issue.visible(mc_outsider).pluck(:id), @h1.id
  end

  def test_F06_zaehlung_ohne_mitgliedschaft_nur_das_hauptprojekt_und_dessen_oeffentliche_rechte
    # Nichtmitglied: ohne Rolle mit dem Seitenrecht zählt kein Unterprojekt, im Hauptprojekt sind Tickets sichtbar (Rolle Nichtmitglied)
    assert_equal [@main.id], tools.return_id_list(@main.id, PERM_TASKS, mc_outsider)
    assert_equal 4, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, mc_outsider) # M1 M2 M4 M6 (nur Hauptprojekt)
    assert_equal 2, tools.returnTotalOfClosedTasks(@main.id, PERM_TASKS, mc_outsider) # M3 M5
  end

  def test_F23_zaehlung_nimmt_die_projekt_id_ohne_zweite_suche
    # Q11: vorher NoMethodError, weil Project.find_by_identifier(<Nummer>) nil lieferte; jetzt zählt die ID direkt
    assert_equal 10, tools.returnTotalOfOpenTasks(@main.id, PERM_TASKS, @mc_admin)
    assert_equal 3, tools.returnTotalOfClosedTasks(@main.id, PERM_TASKS, @mc_admin)
    assert_equal 10, tools.returnTotalOfOpenTasks(@main.id.to_s, PERM_TASKS, @mc_admin)
  end

  def test_F23_zaehlung_unbekannte_id_ist_null
    # Q11: vorher NoMethodError (find_by_identifier lieferte nil); das Projekt wird vom Controller geprüft (404)
    assert_equal 0, tools.returnTotalOfOpenTasks(987_654, PERM_TASKS, @mc_admin)
    assert_equal 0, tools.returnTotalOfClosedTasks(987_654, PERM_TASKS, @mc_admin)
  end

  def test_F07_pluginordner_methode_gibt_es_nicht_mehr
    # Q15: vorher returnPluginFolderName (Ordnername aus __FILE__); die Plugin-ID steht jetzt fest im Partial
    assert_not_respond_to tools, :returnPluginFolderName
    assert_equal 'redmine_monitoring_controlling', Redmine::Plugin.find(:redmine_monitoring_controlling).id.to_s
  end

  # Q19: Text für Highcharts (< und > als &lt; und &gt;, damit kein <a href=...> oder anderes Markup entsteht)
  def test_F09_F16_F20_chart_text_maskiert_spitze_klammern_und_bricht_anfuehrungszeichen
    assert_equal "&lt;a href=\u200B\"x\u200B\"&gt;Fish &amp; Chips&lt;/a&gt;", McTools.chart_text('<a href="x">Fish &amp; Chips</a>')
    assert_equal "O'Neil & Co\\", McTools.chart_text("O'Neil & Co\\")
    assert_equal '', McTools.chart_text(nil)
    assert_equal '7', McTools.chart_text(7)
  end

  def test_F07_mc_tools_ist_privat_bei_count_tasks
    assert_raises(NoMethodError) { tools.countTasks(@main.id, true, PERM_TASKS, @mc_admin) }
    assert_equal 3, tools.send(:countTasks, @main.id, true, PERM_TASKS, @mc_admin)
  end
end
