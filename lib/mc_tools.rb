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
    
  # Plugin-Recht je Seite (Controllername -> Recht); der Fortschrittsbalken im Menue nimmt das Recht der angezeigten Seite
  PAGE_PERMISSIONS = {
    'home_monitoring_controlling_project' => :view_home_monitoring_controlling,
    'mc_time_mgmt_project' => :view_mc_time_mgmt_project,
    'mc_human_resource_mgmt_project' => :view_mc_human_resource_mgmt_project
  }.freeze

  def self.page_permission(controller_name)
    PAGE_PERMISSIONS[controller_name.to_s]
  end

  # return an array of Integer IDs: the project itself (von authorize bereits geprueft) and those of its descendants in which
  # the user has the permission (Redmines Rechtelogik: Mitgliedschaft/Rolle, Sichtbarkeit, Modul monitoring_controlling_project
  # aktiv, Status aktiv; archivierte und geschlossene Projekte fallen heraus). Ohne Recht (nil) bleibt nur das Projekt selbst.
  def return_id_list(id, permission, user = User.current)
    ids = [id.to_i]
    root = Project.find_by(id: id.to_i)
    if root && permission
      ids.concat(root.descendants.where(Project.allowed_to_condition(user, permission)).reorder(:lft).pluck(:id))
    end
    ids
  end

  # return the same IDs as comma separated text for SQL "IN (...)" clauses, e.g. "5, 7, 9"
  # (do NOT use it in Issue.where(project_id: [...]): a text is not an ID list, see return_id_list)
  def return_ids(id, permission, user = User.current)
     return_id_list(id, permission, user).join(', ')
  end

  # return total of tasks with closed flag false
  # done tasks
  def returnTotalOfClosedTasks(project_id, permission, user = User.current)
    countTasks(project_id, true, permission, user)
  end
  # done tasks
  def returnTotalOfOpenTasks(project_id, permission, user = User.current)
    countTasks(project_id, false, permission, user)
  end
  
  private
  #count tasks
  def countTasks(project_id, isClosed, permission, user)
    #get projects and sub projects (die Projekt-ID kommt vom bereits gefundenen @project; Unterprojekte nur mit Recht)
    stringSqlProjectsSubProjects = return_ids(project_id.to_i, permission, user)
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