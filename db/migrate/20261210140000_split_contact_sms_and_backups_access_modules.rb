# frozen_string_literal: true

# Two access modules covered unrelated pages, so each gets split out:
# - contact_sms from bulk_communications: texting the contact book (people who
#   never signed up) is given apart from bulk SMS to candidates.
# - backups from system_logs: downloading database backups is given apart from
#   reading job and sign-in logs.
# Each new module goes straight after its source, and every role and person
# keeps exactly the access they had: a source level that granted the page
# carries over; any other becomes none for a person and no row for a role.
class SplitContactSmsAndBackupsAccessModules < ActiveRecord::Migration[8.1]
  # code => [source code, allowed levels, { source level => new level }]
  SPLITS = {
    'contact_sms' => ['bulk_communications', %w[write manage], { 'write' => 'write', 'manage' => 'manage' }],
    'backups' => ['system_logs', %w[read], { 'read' => 'read', 'manage' => 'read' }]
  }.freeze

  def up
    SPLITS.each do |code, (source_code, allowed_levels, level_map)|
      next if select_value("SELECT 1 FROM access_modules WHERE code = #{quote(code)}")

      insert_module(code, source_code, allowed_levels)
      copy_role_levels(code, source_code, level_map)
      copy_user_levels(code, source_code, level_map)
    end
  end

  def down
    codes = SPLITS.keys.map { |code| quote(code) }.join(', ')
    module_ids = "SELECT id FROM access_modules WHERE code IN (#{codes})"
    execute "DELETE FROM user_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM role_module_levels WHERE access_module_id IN (#{module_ids})"
    execute "DELETE FROM access_modules WHERE code IN (#{codes})"
  end

  private

  def quote(value) = connection.quote(value)

  def insert_module(code, source_code, allowed_levels)
    position = select_value(<<~SQL.squish).to_i
      SELECT COALESCE((SELECT position FROM access_modules WHERE code = #{quote(source_code)}),
                      (SELECT MAX(position) FROM access_modules), 0) + 1
    SQL
    levels = allowed_levels.map { |level| quote(level) }.join(', ')
    execute "UPDATE access_modules SET position = position + 1 WHERE position >= #{position}"
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      VALUES (#{quote(code)}, #{position}, ARRAY[#{levels}]::varchar[], TRUE, TRUE, NOW(), NOW())
    SQL
  end

  def copy_role_levels(code, source_code, level_map)
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT source.role_id, target.id, #{mapped_level(level_map)}, NOW(), NOW()
      #{from_source('role_module_levels', code, source_code)}
      AND source.level IN (#{level_map.keys.map { |level| quote(level) }.join(', ')})
    SQL
  end

  def copy_user_levels(code, source_code, level_map)
    execute <<~SQL.squish
      INSERT INTO user_module_levels (user_id, granted_by_id, access_module_id, level, created_at, updated_at)
      SELECT source.user_id, source.granted_by_id, target.id, #{mapped_level(level_map)}, NOW(), NOW()
      #{from_source('user_module_levels', code, source_code)}
    SQL
  end

  def mapped_level(level_map)
    cases = level_map.map { |from, to| "WHEN #{quote(from)} THEN #{quote(to)}" }.join(' ')
    "CASE source.level #{cases} ELSE 'none' END"
  end

  def from_source(table, code, source_code)
    <<~SQL.squish
      FROM #{table} source
      JOIN access_modules origin ON origin.id = source.access_module_id AND origin.code = #{quote(source_code)}
      CROSS JOIN access_modules target
      WHERE target.code = #{quote(code)}
    SQL
  end
end
