# frozen_string_literal: true

# Deleting a bulk documents ZIP at once, which is permanent. Existing
# installations grant it only to the developer role; a developer can give it to
# other roles on the Roles screen.
class AddDeleteCandidateDocumentZipsPermission < ActiveRecord::Migration[8.1]
  CODE = 'delete_candidate_document_zips'

  def up
    execute <<~SQL.squish
      INSERT INTO permissions (code, system_defined, active, created_at, updated_at)
      VALUES (#{connection.quote(CODE)}, TRUE, TRUE, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
    grant_to_developer
  end

  def down
    execute <<~SQL.squish
      DELETE FROM role_permissions
      WHERE permission_id IN (SELECT id FROM permissions WHERE code = #{connection.quote(CODE)})
    SQL
    execute "DELETE FROM permissions WHERE code = #{connection.quote(CODE)}"
  end

  private

  def grant_to_developer
    execute <<~SQL.squish
      INSERT INTO role_permissions (role_id, permission_id, created_at, updated_at)
      SELECT roles.id, permissions.id, NOW(), NOW()
      FROM roles CROSS JOIN permissions
      WHERE roles.code = 'developer' AND permissions.code = #{connection.quote(CODE)}
      ON CONFLICT (role_id, permission_id) DO NOTHING
    SQL
  end
end
