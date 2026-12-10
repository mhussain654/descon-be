# frozen_string_literal: true

# The client runs with a single Super User, so the minimum starts at 1 (the
# old "keep the last one" rule). A developer can raise it on the access
# control page. A row a developer already saved keeps its value.
class LowerDefaultMinimumActiveSuperUsers < ActiveRecord::Migration[8.1]
  def up
    change_column_default :access_control_settings, :min_active_super_users, from: 2, to: 1
    execute 'UPDATE access_control_settings SET min_active_super_users = 1 WHERE updated_by_id IS NULL'
  end

  def down
    change_column_default :access_control_settings, :min_active_super_users, from: 1, to: 2
  end
end
