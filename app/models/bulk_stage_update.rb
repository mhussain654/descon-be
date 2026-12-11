# frozen_string_literal: true

# Many candidates at one stage moved to their next stage at once, from the Bulk
# stage update page (Admin::BulkStageUpdates::CreateService). Each candidate goes
# through the same move as on their own page, in the background
# (Admin::BulkStageUpdates::RunJob); its result is on its item. The row stays as the
# history of who moved whom.
class BulkStageUpdate < ApplicationRecord
  # One page of the list: the most a batch takes.
  MAX_CANDIDATES = 100
  STATUSES = %w[queued running completed].freeze

  belongs_to :created_by, class_name: 'User'
  belongs_to :campaign, optional: true

  has_many :items, -> { order(:position) }, class_name: 'BulkStageUpdateItem', dependent: :restrict_with_exception,
                                            inverse_of: :bulk_stage_update

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :from_stage_code, :to_stage_code, :request_id, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :candidate_count, numericality: { only_integer: true, greater_than: 0,
                                              less_than_or_equal_to: MAX_CANDIDATES }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def processed_count = moved_count + skipped_count

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
