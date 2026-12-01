# frozen_string_literal: true

# One bulk SMS run: one send.pk message sent to up to a fixed number of
# candidates, at one workflow stage or (workflow_stage_code nil) any stage.
# `filters` records the other filters and the send mode (first SMS or again).
# Each candidate's SMS is a CandidateSmsDelivery linked to it, sent one at a
# time `send_interval_seconds` apart until `sends_until`
# (CandidateSms::StartBulkBatch).
class BulkSmsBatch < ApplicationRecord
  belongs_to :created_by, class_name: 'User'

  has_many :deliveries, class_name: 'CandidateSmsDelivery', dependent: :restrict_with_exception,
                        inverse_of: :bulk_sms_batch

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :message_code, :sends_until, presence: true
  validates :workflow_stage_code, inclusion: { in: -> { WorkflowStage::CANONICAL_STAGES.map { |s| s.fetch(:code) } } },
                                  allow_nil: true
  validates :requested_limit, :selected_count, :send_interval_seconds,
            numericality: { only_integer: true, greater_than: 0 }

  # SMS counts by status, zero-filled: {'pending' => 3, 'sent' => 10, ...}.
  def status_counts
    counts = deliveries.group(:status).count
    CandidateSmsDelivery::STATUSES.index_with { |status| counts.fetch(status, 0) }
  end

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
