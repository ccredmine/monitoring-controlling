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
end
