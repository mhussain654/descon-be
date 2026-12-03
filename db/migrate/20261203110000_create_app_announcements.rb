# frozen_string_literal: true

# Messages staff write and send to candidates' in-app notification lists, and
# the switch that turns the app's notification bell on. The switch starts off:
# a developer turns it on from the admin Notifications page.
class CreateAppAnnouncements < ActiveRecord::Migration[8.1]
  def change
    add_column :app_feature_settings, :in_app_notifications_enabled, :boolean, null: false, default: false
    create_announcements
  end

  private

  def create_announcements # rubocop:disable Metrics/MethodLength -- one table's columns and indexes
    create_table :app_announcements do |t|
      t.string :public_id, null: false
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      # Set when the message went to one candidate only.
      t.references :candidate, foreign_key: true
      # The title is optional; the message is not.
      t.string :title_en
      t.string :title_ur
      t.text :body_en, null: false
      t.text :body_ur
      t.jsonb :filters, null: false, default: {}
      t.integer :recipient_count, null: false
      t.timestamps

      t.index :public_id, unique: true
      t.index :created_at
    end
  end
end
