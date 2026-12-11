# frozen_string_literal: true

# The App Settings switch that narrows each staff member's candidate data to
# the countries or campaigns they cover (Access::DataScope). Off until a
# developer has given everyone their countries and campaigns, and can be
# turned off again without a deploy if a scope was set wrong.
class AddAccessScopingToAppFeatureSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :app_feature_settings, :access_scoping_enabled, :boolean, null: false, default: false
  end
end
