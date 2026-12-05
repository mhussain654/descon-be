# frozen_string_literal: true

# Where the candidate app shows its notifications while they are switched on:
# the header bell (there before, so on) and a tab in the bottom bar (new, so off).
class AddNotificationPlacesToAppFeatureSettings < ActiveRecord::Migration[8.1]
  def change
    change_table :app_feature_settings, bulk: true do |t|
      t.boolean :notification_bell_enabled, null: false, default: true
      t.boolean :notification_tab_enabled, null: false, default: false
    end
  end
end
