class McHumanResourceMgmtProjectController < ApplicationController
  # Remove unloadable
  layout 'base'
  before_action :find_project, :authorize
  menu_item :redmine_monitoring_controlling

  # Eine Zeile je Bearbeiter und Status (gleiche Feldnamen wie bisher, die Ansicht liest sie unveraendert)
  AssigneeRow = Struct.new(:assigned_to_id, :assigned_first_name, :assigned_last_name, :id, :name, :totalassignedbystatuses)

  def index
    #tool instance
    tool = McTools.new

    # Hauptprojekt: @project kommt aus find_project (ID oder Kennung)
    #get projects and sub projects (Unterprojekte nur, wenn der Benutzer dort das Seitenrecht hat)
    projectIds = tool.return_id_list(@project.id, :view_mc_human_resource_mgmt_project)

    # Alle Ticketabfragen gehen ueber Redmines Ticketsichtbarkeit (private Tickets, Rolle "eigene Tickets" usw.)
    issues = Issue.visible(User.current).where(project_id: projectIds)

    # total issues from the project and subprojects
    @totalIssues = issues.count

    # Je Bearbeiter (nicht zugewiesen zuerst, dann nach Vor- und Nachname) und je Status die Zahl der sichtbaren Tickets
    counts = issues.group(:assigned_to_id, :status_id).count
    assignee_ids = counts.keys.map(&:first).uniq
    assignees = Principal.where(id: assignee_ids.compact).order(:firstname, :lastname, :id).index_by(&:id)
    ordered_ids = (assignee_ids.include?(nil) ? [nil] : []) + assignees.keys + (assignee_ids.compact - assignees.keys)
    statuses = IssueStatus.order(:id).to_a
    @statusesByAssigneds = ordered_ids.flat_map do |assigned_to_id|
      assignee = assignees[assigned_to_id]
      statuses.map do |status|
        AssigneeRow.new(assigned_to_id, assignee&.firstname, assignee&.lastname, status.id, status.name,
                        counts[[assigned_to_id, status.id]].to_i)
      end
    end
  end

  private
  def find_project
    @project = Project.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end


end
