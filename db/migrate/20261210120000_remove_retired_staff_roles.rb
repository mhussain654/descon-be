# frozen_string_literal: true

# Removes the pre-tier roles (admin, hr, finance, management, mps) that
# MoveStaffToTierRoles switched off: nobody holds them and nothing will give
# them again. New staff rows default to the Executive tier instead of hr.
#
# Refuses to run while anyone still holds one of them. #down brings the rows
# back switched off, without their old permissions or levels, so
# MoveStaffToTierRoles#down can still put people back on them.
class RemoveRetiredStaffRoles < ActiveRecord::Migration[8.1]
  RETIRED_CODES = %w[admin hr finance management mps].freeze

  def up
    holders = select_value("SELECT COUNT(*) FROM users WHERE role IN (#{quoted_codes})").to_i
    raise "#{holders} staff still hold a retired role; move them to a tier first." if holders.positive?

    change_column_default :users, :role, from: 'hr', to: 'executive'
    execute <<~SQL.squish
      DELETE FROM role_module_levels WHERE role_id IN (SELECT id FROM roles WHERE code IN (#{quoted_codes}))
    SQL
    execute "DELETE FROM role_permissions WHERE role_id IN (SELECT id FROM roles WHERE code IN (#{quoted_codes}))"
    execute "DELETE FROM roles WHERE code IN (#{quoted_codes})"
  end

  def down
    RETIRED_CODES.each do |code|
      execute <<~SQL.squish
        INSERT INTO roles (code, rank, scope_kind, active, system_defined, created_at, updated_at)
        VALUES (#{quote(code)}, 0, 'all', FALSE, TRUE, NOW(), NOW())
        ON CONFLICT (code) DO NOTHING
      SQL
    end
    change_column_default :users, :role, from: 'executive', to: 'hr'
  end

  private

  def quoted_codes = RETIRED_CODES.map { |code| quote(code) }.join(', ')
  def quote(value) = connection.quote(value)
end
