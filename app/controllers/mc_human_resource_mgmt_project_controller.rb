class McHumanResourceMgmtProjectController < ApplicationController
  # Remove unloadable
  layout 'base'
  before_action :find_project, :authorize
  menu_item :redmine_monitoring_controlling
  
  def index    
    #tool instance
    tool = McTools.new
    
    # Hauptprojekt: @project kommt aus find_project (ID oder Kennung)
    #get projects and sub projects (Unterprojekte nur, wenn der Benutzer dort das Seitenrecht hat)
    projectIds = tool.return_id_list(@project.id, :view_mc_human_resource_mgmt_project)
    stringSqlProjectsSubProjects = projectIds.join(', ')
    
    # total issues from the project and subprojects
    @totalIssues = Issue.where(:project_id => projectIds).count

    @statusesByAssigneds = Issue.find_by_sql("select assigned_to_id, (select firstname from users where id = assigned_to_id) as assigned_first_name, (select lastname from users where id = assigned_to_id) as assigned_last_name,
                                              issue_statuses.id, issue_statuses.name, 
                                         	    (select COUNT(1) 
                                               from issues i 
                                               where i.project_id in (#{stringSqlProjectsSubProjects})
                                               and ((i.assigned_to_id = issues.assigned_to_id and i.assigned_to_id is not null)or(i.assigned_to_id is null and issues.assigned_to_id is null)) and i.status_id = issue_statuses.id) as totalassignedbystatuses
                                               from issues, issue_statuses  
                                               where project_id in (#{stringSqlProjectsSubProjects}) 
                                               group by assigned_to_id, assigned_first_name, assigned_last_name, issue_statuses.id, issue_statuses.name
                                               order by 2,3;")  || nil  
  end

  private
  def find_project
    @project = Project.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end


end