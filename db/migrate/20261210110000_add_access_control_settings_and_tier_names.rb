# frozen_string_literal: true

# The developer's access control page (docs/staff-access-control-plan.md,
# ticket 4): tiers get their own English and Urdu names so a tier a developer
# adds has one, no two active tiers share a rank above 0 (rank decides who
# manages whom; 0 is outside the hierarchy), and the access rules get their
# single settings row.
class AddAccessControlSettingsAndTierNames < ActiveRecord::Migration[8.1]
  def change
    add_tier_names_and_unique_rank
    create_access_control_settings
  end

  private

  def add_tier_names_and_unique_rank
    change_table :roles, bulk: true do |t|
      t.string :name_en
      t.string :name_ur
    end
    add_index :roles, :rank, unique: true, where: 'active AND rank > 0', name: 'index_roles_on_rank_when_active'
  end

  def create_access_control_settings
    create_table :access_control_settings do |t|
      t.boolean :singleton_guard, null: false, default: true
      # Lowering someone also lowers the levels they gave to others, down to their new level.
      t.boolean :cascade_removal, null: false, default: true
      # Demoting or suspending a Super User is refused when it would leave fewer active ones.
      t.integer :min_active_super_users, null: false, default: 2
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps

      t.index :singleton_guard, unique: true
      t.check_constraint 'singleton_guard', name: 'access_control_settings_singleton'
      t.check_constraint 'min_active_super_users BETWEEN 1 AND 20', name: 'access_control_settings_min_super_users'
    end
  end
end
