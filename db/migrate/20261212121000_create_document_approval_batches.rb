# frozen_string_literal: true

# "Approve all candidates" on the Ready for approval list
# (docs/document-approval-plan.md): one batch per click, one row per candidate
# with the result. The medical appointment entered once for all of them is kept
# on the batch. Run in the background by Admin::DocumentApprovals::RunJob.
class CreateDocumentApprovalBatches < ActiveRecord::Migration[8.1]
  # rubocop:disable Metrics/MethodLength, Metrics/AbcSize -- two tables, listed in full
  def change
    create_table :document_approval_batches do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      # The working campaign at the time (nil: all campaigns).
      t.references :campaign, foreign_key: { on_delete: :nullify }
      t.jsonb :evidence, null: false, default: {}
      t.string :status, null: false, default: 'queued'
      t.integer :candidate_count, null: false
      t.integer :approved_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.string :request_id, null: false
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps

      t.check_constraint "status IN ('queued', 'running', 'completed')", name: 'document_approval_batches_status'
      t.check_constraint 'candidate_count BETWEEN 1 AND 500', name: 'document_approval_batches_candidate_count'
      t.check_constraint 'approved_count >= 0 AND skipped_count >= 0 ' \
                         'AND approved_count + skipped_count <= candidate_count',
                         name: 'document_approval_batches_counts'
    end

    create_table :document_approval_batch_items do |t|
      t.references :document_approval_batch, null: false, foreign_key: true, index: false
      t.references :candidate, null: false, foreign_key: true
      t.references :candidate_assignment, null: false, foreign_key: true
      # The order the candidates were listed in.
      t.integer :position, null: false
      t.string :status, null: false, default: 'queued'
      # Why a candidate was not approved.
      t.string :skip_reason
      # The stage an approved candidate was left at.
      t.string :stage_code
      t.datetime :processed_at
      t.timestamps

      t.index %i[document_approval_batch_id candidate_id], unique: true,
                                                           name: 'index_document_approval_items_on_batch_candidate'
      t.index %i[document_approval_batch_id position], name: 'index_document_approval_items_on_batch_position'
      t.check_constraint "status IN ('queued', 'approved', 'skipped')", name: 'document_approval_batch_items_status'
      t.check_constraint "(status = 'skipped') = (skip_reason IS NOT NULL)",
                         name: 'document_approval_batch_items_skip_reason'
    end
  end
  # rubocop:enable Metrics/MethodLength, Metrics/AbcSize
end
