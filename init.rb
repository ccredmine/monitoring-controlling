# frozen_string_literal: true

require 'redmine'

# Namensraum und VERSION (einzige Quelle der Version)
require_relative 'lib/redmine_monitoring_controlling'

Redmine::Plugin.register :redmine_monitoring_controlling do
  name 'Redmine (Monitoring & Controlling | Monitoramento & Controle)'
  author 'Alexander Monteiro'
  author_url 'https://github.com/leanderkretschmer'
  description 'Este plugin foi criado para auxiliar no Monitoramento e Controle dos projetos no redmine através de uma ' \
              "visualização gráfica das tarefas e sua execução.\n\n               " \
              'This plugin is a graphic tool to Monitoring and Controlling projects on redmine.'
  version RedmineMonitoringControlling::VERSION
  url 'https://github.com/ccredmine/monitoring-controlling.git'
  requires_redmine version_or_higher: '6.1.0'

  # Settings page of plugin
  # settings :default => {'redmine_monitoring_controlling_setting' => 'value', 'foo'=>'bar'},
  #          :partial => 'settings/redmine_monitoring_controlling_settings'

  project_module :monitoring_controlling_project do
    permission :view_home_monitoring_controlling, { home_monitoring_controlling_project: [:index] },
               require: :member, read: true
    permission :view_mc_time_mgmt_project, { mc_time_mgmt_project: [:index] }, require: :member, read: true
    permission :view_mc_human_resource_mgmt_project, { mc_human_resource_mgmt_project: [:index] }, require: :member, read: true
  end

  menu :project_menu, :redmine_monitoring_controlling, { controller: 'home_monitoring_controlling_project', action: 'index' },
       caption: :monitoring_controlling_title
end
