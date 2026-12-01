class McTools
  # This class holds useful functions
  # user on Monitoring & Controlling plugin

  # Text fuer ein Highcharts-Diagramm (Titel, Achsen-, Reihen- und Punktnamen): Highcharts 2.2.5 wertet <...> als Auszeichnung aus
  # und macht aus <a href="javascript:..."> einen anklickbaren Link (onclick am Text). "<" und ">" gehen daher als &lt; und &gt;
  # hinein; Highcharts setzt sie im SVG-Text wieder als Zeichen ein. Die Bibliothek sucht href="..." und style="..." aber im
  # noch nicht umgewandelten Text; deshalb steht vor jedem Anfuehrungszeichen ein unsichtbares Leerzeichen (U+200B), das die
  # Muster bricht. Der Name erscheint gezeichnet wie gespeichert. Gedacht fuer Namen aus der Datenbank (Projekt, Status,
  # Tracker, Bearbeiter, Version), danach .to_json und json_escape fuer den Skriptblock.
  def self.chart_text(text)
    text.to_s.gsub('<', '&lt;').gsub('>', '&gt;').gsub('"', "\u200B\"")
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