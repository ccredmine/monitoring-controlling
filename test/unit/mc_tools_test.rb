# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Hilfsklasse McTools (lib/mc_tools.rb): Unterprojektliste (F26), Fortschrittsbalken-Zahlen (F06),
# Pluginname fest im Partial statt Methode (F07, Q15), Projekt-ID statt Kennung (F23, Q11).
class McToolsTest < McUnitTest
  def tools
    @tools ||= McTools.new
  end

  def test_F26_return_ids_liefert_komma_liste_ueber_den_ganzen_baum
    expected = [@main, @sub, @subsub, @hidden, @archived, @closed].map(&:id).join(', ')
    assert_equal expected, tools.return_ids(@main.id)
  end

  def test_F26_return_ids_enthaelt_archivierte_geschlossene_und_nicht_oeffentliche_projekte
    # Ist-Verhalten (Q02): keine Prüfung von Status und Sichtbarkeit
    ids = tools.return_ids(@main.id).split(', ').map(&:to_i)
    assert_includes ids, @archived.id
    assert_includes ids, @closed.id
    assert_includes ids, @hidden.id
    assert_equal ids.uniq, ids
  end

  def test_F26_return_ids_teilbaum_und_blatt
    assert_equal "#{@sub.id}, #{@subsub.id}", tools.return_ids(@sub.id)
    assert_equal @subsub.id.to_s, tools.return_ids(@subsub.id)
    assert_kind_of String, tools.return_ids(@subsub.id)
  end

  def test_F26_return_ids_unbekannte_id_gibt_nur_die_id_zurueck
    assert_equal '987654', tools.return_ids(987_654)
  end

  def test_F26_sub_projects_direkte_kinder
    assert_equal [@sub, @hidden, @archived, @closed].map(&:id).sort, tools.subProjects(@main.id).map(&:id).sort
    assert_equal [@subsub.id], tools.subProjects(@sub.id).map(&:id)
    assert_equal [], tools.subProjects(@subsub.id)
  end

  def test_F26_sub_projects_wandelt_id_in_zahl_um
    assert_equal [@sub, @hidden, @archived, @closed].map(&:id).sort,
                 tools.subProjects("#{@main.id} OR 1=1").map(&:id).sort
  end

  def test_F26_return_id_list_ist_ein_array_aus_zahlen_in_derselben_reihenfolge
    # Q09: echte ID-Liste (Array), gleiche Projekte und Reihenfolge wie return_ids
    ids = tools.return_id_list(@main.id)
    assert_kind_of Array, ids
    assert(ids.all?(Integer))
    assert_equal ids.join(', '), tools.return_ids(@main.id)
    assert_equal [@main, @sub, @subsub, @hidden, @archived, @closed].map(&:id), ids
    assert_equal [@subsub.id], tools.return_id_list(@subsub.id)
  end

  def test_F26_issue_where_mit_id_liste_zaehlt_den_ganzen_baum
    list = tools.return_ids(@main.id)
    # Q09: vorher Issue.where(project_id: ["a, b, c"]) = project_id = a (6 Tickets); mit Array 12
    assert_equal 12, Issue.where(project_id: tools.return_id_list(@main.id)).count
    assert_equal 6, Issue.where(project_id: [list]).count, 'der Text als Einzelwert zählt weiterhin nur das erste Projekt (Grund der Korrektur)'
    assert_equal 12, Issue.find_by_sql("select * from issues where project_id in (#{list})").size
  end

  def test_F06_zaehlung_offen_und_geschlossen_ueber_den_baum
    assert_equal 9, tools.returnTotalOfOpenTasks(@main.id)
    assert_equal 3, tools.returnTotalOfClosedTasks(@main.id)
  end

  def test_F06_zaehlung_teilbaum_und_einzelprojekt
    assert_equal 2, tools.returnTotalOfOpenTasks(@sub.id)
    assert_equal 1, tools.returnTotalOfClosedTasks(@sub.id)
    assert_equal 1, tools.returnTotalOfOpenTasks(@hidden.id)
    assert_equal 0, tools.returnTotalOfClosedTasks(@hidden.id)
    assert_equal 1, tools.returnTotalOfOpenTasks(@subsub.id)
    assert_equal 0, tools.returnTotalOfClosedTasks(@subsub.id)
  end

  def test_F06_zaehlung_ohne_tickets_ist_null
    leer = mc_project('[mc] Leer', 'mc-leer')
    assert_equal 0, tools.returnTotalOfOpenTasks(leer.id)
    assert_equal 0, tools.returnTotalOfClosedTasks(leer.id)
  end

  def test_F06_zaehlung_richtet_sich_nach_is_closed_des_status
    @m4.update_column(:status_id, 6) # Rejected, geschlossen
    assert_equal 8, tools.returnTotalOfOpenTasks(@main.id)
    assert_equal 4, tools.returnTotalOfClosedTasks(@main.id)
  end

  def test_F06_zaehlung_ohne_sichtbarkeitsfilter
    # Ist-Verhalten (Q02): Tickets des nicht öffentlichen Unterprojekts zählen mit
    assert_equal 12, tools.returnTotalOfOpenTasks(@main.id) + tools.returnTotalOfClosedTasks(@main.id)
    assert_not_includes Issue.visible(mc_outsider).pluck(:id), @h1.id
  end

  def test_F23_zaehlung_nimmt_die_projekt_id_ohne_zweite_suche
    # Q11: vorher NoMethodError, weil Project.find_by_identifier(<Nummer>) nil lieferte; jetzt zählt die ID direkt
    assert_equal 9, tools.returnTotalOfOpenTasks(@main.id)
    assert_equal 3, tools.returnTotalOfClosedTasks(@main.id)
    assert_equal 9, tools.returnTotalOfOpenTasks(@main.id.to_s)
  end

  def test_F23_zaehlung_unbekannte_id_ist_null
    # Q11: vorher NoMethodError (find_by_identifier lieferte nil); das Projekt wird vom Controller geprüft (404)
    assert_equal 0, tools.returnTotalOfOpenTasks(987_654)
    assert_equal 0, tools.returnTotalOfClosedTasks(987_654)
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
    assert_raises(NoMethodError) { tools.countTasks(@main.id, true) }
    assert_equal 3, tools.send(:countTasks, @main.id, true)
  end
end
