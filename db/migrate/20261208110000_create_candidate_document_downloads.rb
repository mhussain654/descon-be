# frozen_string_literal: true

# One ZIP of many candidates' documents that staff asked for on the Download
# documents page: built in the background, kept for two days, then deleted.
# A list of more than 200 candidates becomes several ZIPs, each a part.
class CreateCandidateDocumentDownloads < ActiveRecord::Migration[8.1]
  # rubocop:disable Metrics/MethodLength, Metrics/AbcSize, Metrics/BlockLength -- one table, listed in full
  def change
    create_table :candidate_document_downloads do |t|
      t.string :public_id, null: false, index: { unique: true }
      # Shared by the parts of one request, so the history shows them together.
      t.string :group_id, null: false, index: true
      t.references :requested_by, null: false, foreign_key: { to_table: :users }
      t.references :campaign, foreign_key: { on_delete: :nullify }
      t.string :document_set, null: false
      t.string :candidate_set, null: false, default: 'with_documents'
      # The craft filtered on, if any, as named then: it goes in the ZIP's file name.
      t.string :craft_name
      t.integer :part_number, null: false, default: 1
      t.integer :part_count, null: false, default: 1
      t.string :status, null: false, default: 'queued'
      t.bigint :candidate_ids, array: true, null: false, default: []
      t.integer :candidate_count, null: false
      t.integer :processed_count, null: false, default: 0
      t.integer :file_count, null: false, default: 0
      t.bigint :estimated_byte_size, null: false, default: 0
      t.bigint :byte_size
      t.string :filter_codes, array: true, null: false, default: []
      t.datetime :started_at
      t.datetime :completed_at
      t.datetime :expires_at
      t.timestamps

      t.index :created_at
      t.index %i[status expires_at]
      t.check_constraint "document_set IN ('all', 'verified')", name: 'candidate_document_downloads_document_set'
      t.check_constraint "status IN ('queued', 'building', 'ready', 'failed', 'expired')",
                         name: 'candidate_document_downloads_status'
      t.check_constraint "candidate_set IN ('with_documents', 'everyone')",
                         name: 'candidate_document_downloads_candidate_set'
      t.check_constraint 'part_number BETWEEN 1 AND part_count', name: 'candidate_document_downloads_part'
      t.check_constraint 'candidate_count > 0', name: 'candidate_document_downloads_candidate_count_positive'
    end
  end
  # rubocop:enable Metrics/MethodLength, Metrics/AbcSize, Metrics/BlockLength
end
