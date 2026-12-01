# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Ladetest und F01 bis F04: Registrierung, Projektmodul, Rechte, Menüeintrag im Projektmenü.
# Browser-Anteil (Playwright): Klick auf den Reiter, Aussehen der Plugin-Liste und der Rollenmaske.
class McRegistrationTest < McIntegrationTest
  PLUGIN_URL = 'https://github.com/ccredmine/monitoring-controlling.git'
  MENU_LINK = 'a.redmine-monitoring-controlling'

  def test_F01_ladetest_plugin_registriert_mit_version
    plugin = Redmine::Plugin.find(:redmine_monitoring_controlling)
    assert_equal RedmineMonitoringControlling::VERSION, plugin.version
    # Redmine verlangt Verzeichnisname = Plugin-ID
    assert_equal 'redmine_monitoring_controlling', File.basename(File.expand_path('../..', __dir__))
  end

  def test_F01_plugin_metadaten
    plugin = Redmine::Plugin.find(:redmine_monitoring_controlling)
    assert_equal 'Redmine (Monitoring & Controlling | Monitoramento & Controle)', plugin.name
    assert_equal 'Alexander Monteiro', plugin.author
    assert_equal 'https://github.com/leanderkretschmer', plugin.author_url
    assert_equal PLUGIN_URL, plugin.url
    assert_equal RedmineMonitoringControlling::VERSION, plugin.version
    # zweisprachige Beschreibung (pt und en)
    assert_includes plugin.description, 'Este plugin foi criado para auxiliar no Monitoramento e Controle dos projetos'
    assert_includes plugin.description, 'This plugin is a graphic tool to Monitoring and Controlling projects on redmine.'
  end

  def test_F01_kein_settings
    plugin = Redmine::Plugin.find(:redmine_monitoring_controlling)
    assert_nil plugin.settings
    assert_not plugin.configurable?
  end

  def test_F01_requires_redmine_6_1_0_und_plugin_laedt_ohne_fehler
    # Q29: init.rb verlangt Redmine 6.1.0 oder neuer; das Plugin ist geladen (sonst wäre PluginRequirementError aufgetreten)
    init = File.read(File.expand_path('../../init.rb', __dir__))
    assert_match(/^\s+requires_redmine version_or_higher: '6\.1\.0'$/, init)
    assert Redmine::Plugin.registered_plugins.key?(:redmine_monitoring_controlling)
    plugin = Redmine::Plugin.find(:redmine_monitoring_controlling)
    assert plugin.requires_redmine(version_or_higher: '6.1.0')
    assert_raises(Redmine::PluginRequirementError) { plugin.requires_redmine(version_or_higher: '99.0.0') }
    assert_operator(Redmine::VERSION.to_a <=> [6, 1, 0], :>=, 0)
  end

  def test_F01_pluginliste_zeigt_eintrag_ohne_konfigurieren
    mc_login_admin
    get '/admin/plugins'
    assert_response :success
    assert_select 'tr#plugin-redmine_monitoring_controlling' do
      assert_select 'td.name span.name', text: 'Redmine (Monitoring & Controlling | Monitoramento & Controle)'
      assert_select 'td.name span.description', text: /This plugin is a graphic tool to Monitoring and Controlling/
      assert_select 'td.author a[href=?]', 'https://github.com/leanderkretschmer', text: 'Alexander Monteiro'
      assert_select 'td.version', text: RedmineMonitoringControlling::VERSION
      assert_select 'td.name span.url a[href=?]', PLUGIN_URL
      assert_select 'td.configure a', 0
    end
  end

  def test_F02_modul_ist_waehlbar_und_in_projekteinstellungen_sichtbar
    assert_includes Redmine::AccessControl.available_project_modules, :monitoring_controlling_project
    mc_login_admin
    get '/projects/mc-main/settings'
    assert_response :success
    assert_select 'input#project_enabled_module_names_monitoring_controlling_project[name=?][value=?][checked]',
                  'project[enabled_module_names][]', 'monitoring_controlling_project'
    assert_select 'fieldset#project_modules label', text: /Monitoring & Controlling by Project/
    ohne = mc_project('[mc] Ohne Modul', 'mc-nomod', modules: %w[issue_tracking])
    get "/projects/#{ohne.identifier}/settings"
    assert_select 'input#project_enabled_module_names_monitoring_controlling_project', 1
    assert_select 'input#project_enabled_module_names_monitoring_controlling_project[checked]', 0
  end

  def test_F02_modul_aktivieren_schaltet_seiten_frei
    ohne = mc_project('[mc] Ohne Modul', 'mc-nomod', modules: %w[issue_tracking])
    mc_issue(ohne, 'N1', TRACKER_BUG, STATUS_NEW)
    mc_get(:tasks, ohne, user: @mc_admin)
    assert_response :forbidden
    patch '/projects/mc-nomod',
          params: { project: { enabled_module_names: %w[issue_tracking monitoring_controlling_project] } }
    assert_response :redirect
    get mc_path(:tasks, ohne)
    assert_response :success
    assert_select 'h2', text: /Tasks by Statuses - 1 task\(s\), 0 overdue\(s\)/
  end

  def test_F03_drei_rechte_sind_registriert
    {
      PERM_TASKS => 'home_monitoring_controlling_project/index',
      PERM_TIME  => 'mc_time_mgmt_project/index',
      PERM_HR    => 'mc_human_resource_mgmt_project/index'
    }.each do |name, action|
      perm = Redmine::AccessControl.permission(name)
      assert perm, "Recht #{name} fehlt"
      assert_equal :monitoring_controlling_project, perm.project_module
      assert_equal [action], perm.actions
      # Q20: read (gilt auch in geschlossenen Projekten), Mitgliedschaft verlangt (nicht für Nichtmitglied und Anonym), nicht public
      assert perm.read?
      assert perm.require_member?
      assert_not perm.public?
    end
  end

  def test_F03_rechte_erscheinen_nicht_in_den_rollen_nichtmitglied_und_anonym
    # Q20: setable_permissions schliesst Rechte mit require: :member für die beiden eingebauten Rollen aus
    names = [PERM_TASKS, PERM_TIME, PERM_HR]
    mitglied = Role.find_by!(name: '[mc] Mitglied')
    names.each do |name|
      assert_includes mitglied.setable_permissions.map(&:name), name
      assert_not_includes Role.non_member.setable_permissions.map(&:name), name
      assert_not_includes Role.anonymous.setable_permissions.map(&:name), name
    end
    mc_login_admin
    [Role.non_member, Role.anonymous].each do |role|
      get "/roles/#{role.id}/edit"
      assert_response :success
      names.each { |name| assert_select "input#role_permissions_#{name}", 0, "Haken #{name} in #{role.name}" }
    end
  end

  def test_F03_rollenmaske_zeigt_gruppe_und_drei_rechte
    mc_login_admin
    get '/roles/permissions'
    assert_response :success
    assert_select 'tr.group td', text: /Monitoring & Controlling by Project/
    assert_select 'tr.permission-view_home_monitoring_controlling td.name', text: /View M&C Tasks Management/
    assert_select 'tr.permission-view_mc_time_mgmt_project td.name', text: /View M&C Time Management/
    assert_select 'tr.permission-view_mc_human_resource_mgmt_project td.name',
                  text: /View M&C Human Resource Management/
  end

  def test_F03_rolle_bearbeiten_zeigt_haken_nur_fuer_vergebene_rechte
    mc_login_admin
    get "/roles/#{mc_actor(:tasks).mc_role.id}/edit"
    assert_response :success
    assert_select 'input#role_permissions_view_home_monitoring_controlling[checked=checked]'
    assert_select 'input#role_permissions_view_mc_time_mgmt_project'
    assert_select 'input#role_permissions_view_mc_time_mgmt_project[checked]', 0
    assert_select 'input#role_permissions_view_mc_human_resource_mgmt_project[checked]', 0
  end

  def test_F03_rechte_texte_de_und_en
    assert_equal 'View M&C Tasks Management', mc_en(:permission_view_home_monitoring_controlling)
    assert_equal 'View M&C Time Management', mc_en(:permission_view_mc_time_mgmt_project)
    assert_equal 'View M&C Human Resource Management', mc_en(:permission_view_mc_human_resource_mgmt_project)
    assert_equal 'M&C Aufgabenverwaltung anzeigen', mc_de(:permission_view_home_monitoring_controlling)
    assert_equal 'M&C Zeitverwaltung anzeigen', mc_de(:permission_view_mc_time_mgmt_project)
    assert_equal 'M&C Human Resources anzeigen', mc_de(:permission_view_mc_human_resource_mgmt_project)
    assert_equal 'Monitoring & Controlling by Project', mc_en(:project_module_monitoring_controlling_project)
    # Ist-Verhalten (Q26): de-Datei hat für den Modulnamen englischen Text
    assert_equal 'Monitoring & Controlling by Project', mc_de(:project_module_monitoring_controlling_project)
  end

  def test_F04_menueeintrag_mit_recht_tasks_und_link_auf_tasks_seite
    mc_login(mc_actor(:tasks))
    get '/projects/mc-main'
    assert_response :success
    assert_select "#main-menu #{MENU_LINK}[href=?]", '/home_monitoring_controlling_project/index/mc-main',
                  text: 'Monitoring & Controlling'
  end

  def test_F04_menueeintrag_haengt_nur_am_recht_tasks
    # Ist-Verhalten: Nutzer nur mit Zeit- bzw. Personalrecht sehen den Reiter nicht
    [:time, :hr, :none].each do |name|
      mc_login(mc_actor(name))
      get '/projects/mc-main'
      assert_response :success
      assert_select "#main-menu #{MENU_LINK}", 0, "Reiter darf für #{name} nicht erscheinen"
    end
    mc_login(mc_actor(:all))
    get '/projects/mc-main'
    assert_select "#main-menu #{MENU_LINK}", 1
  end

  def test_F04_menueeintrag_nicht_anonym_und_nicht_ohne_modul
    reset!
    get '/projects/mc-main'
    assert_response :success
    assert_select "#main-menu #{MENU_LINK}", 0
    ohne = mc_project('[mc] Ohne Modul', 'mc-nomod', modules: %w[issue_tracking])
    mc_login_admin
    get "/projects/#{ohne.identifier}"
    assert_response :success
    assert_select "#main-menu #{MENU_LINK}", 0
    get '/projects/mc-main'
    assert_select "#main-menu #{MENU_LINK}", 1
  end

  def test_F04_reiter_ist_auf_allen_drei_seiten_aktiv
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_response :success
      assert_select "#main-menu #{MENU_LINK}.selected", 1, "Reiter nicht aktiv auf Seite #{page}"
    end
  end

  def test_F04_reiter_beschriftung_nach_sprache
    mc_language(mc_actor(:all), 'de')
    mc_login(mc_actor(:all))
    get '/projects/mc-main'
    assert_select "#main-menu #{MENU_LINK}", text: 'Scrum Statistik'
    assert_equal 'Statistiques', ::I18n.t(:monitoring_controlling_title, locale: :fr)
    assert_equal 'Monitoramento & Controle', ::I18n.t(:monitoring_controlling_title, locale: :'pt-BR')
  end
end
