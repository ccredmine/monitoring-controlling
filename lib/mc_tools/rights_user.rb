# frozen_string_literal: true

class McTools
  # Der Benutzer fuer die Rechtepruefung der Auswertungen: wie der Benutzer selbst, nur dass seine Rollen auch in archivierten
  # Projekten gelten. Redmines User#project_ids_by_role laesst archivierte Projekte aus (kein Recht auf archivierten Projekten);
  # die Auswertung eines Projekts zaehlte aber schon immer die archivierten Unterprojekte mit, deren Tickets der Benutzer vor der
  # Archivierung sehen durfte. Alles andere (Administrator, Nichtmitglied, Rollenrechte, Ticket- und Zeitsichtbarkeit) bleibt
  # Redmines eigene Logik, die mit diesem Benutzer aufgerufen wird.
  class RightsUser < SimpleDelegator
    def project_ids_by_role
      @project_ids_by_role ||= begin
        merged = Hash.new { |_h, _k| [] }
        __getobj__.project_ids_by_role.each { |role, ids| merged[role] = ids.dup }
        archived_project_ids_by_role.each { |role, ids| merged[role] = (merged[role] + ids).uniq }
        merged
      end
    end

    private

    # Wie User#project_ids_by_role (Mitgliedschaften, dazu die Rollen der eingebauten Gruppe bei oeffentlichen Projekten), aber nur
    # fuer archivierte Projekte
    def archived_project_ids_by_role
      user = __getobj__
      group_class = user.anonymous? ? GroupAnonymous.unscoped : GroupNonMember.unscoped
      group_id = group_class.pick(:id)
      rows = Project.unscoped do
        Member.joins(:project, :member_roles)
              .where("#{Project.table_name}.status = ?", Project::STATUS_ARCHIVED)
              .where("#{Member.table_name}.user_id = ? OR (#{Project.table_name}.is_public = ? AND #{Member.table_name}.user_id = ?)",
                     user.id, true, group_id)
              .pluck(:user_id, :role_id, :project_id)
      end
      member_project_ids = user.project_ids
      ids_by_role_id = rows.each_with_object({}) do |(user_id, role_id, project_id), hash|
        next if user_id != user.id && member_project_ids.include?(project_id)

        (hash[role_id] ||= []) << project_id
      end
      Role.where(id: ids_by_role_id.keys).index_with { |role| ids_by_role_id[role.id].uniq }
    end
  end
end
