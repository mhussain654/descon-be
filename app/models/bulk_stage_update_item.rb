# frozen_string_literal: true

# One candidate in a BulkStageUpdate: `queued` until the job reaches them, then
# `moved`, or `skipped` with the error code their move raised (e.g.
# `workflow_transition_stale` when someone moved them meanwhile).
class BulkStageUpdateItem < ApplicationRecord
  STATUSES = %w[queued moved skipped].freeze

  belongs_to :bulk_stage_update, inverse_of: :items
  belongs_to :candidate
  belongs_to :candidate_assignment

  validates :status, inclusion: { in: STATUSES }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validates :skip_reason, presence: true, if: -> { status == 'skipped' }
  validates :skip_reason, absence: true, unless: -> { status == 'skipped' }

  scope :queued, -> { where(status: 'queued') }
end
