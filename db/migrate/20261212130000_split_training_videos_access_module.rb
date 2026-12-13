# frozen_string_literal: true

# Training videos get their own access module, split from Settings, so editing
# them can be handed to somebody without the other settings: write edits a
# video's title, description and order; manage also uploads, publishes and
# deletes. Every role and person keeps the access they had: settings at write or
# manage carries over as manage; any other level becomes none for a person and
# no row for a role.
class SplitTrainingVideosAccessModule < ActiveRecord::Migration[8.1]
  MODULE_CODE = 'training_videos'
  SOURCE_CODE = 'settings'
  ALLOWED_LEVELS = %w[write manage].freeze
  SOURCE_LEVELS = %w[write manage].freeze
  PERMISSION_CODE = 'edit_training_videos'

  def up
    insert_permission
    return if select_value("SELECT 1 FROM access_modules WHERE code = #{quote(MODULE_CODE)}")

    insert_module
    copy_role_levels
    copy_user_levels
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
      SELECT COALESCE((SELECT position FROM access_modules WHERE code = #{quote(SOURCE_CODE)}),
                      (SELECT MAX(position) FROM access_modules), 0) + 1
    SQL
    execute "UPDATE access_modules SET position = position + 1 WHERE position >= #{position}"
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      VALUES (#{quote(MODULE_CODE)}, #{position}, ARRAY[#{quoted_list(ALLOWED_LEVELS)}]::varchar[], TRUE, TRUE,
              NOW(), NOW())
    SQL
  end

  def copy_role_levels
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT source.role_id, target.id, 'manage', NOW(), NOW()
      #{from_source('role_module_levels')} AND source.level IN (#{quoted_list(SOURCE_LEVELS)})
    SQL
  end

  def copy_user_levels
    execute <<~SQL.squish
      INSERT INTO user_module_levels (user_id, granted_by_id, access_module_id, level, created_at, updated_at)
      SELECT source.user_id, source.granted_by_id, target.id,
             CASE WHEN source.level IN (#{quoted_list(SOURCE_LEVELS)}) THEN 'manage' ELSE 'none' END, NOW(), NOW()
      #{from_source('user_module_levels')}
    SQL
  end

  def from_source(table)
    <<~SQL.squish
      FROM #{table} source
      JOIN access_modules origin ON origin.id = source.access_module_id AND origin.code = #{quote(SOURCE_CODE)}
      CROSS JOIN access_modules target
      WHERE target.code = #{quote(MODULE_CODE)}
    SQL
  end
end
