# frozen_string_literal: true

# A message staff wrote and sent to candidates' in-app notification lists (see
# AppAnnouncements::Send). Kept as the record of what was sent, to whom (the
# filters, or picked candidates) and by whom; it is never edited afterwards.
class AppAnnouncement < ApplicationRecord
  TITLE_MAX_LENGTH = 80
  BODY_MAX_LENGTH = 500

  belongs_to :created_by, class_name: 'User'
  belongs_to :candidate, optional: true
  belongs_to :campaign, optional: true
  # Each recipient's copy; the announcement stays even if one is removed.
  has_many :candidate_notifications, dependent: :restrict_with_exception

  before_validation :assign_public_id, on: :create
  normalizes :title_en, :title_ur, :body_en, :body_ur, with: ->(value) { value.strip.presence }

  validates :public_id, presence: true, uniqueness: true
  validates :title_en, :title_ur, length: { maximum: TITLE_MAX_LENGTH }
  validates :body_en, :body_ur, length: { maximum: BODY_MAX_LENGTH }
  validates :recipient_count, numericality: { only_integer: true, greater_than: 0 }
  validate :written_in_at_least_one_language
  validate :each_title_has_its_message

  private

  def written_in_at_least_one_language
    errors.add(:body_en, :blank) if body_en.blank? && body_ur.blank?
  end

  # A title on its own would be shown above the other language's message.
  def each_title_has_its_message
    errors.add(:body_en, :blank) if title_en.present? && body_en.blank? && body_ur.present?
    errors.add(:body_ur, :blank) if title_ur.present? && body_ur.blank?
  end

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
