# frozen_string_literal: true

# One candidate in a DocumentApprovalBatch: `queued` until the job reaches them,
# then `approved` (with the stage they were left at) or `skipped` with the reason.
class DocumentApprovalBatchItem < ApplicationRecord
  STATUSES = %w[queued approved skipped].freeze

  belongs_to :document_approval_batch, inverse_of: :items
  belongs_to :candidate
  belongs_to :candidate_assignment

  validates :status, inclusion: { in: STATUSES }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validates :skip_reason, presence: true, if: -> { status == 'skipped' }
  validates :skip_reason, absence: true, unless: -> { status == 'skipped' }

  scope :queued, -> { where(status: 'queued') }
end
