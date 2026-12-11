# frozen_string_literal: true

# Moves staff from the old functional roles to the tier roles
# (docs/staff-access-control-plan.md, ticket 1b), after which module levels
# decide what everyone can do:
#
#   admin -> super_user               mps, management -> business_unit_admin
#   hr, finance -> executive          developer stays, ranked above them all
#
# Each tier role starts with the levels its main old role was given (admin's,
# mps's, hr's). Management and finance staff keep their own differences from
# that as per-person levels: management stays read-only, finance keeps
# payments. Every move is written to the audit log (reason
# staff_tier_migration) and signs the person out, so they sign in again under
# the new role. The old roles are switched off, not removed, so #down can put
# everyone back.
# rubocop:disable Metrics/ClassLength, Metrics/MethodLength, Metrics/AbcSize -- a one-off data move; each SQL
# statement is kept whole so it reads as one step
class MoveStaffToTierRoles < ActiveRecord::Migration[8.1]
  TIERS = [
    { code: 'super_user', rank: 80, scope_kind: 'all', levels_from: 'admin' },
    { code: 'business_unit_admin', rank: 60, scope_kind: 'countries', levels_from: 'mps' },
    { code: 'executive', rank: 40, scope_kind: 'campaigns', levels_from: 'hr' }
  ].freeze
  MOVES = {
    'admin' => 'super_user', 'mps' => 'business_unit_admin', 'management' => 'business_unit_admin',
    'hr' => 'executive', 'finance' => 'executive'
  }.freeze
  REASON = 'staff_tier_migration'

  def up
    add_column :roles, :rank, :integer, null: false, default: 0
    add_check_constraint :roles, 'rank >= 0', name: 'roles_rank_not_negative'
    execute "UPDATE roles SET rank = 100 WHERE code = 'developer'"
    add_developer_tools
    TIERS.each { |tier| add_tier(tier) }
    MOVES.each { |old_role, tier_role| move_users(old_role, tier_role) }
    execute "UPDATE roles SET active = FALSE WHERE code IN (#{quoted_list(MOVES.keys)})"
  end

  def down
    execute "UPDATE roles SET active = TRUE WHERE code IN (#{quoted_list(MOVES.keys)})"
    move_users_back
    tier_codes = quoted_list(TIERS.pluck(:code))
    execute "DELETE FROM role_module_levels WHERE role_id IN (SELECT id FROM roles WHERE code IN (#{tier_codes}))"
    execute "DELETE FROM roles WHERE code IN (#{tier_codes})"
    developer_tools = "SELECT id FROM access_modules WHERE code = 'developer_tools'"
    execute "DELETE FROM user_module_levels WHERE access_module_id IN (#{developer_tools})"
    execute "DELETE FROM role_module_levels WHERE access_module_id IN (#{developer_tools})"
    execute "DELETE FROM access_modules WHERE code = 'developer_tools'"
    remove_check_constraint :roles, name: 'roles_rank_not_negative'
    remove_column :roles, :rank
  end

  private

  def add_developer_tools
    execute <<~SQL.squish
      INSERT INTO access_modules (code, position, allowed_levels, active, system_defined, created_at, updated_at)
      SELECT 'developer_tools', COALESCE(MAX(position), 0) + 1, ARRAY['manage']::varchar[], TRUE, TRUE, NOW(), NOW()
      FROM access_modules
      ON CONFLICT (code) DO NOTHING
    SQL
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT roles.id, access_modules.id, 'manage', NOW(), NOW()
      FROM roles CROSS JOIN access_modules
      WHERE roles.code = 'developer' AND access_modules.code = 'developer_tools'
      ON CONFLICT (role_id, access_module_id) DO NOTHING
    SQL
  end

  def add_tier(tier)
    execute <<~SQL.squish
      INSERT INTO roles (code, rank, scope_kind, active, system_defined, created_at, updated_at)
      VALUES (#{quote(tier[:code])}, #{tier[:rank]}, #{quote(tier[:scope_kind])}, TRUE, TRUE, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
    execute <<~SQL.squish
      INSERT INTO role_module_levels (role_id, access_module_id, level, created_at, updated_at)
      SELECT tier.id, source_levels.access_module_id, source_levels.level, NOW(), NOW()
      FROM roles tier
      JOIN roles source ON source.code = #{quote(tier[:levels_from])}
      JOIN role_module_levels source_levels ON source_levels.role_id = source.id
      WHERE tier.code = #{quote(tier[:code])}
      ON CONFLICT (role_id, access_module_id) DO NOTHING
    SQL
  end

  def move_users(old_role, tier_role)
    user_ids = select_values("SELECT id FROM users WHERE role = #{quote(old_role)}")
    return if user_ids.empty?

    keep_own_differences(user_ids, old_role, tier_role)
    ids = user_ids.join(', ')
    execute "UPDATE users SET role = #{quote(tier_role)}, updated_at = NOW() WHERE id IN (#{ids})"
    execute "UPDATE sessions SET revoked_at = NOW() WHERE user_id IN (#{ids}) AND revoked_at IS NULL"
    audit_moves(ids, old_role, tier_role)
  end

  # Per-person levels wherever the old role differed from the tier role:
  # the old level, or none where the old role had no access.
  def keep_own_differences(user_ids, old_role, tier_role)
    execute <<~SQL.squish
      INSERT INTO user_module_levels (user_id, access_module_id, level, created_at, updated_at)
      SELECT users.id, differences.access_module_id, differences.level, NOW(), NOW()
      FROM users
      CROSS JOIN (
        SELECT access_modules.id AS access_module_id, COALESCE(old_levels.level, 'none') AS level
        FROM access_modules
        LEFT JOIN role_module_levels old_levels
          ON old_levels.access_module_id = access_modules.id
          AND old_levels.role_id = (SELECT id FROM roles WHERE code = #{quote(old_role)})
        LEFT JOIN role_module_levels tier_levels
          ON tier_levels.access_module_id = access_modules.id
          AND tier_levels.role_id = (SELECT id FROM roles WHERE code = #{quote(tier_role)})
        WHERE COALESCE(old_levels.level, 'none') <> COALESCE(tier_levels.level, 'none')
      ) differences
      WHERE users.id IN (#{user_ids.join(', ')})
      ON CONFLICT (user_id, access_module_id) DO NOTHING
    SQL
  end

  def audit_moves(ids, old_role, tier_role)
    execute <<~SQL.squish
      INSERT INTO audit_events (action_code, reason_code, entity_type, entity_id, metadata, occurred_at,
                                created_at, updated_at)
      SELECT 'staff_user_role_changed', #{quote(REASON)}, 'User', users.id,
             jsonb_build_object('target_public_id', users.public_id,
                                'before', jsonb_build_object('role', #{quote(old_role)}),
                                'after', jsonb_build_object('role', #{quote(tier_role)})),
             NOW(), NOW(), NOW()
      FROM users WHERE users.id IN (#{ids})
    SQL
  end

  # Puts back each person this migration moved and is still on the tier it
  # gave them. Per-person levels nobody granted (granted_by empty, as this
  # migration adds them) go too.
  def move_users_back
    moves = select_rows(<<~SQL.squish)
      SELECT entity_id, metadata->'before'->>'role', metadata->'after'->>'role'
      FROM audit_events WHERE reason_code = #{quote(REASON)} AND entity_type = 'User'
    SQL
    moves.each do |user_id, old_role, tier_role|
      execute "DELETE FROM user_module_levels WHERE user_id = #{user_id.to_i} AND granted_by_id IS NULL"
      execute <<~SQL.squish
        UPDATE users SET role = #{quote(old_role)}, updated_at = NOW()
        WHERE id = #{user_id.to_i} AND role = #{quote(tier_role)}
      SQL
    end
    execute "DELETE FROM audit_events WHERE reason_code = #{quote(REASON)}"
    # Anyone given a tier role since goes to the old role that tier began from.
    TIERS.each do |tier|
      execute "UPDATE users SET role = #{quote(tier[:levels_from])} WHERE role = #{quote(tier[:code])}"
    end
  end

  def quote(value) = connection.quote(value)

  def quoted_list(values) = values.map { |value| quote(value) }.join(', ')
end
# rubocop:enable Metrics/ClassLength, Metrics/MethodLength, Metrics/AbcSize
