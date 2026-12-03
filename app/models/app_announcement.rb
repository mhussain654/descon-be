# frozen_string_literal: true

# A message staff wrote and sent to candidates' in-app notification lists (see
# AppAnnouncements::Send). Kept as the record of what was sent, to whom (the
# filters, or picked candidates) and by whom; it is never edited afterwards.
class AppAnnouncement < ApplicationRecord
  TITLE_MAX_LENGTH = 80
  BODY_MAX_LENGTH = 500

  belongs_to :created_by, class_name: 'User'
  belongs_to :candidate, optional: true

  before_validation :assign_public_id, on: :create
  normalizes :title_en, :title_ur, :body_en, :body_ur, with: ->(value) { value.strip.presence }

  validates :public_id, presence: true, uniqueness: true
  validates :title_en, :title_ur, length: { maximum: TITLE_MAX_LENGTH }
  validates :body_en, presence: true, length: { maximum: BODY_MAX_LENGTH }
  validates :body_ur, length: { maximum: BODY_MAX_LENGTH }
  validates :recipient_count, numericality: { only_integer: true, greater_than: 0 }

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
