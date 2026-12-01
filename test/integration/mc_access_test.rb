# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# F22 bis F25 (F22/F23 nach Q11: 404 über render_404, numerische ID 200): Projektkennung, numerische ID, Rechteprüfung (403)
# und anonymer Zugriff (302).
# Browser-Anteil: Aussehen der 403-/404-/500-Seiten ist in der Testumgebung nicht aussagekräftig
# (dort zeigt die Rails-Debug-Seite), das prüft die Browserstufe in der Produktionsumgebung.
class McAccessTest < McIntegrationTest
  ALL_PAGES = [:tasks, :time, :hr].freeze

  # F22 ----------------------------------------------------------------------

  def test_F22_unbekannte_kennung_404_fuer_alle_seiten_angemeldet
    ALL_PAGES.each do |page|
      mc_get(page, 'gibtsnicht', user: mc_actor(:all))
      assert_response :not_found, "Seite #{page}"
    end
  end

  def test_F22_unbekannte_kennung_404_anonym_vor_der_rechtepruefung
    # Ist-Verhalten: find_project läuft vor authorize, daher 404 statt Weiterleitung auf die Anmeldung
    ALL_PAGES.each do |page|
      mc_get(page, 'gibtsnicht')
      assert_response :not_found, "Seite #{page}"
    end
  end

  def test_F22_unbekannte_kennung_zeigt_redmine_404_seite
    # Q11: vorher Rails-Ausnahme ohne Redmine-Seite (kein #errorExplanation); jetzt render_404 von Redmine
    ALL_PAGES.each do |page|
      mc_get(page, 'gibtsnicht', user: @mc_admin)
      assert_response :not_found, "Seite #{page}"
      assert_select 'p#errorExplanation', text: /Page not found|doesn't exist/, count: 1
      assert_select 'h2', text: '404'
    end
  end

  # F23 ----------------------------------------------------------------------

  def test_F23_numerische_id_ergibt_200_auf_allen_seiten
    ALL_PAGES.each do |page|
      mc_get(page, @main.id.to_s, user: mc_actor(:all))
      # Q11: vorher 500 (Project.find_by_identifier(<Nummer>) lieferte nil, @project.id warf NoMethodError)
      assert_response :success, "Seite #{page}"
      assert_equal @main, mc_assign(:project), "Seite #{page}"
    end
  end

  def test_F23_numerische_id_liefert_dieselben_zahlen_wie_die_kennung
    mc_get(:tasks, 'mc-main', user: mc_actor(:all))
    nach_kennung = [mc_series('To be delivered').last, mc_series('Delivered').last, mc_assign(:all_project_issues).size]
    mc_get(:tasks, @main.id.to_s, user: mc_actor(:all))
    assert_equal nach_kennung, [mc_series('To be delivered').last, mc_series('Delivered').last, mc_assign(:all_project_issues).size]
    assert_equal [9.0], mc_series('To be delivered').last
    assert_equal [3.0], mc_series('Delivered').last
  end

  def test_F23_unbekannte_numerische_id_ist_404
    ALL_PAGES.each do |page|
      mc_get(page, '987654', user: @mc_admin)
      assert_response :not_found, "Seite #{page}"
    end
  end

  def test_F23_numerische_id_ohne_recht_ist_403
    mc_get(:tasks, @main.id.to_s, user: mc_actor(:none))
    assert_response :forbidden
    mc_get(:time, @main.id.to_s, user: mc_actor(:tasks))
    assert_response :forbidden
  end

  def test_F23_numerische_id_anonym_wird_zur_anmeldung_geleitet
    mc_get(:hr, @main.id.to_s)
    assert_response :redirect
    assert_match(%r{/login\?back_url=}, response.location)
  end

  def test_F23_kennung_funktioniert_gleiche_seite
    mc_get(:time, 'mc-main', user: mc_actor(:all))
    assert_response :success
  end

  # F24 ----------------------------------------------------------------------

  def test_F24_rechtematrix_jedes_recht_gilt_nur_fuer_die_eigene_seite
    { all: ALL_PAGES, tasks: [:tasks], time: [:time], hr: [:hr], none: [] }.each do |actor, allowed|
      ALL_PAGES.each do |page|
        mc_get(page, user: mc_actor(actor))
        if allowed.include?(page)
          assert_response :success, "#{actor} darf #{page}"
        else
          assert_response :forbidden, "#{actor} darf #{page} nicht"
        end
      end
    end
  end

  def test_F24_nur_tasks_recht_menueleiste_verlinkt_gesperrte_seiten_trotzdem
    # Ist-Verhalten: die Leiste zeigt alle drei Links unabhängig von den Einzelrechten (Klick -> 403)
    mc_get(:tasks, user: mc_actor(:tasks))
    assert_response :success
    assert_select 'nav#menu li a', 3
    assert_select 'nav#menu a[href=?]', '/mc_time_mgmt_project/index/mc-main'
    get '/mc_time_mgmt_project/index/mc-main'
    assert_response :forbidden
  end

  def test_F24_projekt_ohne_aktives_modul_403_auch_fuer_admin
    ohne = mc_project('[mc] Ohne Modul', 'mc-nomod', modules: %w[issue_tracking])
    ALL_PAGES.each do |page|
      mc_get(page, ohne, user: @mc_admin)
      assert_response :forbidden, "Seite #{page}"
    end
  end

  def test_F24_archiviertes_projekt_403_mit_hinweis_auch_fuer_admin
    ALL_PAGES.each do |page|
      mc_get(page, @archived, user: @mc_admin)
      assert_response :forbidden, "Seite #{page}"
      assert_select '#errorExplanation', text: /archived/
    end
  end

  def test_F24_geschlossenes_projekt_zeigt_die_seiten_auch_dem_admin
    # Q20: die Rechte sind `read: true`, deshalb gelten sie auch im Status geschlossen (vorher 403, archiviert bleibt 403)
    ALL_PAGES.each do |page|
      mc_get(page, @closed, user: @mc_admin)
      assert_response :success, "Seite #{page}"
    end
  end

  def test_F24_geschlossenes_projekt_zeigt_die_seiten_dem_mitglied_mit_allen_rechten
    # (mc_actor ist schon Mitglied von mc-closed)
    ALL_PAGES.each do |page|
      mc_get(page, @closed, user: mc_actor(:all))
      assert_response :success, "Seite #{page}"
    end
    mc_get(:time, @closed, user: mc_actor(:tasks))
    assert_response :forbidden, 'ohne das Recht der Seite weiter 403'
  end

  def test_F24_nichtmitglied_angemeldet_403_im_oeffentlichen_projekt
    ALL_PAGES.each do |page|
      mc_get(page, user: mc_outsider)
      assert_response :forbidden, "Seite #{page}"
    end
  end

  def test_F24_nichtmitglieder_rolle_mit_recht_darf_seite_sehen
    Role.non_member.add_permission!(PERM_TASKS)
    mc_get(:tasks, user: mc_outsider)
    assert_response :success
    mc_get(:time, user: mc_outsider)
    assert_response :forbidden
  end

  # Q20: die Rechte verlangen `require: :member`; die Rolle "Nichtmitglied" bekommt sie nicht mehr angeboten. Ein früher
  # gespeichertes Recht gilt trotzdem weiter (Role#allowed_permissions liest die gespeicherte Liste, setable_permissions wirkt
  # nur auf die Rollenmaske): der Admin muss die Haken selbst entfernen.
  def test_F24_gespeichertes_recht_der_nichtmitglieder_rolle_bleibt_wirksam
    Role.non_member.add_permission!(PERM_TASKS)
    assert_not_includes Role.non_member.setable_permissions.map(&:name), PERM_TASKS, 'wird in der Rolle nicht mehr angeboten'
    assert Role.non_member.reload.has_permission?(PERM_TASKS), 'gespeichert'
    assert Role.non_member.allowed_to?(PERM_TASKS), 'Role#allowed_to?'
    assert mc_outsider.allowed_to?(PERM_TASKS, @main), 'User#allowed_to?'
    mc_get(:tasks, user: mc_outsider)
    assert_response :success
    mc_get(:tasks, @closed, user: mc_outsider)
    assert_response :success, 'auch im geschlossenen Projekt'
  end

  def test_F24_nichtmitglied_im_nicht_oeffentlichen_projekt_403_auch_mit_nichtmitglieder_recht
    Role.non_member.add_permission!(PERM_TASKS)
    mc_get(:tasks, @hidden, user: mc_outsider)
    assert_response :forbidden
  end

  def test_F24_admin_sieht_alle_drei_seiten
    ALL_PAGES.each do |page|
      mc_get(page, user: @mc_admin)
      assert_response :success, "Seite #{page}"
    end
  end

  # F25 ----------------------------------------------------------------------

  def test_F25_anonym_wird_auf_die_anmeldung_geleitet
    ALL_PAGES.each do |page|
      mc_get(page)
      assert_response :redirect, "Seite #{page}"
      assert_match(%r{\Ahttp://www\.example\.com/login\?back_url=}, response.location)
      back = CGI.unescape(response.location.split('back_url=', 2).last)
      assert_equal "http://www.example.com#{mc_path(page)}", back
    end
  end

  def test_F25_anonym_bei_pflichtanmeldung_ebenfalls_umgeleitet
    old = Setting.login_required
    Setting.login_required = '1'
    begin
      mc_get(:tasks)
      assert_response :redirect
      assert_match(%r{/login}, response.location)
    ensure
      Setting.login_required = old
    end
  end

  def test_F25_anonymenrolle_mit_recht_zeigt_seite_im_oeffentlichen_projekt
    Role.anonymous.add_permission!(PERM_TASKS)
    mc_get(:tasks)
    assert_response :success
    assert_select 'h2', text: /Tasks by Statuses/
    # andere Seiten bleiben gesperrt: Anonymen wird zur Anmeldung umgeleitet
    mc_get(:time)
    assert_response :redirect
  end

  def test_F25_gespeichertes_recht_der_anonymenrolle_bleibt_wirksam
    # Q20: `require: :member` nimmt die Rechte aus der Rollenmaske von "Anonym", ein gespeichertes Recht gilt weiter
    Role.anonymous.add_permission!(PERM_TASKS)
    assert_not_includes Role.anonymous.setable_permissions.map(&:name), PERM_TASKS
    assert Role.anonymous.allowed_to?(PERM_TASKS)
    mc_get(:tasks)
    assert_response :success
    mc_get(:tasks, @closed)
    assert_response :success, 'auch im geschlossenen Projekt'
  end

  def test_F25_anonymenrolle_mit_recht_nicht_im_nicht_oeffentlichen_projekt
    Role.anonymous.add_permission!(PERM_TASKS)
    mc_get(:tasks, @hidden)
    assert_response :redirect
    assert_match(%r{/login}, response.location)
  end
end
