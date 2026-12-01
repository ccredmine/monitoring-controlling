# frozen_string_literal: true

class McTimeMgmtProjectController < ApplicationController
  # Remove unloadable
  layout 'base'
  before_action :find_project, :authorize
  menu_item :redmine_monitoring_controlling

  # Zeilen der Auswertungen (gleiche Feldnamen wie bisher, die Ansichten lesen sie unveraendert)
  DueRow = Struct.new(:due_date, :estimated_hours, :sumestimatedhours, :sumspenthours)
  VersionRow = Struct.new(:version, :effective_date, :estimated_hours, :sumestimatedhours, :sumspenthours)

  def index
    # tool instance
    tool = McTools.new

    # Hauptprojekt: @project kommt aus find_project (ID oder Kennung)
    # get projects and sub projects (Unterprojekte nur, wenn der Benutzer dort das Seitenrecht hat)
    project_ids = tool.return_id_list(@project.id, :view_mc_time_mgmt_project)

    # Stunden (geplant wie gebucht) nur aus Projekten, in denen der Benutzer Zeitbuchungen sehen darf (view_time_entries, Modul
    # Zeiterfassung aktiv). Darf er es im Hauptprojekt nicht, zeigt die Seite keine Summen, sondern einen Hinweis.
    project_ids = Project.where(id: project_ids).where(McTools.project_condition(User.current, :view_time_entries)).pluck(:id)
    @timeForbidden = project_ids.exclude?(@project.id)
    project_ids = [] if @timeForbidden

    # Alle Ticketabfragen gehen ueber Redmines Ticketsichtbarkeit (private Tickets, Rolle "eigene Tickets" usw.)
    issues = McTools.visible_issues(User.current).where(project_id: project_ids)

    # total issues from the project and subprojects
    @totalIssues = issues.count

    # je Faelligkeitsdatum: geplante Stunden der Tickets ohne Elternticket, kumuliert bis zum Datum, und gebuchte Stunden bis zum Datum
    estimated_by_date = issues.where(parent_id: nil).where.not(due_date: nil)
                              .group(:due_date).order(:due_date).sum(:estimated_hours)
    # (Buchungen ohne Ticket und Buchungen auf sichtbare Tickets; Stunden auf nicht sichtbaren Tickets zaehlen nicht mit)
    # (nur Buchungen, die der Benutzer nach TimeEntry.visible sehen darf, z. B. bei Rolle "nur eigene Zeitbuchungen" die eigenen)
    visible_time_entries = McTools.visible_time_entries(User.current)
    spent_by_day = visible_time_entries.where(project_id: project_ids)
                                       .where('time_entries.issue_id IS NULL OR ' \
                                              "time_entries.issue_id IN (#{issues.select('issues.id').to_sql})")
                                       .group(:spent_on).sum(:hours)
    cumulated = 0.0
    @issuesSpentHours = estimated_by_date.map do |due_date, hours|
      cumulated += hours.to_f
      DueRow.new(due_date, hours, cumulated, spent_by_day.sum { |day, spent| day <= due_date ? spent.to_f : 0.0 })
    end

    # je Zielversion: Tickets ohne Elternticket mit Faelligkeit bis zum Versionsdatum, Buchungen auf sichtbare Tickets der Version
    with_version = issues.joins(:fixed_version)
    estimated_by_version = with_version.where(parent_id: nil).where('issues.due_date <= versions.effective_date')
                                       .group('versions.id').sum(:estimated_hours)
    spent_by_version = with_version.joins(:time_entries)
                                   .where('time_entries.project_id = issues.project_id')
                                   .where("time_entries.id IN (#{visible_time_entries.select('time_entries.id').to_sql})")
                                   .where('time_entries.spent_on <= versions.effective_date')
                                   .group('versions.id').sum('time_entries.hours')
    @spentHoursByVersion = Version.where(id: estimated_by_version.keys).order(:effective_date, :id).map do |version|
      VersionRow.new(version.name, version.effective_date, estimated_by_version[version.id],
                     estimated_by_version[version.id], spent_by_version[version.id])
    end
  end

  private

  def find_project
    @project = Project.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end
end
