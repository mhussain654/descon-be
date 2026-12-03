# frozen_string_literal: true

# One notification shown to a candidate inside the app. `dedupe_key` names the
# event it is about, so the same event is never listed twice. The wording is not
# stored: it is built from `message_code` and `variables` when read.
class CreateCandidateNotifications < ActiveRecord::Migration[8.1]
  # One create_table block with its indexes reads best whole.
  # rubocop:disable Metrics/MethodLength
  def change
    create_table :candidate_notifications do |t|
      t.string :public_id, null: false
      t.references :candidate, null: false, foreign_key: true, index: false
      t.references :candidate_assignment, null: false, foreign_key: true
      t.string :message_code, null: false
      t.string :dedupe_key, null: false
      t.jsonb :variables, null: false, default: {}
      t.datetime :read_at
      t.timestamps

      t.index :public_id, unique: true
      t.index :dedupe_key, unique: true
      # The candidate's list, newest first, and their unread count.
      t.index %i[candidate_id created_at]
      t.index :candidate_id, where: 'read_at IS NULL', name: 'index_candidate_notifications_unread'
    end
  end
  # rubocop:enable Metrics/MethodLength
end
