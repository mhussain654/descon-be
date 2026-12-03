# frozen_string_literal: true

# One notification in a candidate's in-app list, recorded by
# CandidateNotifications::Record. `variables` fill the wording; a value that
# differs by language (a document or country name) is stored as
# { "en" => ..., "ur" => ... }.
class CandidateNotification < ApplicationRecord
  # A message staff wrote (AppAnnouncements::Send): its wording is in `variables`.
  ANNOUNCEMENT_CODE = 'announcement'

  # The app screen each notification opens; 'none' just marks it read.
  TARGETS = {
    'registered' => 'documents',
    'documents_submitted' => 'documents',
    'document_rejected' => 'documents',
    'verified' => 'status',
    'medical_appointment' => 'status',
    'medical_appointment_changed' => 'status',
    'medical_unfit' => 'status',
    'fee_pending' => 'payment',
    'fee_paid' => 'status',
    'qvc_appointment' => 'status',
    'qvc_appointment_changed' => 'status',
    'visa_issued' => 'status',
    'visa_rejected' => 'status',
    'protection_call' => 'status',
    'ticket_and_flight_details' => 'status',
    'ticket_handover' => 'status',
    'flight_details' => 'status',
    'flight_details_changed' => 'status',
    'mobilized' => 'status',
    ANNOUNCEMENT_CODE => 'none'
  }.freeze
  MESSAGE_CODES = TARGETS.keys.freeze

  belongs_to :candidate
  belongs_to :candidate_assignment

  before_validation :assign_public_id, on: :create

  validates :public_id, :dedupe_key, presence: true, uniqueness: true
  validates :message_code, inclusion: { in: MESSAGE_CODES }

  scope :unread, -> { where(read_at: nil) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def read? = read_at.present?

  # A boarding pass is re-uploaded from the status screen, not with the documents.
  def target = variables['target'] || TARGETS.fetch(message_code)

  def mark_read! = (update!(read_at: Time.current) unless read?)

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
