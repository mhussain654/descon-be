# frozen_string_literal: true

# One move of many candidates from one stage to their next stage, made on the
# Bulk stage update page (docs/bulk-stage-update-plan.md), and one row per
# candidate in it. The values staff entered once for all of them (a date, a
# centre, an outcome) are kept on the batch; each candidate's result on its
# item. Run in the background by Admin::BulkStageUpdates::RunJob.
class CreateBulkStageUpdates < ActiveRecord::Migration[8.1]
  # rubocop:disable Metrics/MethodLength, Metrics/AbcSize -- two tables, listed in full
  def change
    create_table :bulk_stage_updates do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      # The working campaign at the time, for the history (nil: all campaigns).
      t.references :campaign, foreign_key: { on_delete: :nullify }
      t.string :from_stage_code, null: false
      t.string :to_stage_code, null: false
      t.jsonb :evidence, null: false, default: {}
      t.text :note
      t.string :status, null: false, default: 'queued'
      t.integer :candidate_count, null: false
      t.integer :moved_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.string :request_id, null: false
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps

      t.index :created_at
      t.check_constraint "status IN ('queued', 'running', 'completed')", name: 'bulk_stage_updates_status'
      t.check_constraint 'candidate_count BETWEEN 1 AND 100', name: 'bulk_stage_updates_candidate_count'
      t.check_constraint 'moved_count >= 0 AND skipped_count >= 0 AND moved_count + skipped_count <= candidate_count',
                         name: 'bulk_stage_updates_counts'
    end

    create_table :bulk_stage_update_items do |t|
      t.references :bulk_stage_update, null: false, foreign_key: true, index: false
      t.references :candidate, null: false, foreign_key: true
      t.references :candidate_assignment, null: false, foreign_key: true
      # The order the candidates were listed in.
      t.integer :position, null: false
      t.string :status, null: false, default: 'queued'
      # Why a candidate was not moved: the error code the move raised.
      t.string :skip_reason
      t.datetime :processed_at
      t.timestamps

      t.index %i[bulk_stage_update_id candidate_id], unique: true,
                                                     name: 'index_bulk_stage_update_items_on_batch_candidate'
      t.index %i[bulk_stage_update_id position], name: 'index_bulk_stage_update_items_on_batch_position'
      t.check_constraint "status IN ('queued', 'moved', 'skipped')", name: 'bulk_stage_update_items_status'
      t.check_constraint "(status = 'skipped') = (skip_reason IS NOT NULL)", name: 'bulk_stage_update_items_skip_reason'
    end
  end
  # rubocop:enable Metrics/MethodLength, Metrics/AbcSize
end
