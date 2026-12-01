# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Version: eine Quelle (RedmineMonitoringControlling::VERSION), dieselbe Nummer in der Registrierung,
# im Kopf von update-change.md und in der README (standards/code.md Abschnitte 13 und 14).
class McVersionTest < McUnitTest
  PLUGIN_DIR = File.expand_path('../..', __dir__)
  SEMVER = /\A\d+\.\d+\.\d+\z/

  def test_version_ist_semver
    assert_match SEMVER, RedmineMonitoringControlling::VERSION
    assert_predicate RedmineMonitoringControlling::VERSION, :frozen?
  end

  def test_plugin_ist_mit_der_version_registriert
    assert Redmine::Plugin.registered_plugins.key?(:redmine_monitoring_controlling)
    assert_equal RedmineMonitoringControlling::VERSION, Redmine::Plugin.find(:redmine_monitoring_controlling).version
  end

  def test_update_change_traegt_dieselbe_version_im_kopf
    text = File.read(File.join(PLUGIN_DIR, 'update-change.md'))
    head = text[/\A---\n(.*?)\n---\n/m, 1]
    assert_not_nil head, 'update-change.md braucht einen Kopf zwischen zwei ---'
    assert_match(/^title: ".+"$/, head)
    assert_equal RedmineMonitoringControlling::VERSION, head[/^version: "([^"]+)"$/, 1]
  end

  def test_readme_nennt_dieselbe_version
    readme = File.read(File.join(PLUGIN_DIR, 'README.md'))
    assert_equal RedmineMonitoringControlling::VERSION, readme[/Version: `([^`]+)`/, 1]
  end

  def test_alte_readme_ist_ersetzt
    assert_not File.exist?(File.join(PLUGIN_DIR, 'README.rdoc'))
  end
end
