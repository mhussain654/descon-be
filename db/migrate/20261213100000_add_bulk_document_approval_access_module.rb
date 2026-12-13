# frozen_string_literal: true

# "Approve N candidates" gets its own access module, listed straight after
# Document approval, so approving one candidate can stay with Business Unit
# Admins while approving a whole list starts with Super Users (and developers)
# only. A developer hands it to other tiers or people on the access pages.
class AddBulkDocumentApprovalAccessModule < ActiveRecord::Migration[8.1]
  MODULE_CODE = 'bulk_document_approval'
  AFTER_MODULE_CODE = 'document_approval'
  ALLOWED_LEVELS = %w[write].freeze
  ROLE_CODES = %w[developer super_user].freeze
  PERMISSION_CODE = 'bulk_approve_candidate_documents'

  def up
    insert_permission
    return if select_value("SELECT 1 FROM access_modules WHERE code = #{quote(MODULE_CODE)}")

    insert_module
    grant_roles
  end

  def down
    module_ids = "SELECT id FROM access_modules WHERE code = #{quote(MODULE_CODE)}"
    execute "DELETE FROM user_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM role_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM access_modules WHERE code = #{quote(MODULE_CODE)}"
    permission_ids = "SELECT id FROM permissions WHERE code = #{quote(PERMISSION_CODE)}"
    execute "DELETE FROM role_permissions WHERE permission_id IN (#{permission_ids})"
    execute "DELETE FROM permissions WHERE code = #{quote(PERMISSION_CODE)}"
  end

  private

  def quote(value) = connection.quote(value)

  def quoted_list(values) = values.map { |value| quote(value) }.join(', ')

  def insert_permission
    execute <<~SQL.squish
      INSERT INTO permissions (code, system_defined, active, created_at, updated_at)
      VALUES (#{quote(PERMISSION_CODE)}, TRUE, TRUE, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
  end

  def insert_module
    position = select_value(<<~SQL.squish).to_i
      SELECT COALESCE((SELECT position FROM access_modules WHERE code = #{quote(AFTER_MODULE_CODE)}),
                      (SELECT MAX(position) FROM access_modules), 0) + 1
    SQL
    execute "UPDATE access_modules SET position = position + 1 WHERE position >= #{position}"
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      VALUES (#{quote(MODULE_CODE)}, #{position}, ARRAY[#{quoted_list(ALLOWED_LEVELS)}]::varchar[], TRUE, TRUE,
              NOW(), NOW())
    SQL
  end

  def grant_roles
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT roles.id, access_modules.id, 'write', NOW(), NOW()
      FROM roles CROSS JOIN access_modules
      WHERE roles.code IN (#{quoted_list(ROLE_CODES)}) AND access_modules.code = #{quote(MODULE_CODE)}
      ON CONFLICT (role_id, access_module_id) DO NOTHING
    SQL
  end
end
