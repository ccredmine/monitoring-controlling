# frozen_string_literal: true

class HomeMonitoringControllingProjectController < ApplicationController
  # Remove unloadable as it's no longer needed in modern Rails
  layout 'base'
  before_action :find_project, :authorize
  menu_item :redmine_monitoring_controlling

  # Zeilen der Auswertungen (gleiche Feldnamen wie bisher, die Ansichten lesen sie unveraendert)
  CategoryRow = Struct.new(:name, :position, :totalbycategory, :totaldone, :totalundone)
  ManagementRow = Struct.new(:id, :typemanagement, :totalissues)
  OverdueRow = Struct.new(:id, :typeissue, :totalissuedelayed)

  def index
    # tool instance
    tool = McTools.new

    # Hauptprojekt: @project kommt aus find_project (ID oder Kennung)
    # get projects and sub projects (Unterprojekte nur, wenn der Benutzer dort das Seitenrecht hat)
    project_ids = tool.return_id_list(@project.id, :view_home_monitoring_controlling)

    # Alle Ticketabfragen gehen ueber Redmines Ticketsichtbarkeit (private Tickets, Rolle "eigene Tickets" usw.)
    issues = McTools.visible_issues(User.current).where(project_id: project_ids)
    closed_status = IssueStatus.where(is_closed: true).select(:id)
    open_status = IssueStatus.where(is_closed: false).select(:id)
    today = Date.today

    @projects_subprojects = Project.where(id: project_ids).order(:id).to_a
    @all_project_issues = issues.order(:id).to_a

    # total issues from the project and subprojects
    @totalIssues = issues.count

    # get count of issues by category (nur Tracker, die im Projekt des Tickets aktiviert sind)
    per_tracker = issues.joins('INNER JOIN projects_trackers ON projects_trackers.project_id = issues.project_id ' \
                               'AND projects_trackers.tracker_id = issues.tracker_id')
                        .joins(:tracker)
                        .group('trackers.id', 'trackers.name', 'trackers.position')
                        .order('trackers.position', 'trackers.id').count
    done_by_tracker = issues.where(status_id: closed_status).group(:tracker_id).count
    undone_by_tracker = issues.where(status_id: open_status).group(:tracker_id).count
    @issuesbycategory = per_tracker.map do |(tracker_id, name, position), total|
      CategoryRow.new(name, position, total, done_by_tracker[tracker_id].to_i, undone_by_tracker[tracker_id].to_i)
    end

    # get statuses by main project and subprojects
    if @totalIssues.positive?
      per_status = issues.where('issues.status_id = issue_statuses.id').select('COUNT(1)').to_sql
      @statuses = IssueStatus.select("issue_statuses.*, ((#{per_status}) / #{@totalIssues.to_i}) * 100 AS percent, " \
                                     "(#{per_status}) AS totalissues").order(:id).to_a
    else
      @statuses = nil
    end

    # get management issues by main project
    @managementissues = [
      ManagementRow.new(1, t(:manageable_label), issues.where.not(due_date: nil).count),
      ManagementRow.new(2, t(:unmanageable_label), issues.where(due_date: nil).count)
    ]

    # get overdue issues for char by by project and subprojects
    dated = issues.where.not(due_date: nil)
    @overdueissueschart = [
      OverdueRow.new(1, t(:delivered_label), dated.where('issues.due_date < ?', today).where(status_id: closed_status).count),
      OverdueRow.new(2, t(:overdue_label), dated.where('issues.due_date < ?', today).where(status_id: open_status).count),
      OverdueRow.new(3, t(:tobedelivered_label), dated.where('issues.due_date >= ?', today).where(status_id: open_status).count)
    ]

    # get overdueissues by project and subprojects
    @overdueissues = dated.where('issues.due_date < ?', today).where(status_id: open_status).order(:due_date, :id).to_a

    # get unmanagement issues by main project
    @unmanagementissues = issues.where(due_date: nil).order(:id).to_a
  end

  private

  def find_project
    @project = Project.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end
end
