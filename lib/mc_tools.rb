# frozen_string_literal: true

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
    'mc_time_mgmt_project'                => :view_mc_time_mgmt_project,
    'mc_human_resource_mgmt_project'      => :view_mc_human_resource_mgmt_project
  }.freeze

  def self.page_permission(controller_name)
    PAGE_PERMISSIONS[controller_name.to_s]
  end

  # Plugin-Rechte aller drei Seiten: der Fortschrittsbalken im Menue ist auf allen Seiten gleich und zaehlt ein Unterprojekt, wenn
  # der Benutzer dort mindestens eine der drei Seiten sehen darf
  def self.menu_permissions
    PAGE_PERMISSIONS.values
  end

  # SQL-Bedingung fuer Projekte (Tabelle projects), in denen der Benutzer das Recht (oder eines der Rechte) hat. Redmines
  # Rechtelogik (Project.allowed_to_condition), jedoch ohne die beiden Nebenbedingungen, die mit dem Recht nichts zu tun haben:
  # Das Projektmodul des Plugins muss im Projekt nicht eingeschaltet sein (massgeblich ist das Modul am aufgerufenen Projekt,
  # das authorize prueft), und archivierte Projekte zaehlen mit (siehe include_archived). Geschlossene Projekte zaehlen mit
  # (die Rechte sind read).
  def self.project_condition(user, permissions, skip_module: false)
    rights_user = RightsUser.new(user)
    conditions = Array(permissions).map do |permission|
      include_archived(Project.allowed_to_condition(rights_user, permission, skip_pre_condition: skip_module), permission)
    end
    conditions.empty? ? '1=0' : "(#{conditions.join(' OR ')})"
  end

  # Tickets, die der Benutzer nach Redmines Ticketsichtbarkeit sehen darf (wie Issue.visible), auch in archivierten Projekten
  def self.visible_issues(user = User.current)
    Issue.joins(:project).where(include_archived(Issue.visible_condition(RightsUser.new(user)), :view_issues))
  end

  # Zeitbuchungen, die der Benutzer nach Redmines Regeln sehen darf (wie TimeEntry.visible), auch in archivierten Projekten
  def self.visible_time_entries(user = User.current)
    TimeEntry.joins(:project).where(include_archived(TimeEntry.visible_condition(RightsUser.new(user)), :view_time_entries))
  end

  # Redmines Bedingung laesst bei Lese-Rechten Projekte mit Status aktiv und geschlossen zu; hier kommt archiviert dazu.
  # Findet sich die erwartete Zeile nicht (andere Redmine-Version), bleibt die Bedingung unveraendert: archivierte Projekte
  # fallen dann heraus (sicherer Fall).
  def self.include_archived(sql, permission)
    return sql unless Redmine::AccessControl.permission(permission)&.read?

    table = Project.table_name
    sql.sub("#{table}.status IN (#{Project::STATUS_ACTIVE}, #{Project::STATUS_CLOSED})",
            "#{table}.status IN (#{Project::STATUS_ACTIVE}, #{Project::STATUS_CLOSED}, #{Project::STATUS_ARCHIVED})")
  end

  # return an array of Integer IDs: the project itself (von authorize bereits geprueft) and those of its descendants in which
  # the user has the permission (Mitgliedschaft/Rolle, Sichtbarkeit, Status aktiv, geschlossen oder archiviert); Unterprojekte
  # ohne das Projektmodul des Plugins zaehlen mit. Ohne Recht (nil) bleibt nur das Projekt selbst.
  # permission: ein Recht oder eine Liste von Rechten (ein Recht aus der Liste genuegt)
  def return_id_list(id, permission, user = User.current)
    ids = [id.to_i]
    root = Project.find_by(id: id.to_i)
    if root && permission.present?
      condition = self.class.project_condition(user, permission, skip_module: true)
      ids.concat(root.descendants.where(condition).reorder(:lft).pluck(:id))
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

  # count tasks
  def countTasks(project_id, closed, permission, user)
    # get projects and sub projects (die Projekt-ID kommt vom bereits gefundenen @project; Unterprojekte nur mit Recht)
    # und nur Tickets, die der Benutzer nach Redmines Ticketsichtbarkeit sehen darf
    self.class.visible_issues(user)
        .where(project_id: return_id_list(project_id.to_i, permission, user))
        .where(status_id: IssueStatus.where(is_closed: closed).select(:id))
        .count
  end
end
