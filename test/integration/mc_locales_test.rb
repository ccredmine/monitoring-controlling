# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F27: Sprachen (8 Dateien mit je 42 Schlüsseln) und F28: Export-Schaltflächen (nur Ruby-Anteil).
# Browser-Anteil F27: Sprachwechsel in /my/account, Texte in Menü, Überschriften, Achsen, Tooltips.
# Browser-Anteil F28: Druckknopf der Diagramme; der Bild-Export (Q21) ist entfernt, nichts geht an export.highcharts.com.
class McLocalesTest < McIntegrationTest
  LOCALES = %w[de en fr pl pt-BR ru tr zh].freeze
  LOCALE_DIR = File.expand_path('../../config/locales', __dir__)

  def locale_hash(code)
    YAML.load_file(File.join(LOCALE_DIR, "#{code}.yml")).fetch(code)
  end

  def squish(text)
    text.to_s.gsub(/\s+/, ' ').strip
  end

  # Datei-Ebene --------------------------------------------------------------

  def test_F27_acht_sprachdateien_mit_je_42_schluesseln
    assert_equal LOCALES.sort, Dir.children(LOCALE_DIR).map { |f| File.basename(f, '.yml') }.sort
    LOCALES.each do |code|
      assert_equal 42, locale_hash(code).size, "Schlüssel in #{code}.yml"
    end
  end

  def test_F27_alle_sprachen_haben_dieselben_schluessel_wie_en
    en_keys = locale_hash('en').keys.sort
    LOCALES.each do |code|
      assert_equal en_keys, locale_hash(code).keys.sort, "Schlüssel von #{code}.yml weichen ab"
    end
  end

  def test_F27_sprachen_sind_in_i18n_geladen
    LOCALES.each do |code|
      assert_equal locale_hash(code)['monitoring_controlling_title'],
                   ::I18n.t(:monitoring_controlling_title, locale: code.to_sym), "Sprache #{code}"
    end
  end

  def test_F27_datumsformate_je_sprache
    formats = { 'en' => '%Y/%m/%d', 'de' => '%d.%m.%Y', 'fr' => '%d/%m/%Y', 'pl' => '%Y/%m/%d',
                'pt-BR' => '%d/%m/%Y', 'ru' => '%Y/%m/%d', 'tr' => '%Y-%m-%d', 'zh' => '%Y/%m/%d' }
    formats.each { |code, fmt| assert_equal fmt, ::I18n.t(:default_date_format, locale: code.to_sym), code }
  end

  def test_F27_lang_en_yml_wird_nicht_geladen
    # Ist-Verhalten (Q25): lang/en.yml ist toter Code (nur der Platzhalter my_label), liegt nicht im Ladepfad
    assert File.file?(File.expand_path('../../lang/en.yml', __dir__))
    assert_not(::I18n.load_path.any? { |p| p.to_s.end_with?('redmine_monitoring_controlling/lang/en.yml') })
    assert_equal 'fehlt', ::I18n.t(:my_label, locale: :en, default: 'fehlt')
  end

  def test_F27_unuebersetzte_texte_in_fr_ru_zh
    # Ist-Verhalten (Q26): drei Sprachen haben für diese Meldung den englischen Text
    %w[fr ru zh].each do |code|
      assert_equal 'No issues were found.', locale_hash(code)['time_mgmt_error_no_issues_found_text'], code
    end
    # und die de-Datei trägt für den Modulnamen den englischen Text
    assert_equal 'Monitoring & Controlling by Project', locale_hash('de')['project_module_monitoring_controlling_project']
  end

  # Seiten je Sprache --------------------------------------------------------

  def test_F27_aufgabenseite_in_jeder_sprache
    LOCALES.each do |code|
      mc_language(mc_actor(:all), code)
      mc_get(:tasks, user: mc_actor(:all))
      assert_response :success, code
      t = ->(key) { ::I18n.t(key, locale: code.to_sym) }
      heading = "#{t.call(:statuses_issue_label_title)} - 12 #{t.call(:tasks_label)}, 3 #{t.call(:overdue_text)}"
      assert_equal heading, squish(css_select('div.central_charts h2').first.text), "Überschrift #{code}"
      assert_select 'nav#menu a', text: t.call(:mc_tasksmgmt_menu_label)
      assert_select 'nav#menu a', text: t.call(:mc_timemgmt_menu_label)
      assert_select 'nav#menu a', text: t.call(:mc_humanresourcemgmt_menu_label)
      assert_select 'h2', text: t.call(:categories_issue_label_title)
      assert_select 'h2', text: t.call(:task_management_label_title)
      assert_includes response.body, "text: '#{t.call(:task_manageable_chart_title)}'", "Titel #{code}"
    end
  end

  def test_F27_zeitseite_in_jeder_sprache_mit_datumsformat
    LOCALES.each do |code|
      mc_language(mc_actor(:all), code)
      mc_get(:time, user: mc_actor(:all))
      assert_response :success, code
      t = ->(key) { ::I18n.t(key, locale: code.to_sym) }
      assert_equal squish(t.call(:time_mgmt_label_title)), squish(css_select('div.central_charts h2').first.text), code
      assert_includes response.body, "text: '#{t.call(:time_mgmt_areaspline_yaxis_label)}'", "Achse #{code}"
      assert_includes response.body, (@today - 10).strftime(t.call(:default_date_format)), "Datum #{code}"
    end
  end

  def test_F27_personalseite_in_jeder_sprache
    LOCALES.each do |code|
      mc_language(mc_actor(:all), code)
      mc_get(:hr, user: mc_actor(:all))
      assert_response :success, code
      t = ->(key) { ::I18n.t(key, locale: code.to_sym) }
      assert_equal squish(t.call(:hr_mgmt_label_title)), squish(css_select('div.central_charts h2').first.text), code
      assert_includes response.body, "\"#{t.call(:hr_unassigned_issue_label)}\"", "unassigned #{code}"
    end
  end

  def test_F27_fehlertext_je_sprache
    leer = mc_project('[mc] Leer', 'mc-leer')
    User.add_to_project(mc_actor(:all), leer, mc_actor(:all).mc_role)
    LOCALES.each do |code|
      mc_language(mc_actor(:all), code)
      mc_get(:tasks, leer, user: mc_actor(:all))
      assert_select '#errorExplanation', text: ::I18n.t(:time_mgmt_error_no_issues_found_text, locale: code.to_sym), count: 1
    end
  end

  def test_F27_hinweis_ohne_zeitrecht_je_sprache
    # Q07: neuer Schlüssel; de und en übersetzt, die übrigen Sprachen tragen den englischen Text
    key = 'time_mgmt_error_no_time_entries_permission_text'
    assert_equal 'You are not allowed to view time entries in this project, so no hours are shown.', locale_hash('en')[key]
    assert_match(/keine Zeitbuchungen sehen/, locale_hash('de')[key])
    %w[fr pl pt-BR ru tr zh].each { |code| assert_equal locale_hash('en')[key], locale_hash(code)[key], code }
    role = Role.generate!(name: '[mc] Zeitseite ohne Zeiten', permissions: [PERM_TIME, :view_issues], issues_visibility: 'all')
    user = User.generate!(login: 'mc_ohnezeit', firstname: 'MC', lastname: 'Ohnezeit', mail: 'mc-ohnezeit@example.test',
                          password: PASSWORD, password_confirmation: PASSWORD, language: 'en')
    User.add_to_project(user, @main, role)
    LOCALES.each do |code|
      mc_language(user, code)
      mc_get(:time, user: user)
      assert_response :success, code
      assert_select '#errorExplanation', text: locale_hash(code)[key], count: 1
    end
  end

  def test_F27_feste_texte_bleiben_in_jeder_sprache
    LOCALES.each do |code|
      mc_language(mc_actor(:all), code)
      mc_get(:tasks, user: mc_actor(:all))
      # Ist-Verhalten (Q26): portugiesische Reihennamen und "Progress" sind fest eingetragen
      assert_includes response.body, "name: 'Tarefas por Situação'", code
      assert_includes response.body, "name: 'Tarefas atrasadas'", code
      assert_includes response.body, "categories: ['Progress']", code
    end
  end

  def test_F27_sprache_ohne_plugindatei_seite_antwortet_mit_200
    mc_language(mc_actor(:all), 'es')
    mc_get(:tasks, user: mc_actor(:all))
    # Geprüft wird nur, dass die Seite für eine Sprache ohne Plugin-Datei nicht abbricht (200);
    # welche Texte stattdessen erscheinen, wird hier nicht festgestellt
    assert_response :success
  end

  # F28 ----------------------------------------------------------------------

  def test_F28_exportbibliothek_ist_auf_allen_seiten_eingebunden
    [:tasks, :time, :hr].each do |page|
      mc_get(page, user: mc_actor(:all))
      assert_match %r{/assets/plugin_assets/redmine_monitoring_controlling/exporting-[0-9a-f]+\.js}, response.body, page.to_s
    end
  end

  def test_F28_export_ist_nur_im_fortschrittsbalken_abgeschaltet
    mc_get(:tasks, user: mc_actor(:all))
    assert_equal 1, response.body.scan(/exporting:\s*\{/).size
    assert_match(/exporting:\s*\{\s*enabled: false/, response.body)
  end

  def test_F28_exportskript_hat_keinen_bildexport_mehr
    # K7/Q21 (beabsichtigte Abweichung F28): kein Pfad mehr zum Fremdserver, nur der lokale Druckknopf bleibt
    Dir[File.expand_path('../../assets/**/*', __dir__)].select { |f| File.file?(f) }.each do |datei|
      assert_not_includes File.binread(datei), 'export.highcharts.com', datei
    end
    js = File.read(File.expand_path('../../assets/javascripts/exporting.js', __dir__))
    ['exportChart', 'getSVG', 'exportButton', 'exportIcon', 'multipart/form-data', 'Download PNG image', 'Download JPEG image',
     'Download PDF document', 'Download SVG vector image'].each do |rest|
      assert_not_includes js, rest
    end
    ['printButton', 'print:function', 'Print the chart'].each do |label|
      assert_includes js, label
    end
  end
end
