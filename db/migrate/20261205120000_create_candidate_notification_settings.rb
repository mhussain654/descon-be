# frozen_string_literal: true

# Developers choose, per automatic notification, whether it goes to the app's
# list and to the phone, and may reword it. A row exists only once something has
# been saved; until then CandidateNotifications::Catalog and the locale files
# apply. `listed` is false for a notification that was only pushed.
class CreateCandidateNotificationSettings < ActiveRecord::Migration[8.1]
  # rubocop:disable Metrics/MethodLength, Rails/ThreeStateBooleanColumn -- both switches are always saved
  def change
    create_table :candidate_notification_settings do |t|
      t.string :message_code, null: false, index: { unique: true }
      t.boolean :in_app_enabled, null: false
      t.boolean :push_enabled, null: false
      t.string :title_en
      t.string :title_ur
      t.text :body_en
      t.text :body_ur
      t.text :plain_body_en
      t.text :plain_body_ur
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps
    end

    add_column :candidate_notifications, :listed, :boolean, null: false, default: true
  end
  # rubocop:enable Metrics/MethodLength, Rails/ThreeStateBooleanColumn
end
