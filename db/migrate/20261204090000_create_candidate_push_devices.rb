# frozen_string_literal: true

# A phone that push notifications can be sent to. It belongs to the app session
# that registered it, so signing out (or any revoked session) stops its pushes.
# `pushed_at` stops a repeated job sending a notification twice.
class CreateCandidatePushDevices < ActiveRecord::Migration[8.1]
  def change
    create_table :candidate_push_devices do |t|
      t.references :candidate_session, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :token, null: false
      t.string :platform, null: false
      # The Amazon SNS endpoint made for the token on first use.
      t.string :endpoint_arn
      t.timestamps

      t.index :token, unique: true
    end
    add_column :candidate_notifications, :pushed_at, :datetime
  end
end
