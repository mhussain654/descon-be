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
    'document_approved' => 'documents',
    'document_rejected' => 'documents',
    'verified' => 'status',
    # The app has no profile screen to open from a notification.
    'profile_photo_approved' => 'none',
    'profile_photo_rejected' => 'none',
    'campaign_nomination' => 'status',
    'medical_next' => 'status',
    'medical_appointment' => 'status',
    'medical_appointment_changed' => 'status',
    'medical_unfit' => 'status',
    'medical_fit' => 'status',
    'medical_not_required' => 'status',
    'gamca_report_accepted' => 'status',
    'fee_pending' => 'payment',
    'voucher_expired' => 'payment',
    'payment_failed' => 'payment',
    'fee_paid' => 'status',
    'documents_shared_with_qatar_bu' => 'status',
    'qvc_appointment' => 'status',
    'qvc_appointment_changed' => 'status',
    'qvc_approved' => 'status',
    'qvc_re_medical' => 'status',
    'qvc_rejected' => 'status',
    'qvc_missed' => 'status',
    'e_number_processing' => 'status',
    'e_number_requested' => 'status',
    'e_number_received' => 'status',
    'biometric_completed' => 'status',
    'visa_stamping_case_prepared' => 'status',
    'visa_processing' => 'status',
    'visa_stamping_case_sent' => 'status',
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
  # Only on a staff message.
  belongs_to :app_announcement, optional: true

  before_validation :assign_public_id, on: :create

  validates :public_id, :dedupe_key, presence: true, uniqueness: true
  validates :message_code, inclusion: { in: MESSAGE_CODES }

  # In the candidate's list; the others were only pushed to the phone.
  scope :listed, -> { where(listed: true) }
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
