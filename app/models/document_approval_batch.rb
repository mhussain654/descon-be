# frozen_string_literal: true

# Many candidates' checked documents approved at once from the Ready for
# approval list (Admin::DocumentApprovals::CreateService). Each candidate is
# approved in the background (Admin::DocumentApprovals::RunJob) through the same
# decisions as on their own page; the result is on their item.
class DocumentApprovalBatch < ApplicationRecord
  MAX_CANDIDATES = 500
  STATUSES = %w[queued running completed].freeze

  belongs_to :created_by, class_name: 'User'
  belongs_to :campaign, optional: true

  has_many :items, -> { order(:position) }, class_name: 'DocumentApprovalBatchItem',
                                            dependent: :restrict_with_exception, inverse_of: :document_approval_batch

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :request_id, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :candidate_count, numericality: { only_integer: true, greater_than: 0,
                                              less_than_or_equal_to: MAX_CANDIDATES }

  def processed_count = approved_count + skipped_count

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
