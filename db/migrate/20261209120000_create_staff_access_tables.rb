# frozen_string_literal: true

# Foundation for tiered staff access (docs/staff-access-control-plan.md):
# per-module access levels for each role and each user, and the countries or
# campaigns a user's data is limited to. Nothing reads these tables for
# authorization yet; the existing role permissions stay in charge until the
# switch-over ticket.
class CreateStaffAccessTables < ActiveRecord::Migration[8.1]
  GRANTABLE_LEVELS = "('read', 'write', 'delete', 'manage')"
  SCOPE_KINDS = "('all', 'countries', 'campaigns')"

  # rubocop:disable Metrics/MethodLength, Metrics/AbcSize -- the tables, listed in full
  def change
    # How far a role's data reaches: every country, the user's countries, or
    # the user's campaigns. Every existing role sees everything today.
    add_column :roles, :scope_kind, :string, null: false, default: 'all'
    add_check_constraint :roles, "scope_kind IN #{SCOPE_KINDS}", name: 'roles_scope_kind'

    # A user's own scope kind, replacing their role's when set.
    add_column :users, :scope_kind, :string
    add_check_constraint :users, "scope_kind IS NULL OR scope_kind IN #{SCOPE_KINDS}", name: 'users_scope_kind'

    create_table :access_modules do |t|
      t.string :code, null: false, index: { unique: true }
      t.integer :position, null: false
      # The levels this module offers, e.g. the audit log only 'read'.
      t.string :allowed_levels, array: true, null: false
      t.boolean :active, null: false, default: true
      t.boolean :system_defined, null: false, default: true
      t.timestamps

      t.check_constraint "code ~ '^[a-z0-9_]+$'", name: 'access_modules_code_format'
      t.check_constraint "cardinality(allowed_levels) > 0 AND allowed_levels <@ ARRAY#{array_literal}::varchar[]",
                         name: 'access_modules_allowed_levels'
    end

    # A role's default level per module. No row means no access.
    create_table :role_module_levels do |t|
      t.references :role, null: false, foreign_key: true, index: false
      t.references :access_module, null: false, foreign_key: true
      t.string :level, null: false
      t.timestamps

      t.index %i[role_id access_module_id], unique: true
      t.check_constraint "level IN #{GRANTABLE_LEVELS}", name: 'role_module_levels_level'
    end

    # A user's own level for a module, replacing their role's default for it.
    # 'none' takes the module away from them.
    create_table :user_module_levels do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :access_module, null: false, foreign_key: true
      t.string :level, null: false
      t.references :granted_by, foreign_key: { to_table: :users }
      t.timestamps

      t.index %i[user_id access_module_id], unique: true
      t.check_constraint "level = 'none' OR level IN #{GRANTABLE_LEVELS}", name: 'user_module_levels_level'
    end

    create_table :user_country_scopes do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :country, null: false, foreign_key: true
      t.references :granted_by, foreign_key: { to_table: :users }
      t.timestamps

      t.index %i[user_id country_id], unique: true
    end

    create_table :user_campaign_scopes do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :campaign, null: false, foreign_key: true
      t.references :granted_by, foreign_key: { to_table: :users }
      t.timestamps

      t.index %i[user_id campaign_id], unique: true
    end
  end
  # rubocop:enable Metrics/MethodLength, Metrics/AbcSize

  private

  def array_literal = "['read', 'write', 'delete', 'manage']"
end
