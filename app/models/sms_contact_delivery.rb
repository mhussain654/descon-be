# frozen_string_literal: true

# One Contact SMS to one SmsContact and whether it went out: part of a
# BulkSmsBatch started by SmsContacts::StartBatch, sent by SmsContacts::DeliveryJob.
class SmsContactDelivery < ApplicationRecord
  STATUSES = CandidateSmsDelivery::STATUSES
  LOCALES = CandidateSmsDelivery::LOCALES

  # Empty once the contact has been removed from the book.
  belongs_to :sms_contact, optional: true, inverse_of: :deliveries
  belongs_to :bulk_sms_batch, inverse_of: :contact_deliveries
  belongs_to :sent_by, class_name: 'User'

  before_validation :assign_public_id, on: :create

  validates :sms_contact, presence: true, on: :create
  validates :public_id, :dedupe_key, presence: true, uniqueness: true
  validates :message_code, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :locale, inclusion: { in: LOCALES }

  def pending? = status == 'pending'

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
