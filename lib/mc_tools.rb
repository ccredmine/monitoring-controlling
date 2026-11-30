class McTools
  # This class holds useful functions
  # user on Monitoring & Controlling plugin
  
  # return the plugin folder instalation
  def returnPluginFolderName
    if Rails.version.to_f >= 3.0
      File.dirname(__FILE__).gsub(File.join(Rails.root.to_s,'plugins'),'').split('/')[1] 
    else
      File.dirname(__FILE__).gsub(File.join(Rails.root.to_s,'vendor','plugins'),'').split('/')[1] 	
    end
  end
  
  # return subprojects ID
  def subProjects(id)
     Project.find_by_sql("select * from projects where parent_id = #{id.to_i}")
  end
    
  # return an array of Integer IDs: the project and all its subprojects (depth first, via parent_id)
  def return_id_list(id)
     ids = [id]
     subProjects(id).each do |project|
      ids.concat(return_id_list(project.id))
     end
     ids
  end

  # return the same IDs as comma separated text for SQL "IN (...)" clauses, e.g. "5, 7, 9"
  # (do NOT use it in Issue.where(project_id: [...]): a text is not an ID list, see return_id_list)
  def return_ids(id)
     return_id_list(id).join(', ')
  end

  # return total of tasks with closed flag false
  # done tasks
  def returnTotalOfClosedTasks(project_id)
    countTasks(project_id, true)
  end  
  # done tasks
  def returnTotalOfOpenTasks(project_id)
    countTasks(project_id, false)
  end
  
  private
  #count tasks
  def countTasks(project_id, isClosed)
    #get projects and sub projects (die Projekt-ID kommt vom bereits gefundenen @project)
    stringSqlProjectsSubProjects = return_ids(project_id.to_i)
    total = 0
    Issue.find_by_sql(["select count(1) as totalclosedissue
                        from issues
                        where project_id in (#{stringSqlProjectsSubProjects})
                        and status_id in (select id from issue_statuses where is_closed = ?)",isClosed]).each do |t|
     
      total = t.totalclosedissue.to_i
    end
            
    total
  end
  
end