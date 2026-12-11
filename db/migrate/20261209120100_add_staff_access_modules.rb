# frozen_string_literal: true

# The access modules and each existing role's starting level on them, from the
# agreed access grid (docs/staff-access-control-plan.md): admin starts as a
# Super User, mps as an Admin, hr as an Executive, finance as a read-only
# Executive who works on payments, management as a read-only Admin, developer
# at the top of every module. Listed here as they were on this date, so later
# changes to AccessModule::SYSTEM_MODULES do not rewrite history. A role that
# already has levels keeps them.
class AddStaffAccessModules < ActiveRecord::Migration[8.1]
  MODULES = {
    dashboard: %w[read manage],
    campaigns: %w[read write delete manage],
    staff_users: %w[read write manage],
    team_assignments: %w[read write manage],
    candidates: %w[read write delete manage],
    candidate_import: %w[read write manage],
    identity_fields: %w[read write manage],
    workflow_status: %w[read write manage],
    workflow_corrections: %w[read write manage],
    documents: %w[read write manage],
    document_approval: %w[read write manage],
    bulk_downloads: %w[read write delete manage],
    payments: %w[read write manage],
    calls_and_sms: %w[write manage],
    bulk_communications: %w[read write manage],
    global_announcements: %w[read write manage],
    communication_history: %w[read write manage],
    reports: %w[read manage],
    audit_log: %w[read],
    settings: %w[read write manage],
    reference_data: %w[read write delete manage],
    system_logs: %w[read manage]
  }.freeze

  EVERY_MANAGED_MODULE = %w[
    dashboard campaigns staff_users team_assignments candidates candidate_import identity_fields
    workflow_status workflow_corrections documents document_approval bulk_downloads payments calls_and_sms
    bulk_communications global_announcements communication_history reports settings reference_data
  ].freeze

  ROLE_LEVELS = {
    admin: { manage: EVERY_MANAGED_MODULE, read: %w[audit_log system_logs] },
    developer: { manage: EVERY_MANAGED_MODULE + %w[system_logs], read: %w[audit_log] },
    mps: {
      read: %w[dashboard staff_users payments reports audit_log],
      write: %w[
        campaigns team_assignments candidates candidate_import identity_fields workflow_status documents
        document_approval bulk_downloads calls_and_sms bulk_communications communication_history
      ]
    },
    hr: {
      read: %w[dashboard campaigns identity_fields reports],
      write: %w[candidates workflow_status documents communication_history]
    },
    finance: {
      read: %w[dashboard campaigns candidates identity_fields workflow_status documents communication_history reports],
      write: %w[payments]
    },
    management: {
      read: %w[
        dashboard campaigns staff_users team_assignments candidates candidate_import identity_fields
        workflow_status documents document_approval bulk_downloads payments bulk_communications
        communication_history reports audit_log
      ]
    }
  }.freeze

  def up
    MODULES.each_with_index { |(code, allowed_levels), index| insert_module(code, allowed_levels, index + 1) }
    ROLE_LEVELS.each do |role_code, levels|
      next if role_has_levels?(role_code)

      levels.each { |level, module_codes| module_codes.each { |code| grant(role_code, code, level) } }
    end
  end

  def down
    codes = MODULES.keys.map { |code| connection.quote(code.to_s) }.join(', ')
    modules = "SELECT id FROM access_modules WHERE code IN (#{codes})"
    execute "DELETE FROM user_module_levels WHERE access_module_id IN (#{modules})"
    execute "DELETE FROM role_module_levels WHERE access_module_id IN (#{modules})"
    execute "DELETE FROM access_modules WHERE code IN (#{codes})"
  end

  private

  def insert_module(code, allowed_levels, position)
    levels = allowed_levels.map { |level| connection.quote(level) }.join(', ')
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      VALUES (#{connection.quote(code.to_s)}, #{position}, ARRAY[#{levels}]::varchar[], TRUE, TRUE, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
  end

  def role_has_levels?(role_code)
    connection.select_value(<<~SQL.squish).present?
      SELECT 1 FROM role_module_levels
      JOIN roles ON roles.id = role_module_levels.role_id
      WHERE roles.code = #{connection.quote(role_code.to_s)}
      LIMIT 1
    SQL
  end

  def grant(role_code, module_code, level)
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT roles.id, access_modules.id, #{connection.quote(level.to_s)}, NOW(), NOW()
      FROM roles CROSS JOIN access_modules
      WHERE roles.code = #{connection.quote(role_code.to_s)} AND access_modules.code = #{connection.quote(module_code)}
      ON CONFLICT (role_id, access_module_id) DO NOTHING
    SQL
  end
end
