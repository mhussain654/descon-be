# frozen_string_literal: true

# The Bulk stage update page (docs/bulk-stage-update-plan.md): one access
# module, listed straight after Workflow status, and its two permission codes.
# Only the developer role gets it, at write, the top level the module offers.
# A developer hands it to other tiers or people on the access pages.
class AddBulkStageUpdatesAccessModule < ActiveRecord::Migration[8.1]
  MODULE_CODE = 'bulk_stage_updates'
  AFTER_MODULE_CODE = 'workflow_status'
  ALLOWED_LEVELS = %w[read write].freeze
  DEVELOPER_LEVEL = 'write'
  PERMISSION_CODES = %w[view_bulk_stage_updates bulk_update_workflow_stage].freeze

  def up
    insert_permissions
    return if select_value("SELECT 1 FROM access_modules WHERE code = #{quote(MODULE_CODE)}")

    insert_module
    grant_developer
  end

  def down
    module_ids = "SELECT id FROM access_modules WHERE code = #{quote(MODULE_CODE)}"
    execute "DELETE FROM user_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM role_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM access_modules WHERE code = #{quote(MODULE_CODE)}"
    permission_ids = "SELECT id FROM permissions WHERE code IN (#{quoted_permission_codes})"
    execute "DELETE FROM role_permissions WHERE permission_id IN (#{permission_ids})"
    execute "DELETE FROM permissions WHERE code IN (#{quoted_permission_codes})"
  end

  private

  def quote(value) = connection.quote(value)

  def quoted_permission_codes = PERMISSION_CODES.map { |code| quote(code) }.join(', ')

  def insert_permissions
    values = PERMISSION_CODES.map { |code| "(#{quote(code)}, TRUE, TRUE, NOW(), NOW())" }.join(', ')
    execute <<~SQL.squish
      INSERT INTO permissions (code, system_defined, active, created_at, updated_at)
      VALUES #{values}
      ON CONFLICT (code) DO NOTHING
    SQL
  end

  def insert_module
    position = select_value(<<~SQL.squish).to_i
      SELECT COALESCE((SELECT position FROM access_modules WHERE code = #{quote(AFTER_MODULE_CODE)}),
                      (SELECT MAX(position) FROM access_modules), 0) + 1
    SQL
    levels = ALLOWED_LEVELS.map { |level| quote(level) }.join(', ')
    execute "UPDATE access_modules SET position = position + 1 WHERE position >= #{position}"
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      VALUES (#{quote(MODULE_CODE)}, #{position}, ARRAY[#{levels}]::varchar[], TRUE, TRUE, NOW(), NOW())
    SQL
  end

  def grant_developer
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT roles.id, access_modules.id, #{quote(DEVELOPER_LEVEL)}, NOW(), NOW()
      FROM roles CROSS JOIN access_modules
      WHERE roles.code = 'developer' AND access_modules.code = #{quote(MODULE_CODE)}
      ON CONFLICT (role_id, access_module_id) DO NOTHING
    SQL
  end
end
