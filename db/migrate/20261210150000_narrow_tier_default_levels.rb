# frozen_string_literal: true

# The default levels the developer settled on 2026-12-10: Super Users no
# longer start with calls and SMS, contact SMS, app notifications, the audit
# log, reference data or system logs; Business Unit Admins no longer start
# with calls and SMS. Levels set for one person are left alone, and a
# developer can give any of these back on the Default levels tab.
class NarrowTierDefaultLevels < ActiveRecord::Migration[8.1]
  REMOVED = {
    'super_user' => %w[calls_and_sms contact_sms global_announcements audit_log reference_data system_logs],
    'business_unit_admin' => %w[calls_and_sms]
  }.freeze

  # What each tier held on those modules before, for `down`.
  PREVIOUS = {
    'super_user' => { 'calls_and_sms' => 'manage', 'contact_sms' => 'manage', 'global_announcements' => 'manage',
                      'audit_log' => 'read', 'reference_data' => 'manage', 'system_logs' => 'read' },
    'business_unit_admin' => { 'calls_and_sms' => 'write' }
  }.freeze

  def up
    REMOVED.each do |role_code, module_codes|
      execute <<~SQL.squish
        DELETE FROM role_module_levels
        USING roles, access_modules
        WHERE roles.id = role_module_levels.role_id AND access_modules.id = role_module_levels.access_module_id
          AND roles.code = #{quote(role_code)} AND access_modules.code IN (#{module_codes.map { |code| quote(code) }.join(', ')})
      SQL
    end
  end

  def down
    PREVIOUS.each do |role_code, levels|
      levels.each do |module_code, level|
        execute <<~SQL.squish
          INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
          SELECT roles.id, access_modules.id, #{quote(level)}, NOW(), NOW()
          FROM roles CROSS JOIN access_modules
          WHERE roles.code = #{quote(role_code)} AND access_modules.code = #{quote(module_code)}
          ON CONFLICT (role_id, access_module_id) DO NOTHING
        SQL
      end
    end
  end

  private

  def quote(value) = connection.quote(value)
end
