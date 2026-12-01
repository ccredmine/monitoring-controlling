# frozen_string_literal: true

class McHumanResourceMgmtProjectController < ApplicationController
  # Remove unloadable
  layout 'base'
  before_action :find_project, :authorize
  menu_item :redmine_monitoring_controlling

  # Eine Zeile je Bearbeiter und Status (gleiche Feldnamen wie bisher, die Ansicht liest sie unveraendert)
  AssigneeRow = Struct.new(:assigned_to_id, :assigned_first_name, :assigned_last_name, :id, :name, :totalassignedbystatuses)

  def index
    # tool instance
    tool = McTools.new

    # Hauptprojekt: @project kommt aus find_project (ID oder Kennung)
    # get projects and sub projects (Unterprojekte nur, wenn der Benutzer dort das Seitenrecht hat)
    project_ids = tool.return_id_list(@project.id, :view_mc_human_resource_mgmt_project)

    # Alle Ticketabfragen gehen ueber Redmines Ticketsichtbarkeit (private Tickets, Rolle "eigene Tickets" usw.)
    issues = McTools.visible_issues(User.current).where(project_id: project_ids)

    # Je Bearbeiter (nicht zugewiesen zuerst, dann nach Vor- und Nachname) und je Status die Zahl der sichtbaren Tickets.
    # Bearbeiter erscheinen nur, wenn der Benutzer sie nach Principal.visible sehen darf (Rolle "Benutzer sichtbar": alle oder
    # nur Mitglieder sichtbarer Projekte; gesperrte Konten sieht nur der Administrator). Tickets anderer Bearbeiter fliessen
    # weder in Saeulen und Balken noch in "unassigned" ein ("unassigned" nur fuer wirklich nicht zugewiesene Tickets).
    counts = issues.group(:assigned_to_id, :status_id).count
    assignee_ids = counts.keys.filter_map(&:first).uniq
    assignees = Principal.visible(User.current).where(id: assignee_ids).order(:firstname, :lastname, :id).index_by(&:id)
    counts = counts.select { |(assigned_to_id, _status_id), _count| assigned_to_id.nil? || assignees.key?(assigned_to_id) }

    # total issues from the project and subprojects (nur die gezaehlten: ohne Tickets nicht sichtbarer Bearbeiter)
    @totalIssues = counts.values.sum

    ordered_ids = (counts.keys.any? { |(assigned_to_id, _status_id)| assigned_to_id.nil? } ? [nil] : []) + assignees.keys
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
