# frozen_string_literal: true

# Staff accounts get a name, so every "who did it" in the app can say
# "Adil (Developer)" instead of only the role. Nullable: existing accounts have
# none until a developer or the person themselves fills it in.
#
# The audit log becomes developer-only (client decision): `view_audit_events`
# is taken away from every other role and given to the developer role.
class AddNameToUsersAndRestrictAuditLog < ActiveRecord::Migration[8.1]
  PERMISSION = 'view_audit_events'

  def up
    add_column :users, :name, :string, limit: 100
    revoke_from_other_roles
    grant_to_developer
  end

  # The removed grants are not restored: which roles had them is not known here.
  def down
    remove_column :users, :name
  end

  private

  def revoke_from_other_roles
    execute <<~SQL.squish
      DELETE FROM role_permissions
      WHERE permission_id IN (SELECT id FROM permissions WHERE code = #{connection.quote(PERMISSION)})
        AND role_id IN (SELECT id FROM roles WHERE code <> 'developer')
    SQL
  end

  def grant_to_developer
    execute <<~SQL.squish
      INSERT INTO role_permissions (role_id, permission_id, created_at, updated_at)
      SELECT roles.id, permissions.id, NOW(), NOW()
      FROM roles CROSS JOIN permissions
      WHERE roles.code = 'developer' AND permissions.code = #{connection.quote(PERMISSION)}
      ON CONFLICT (role_id, permission_id) DO NOTHING
    SQL
  end
end
