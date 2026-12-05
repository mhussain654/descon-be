# frozen_string_literal: true

module CandidateNotifications
  # Every automatic notification there is, grouped as the admin page lists them.
  # DEFAULT_ON are the ones switched on until a developer chooses otherwise: the
  # dates, the things the candidate has to do, and the visa and flight news.
  module Catalog
    GROUPS = {
      documents: %w[registered documents_submitted document_approved document_rejected verified
                    profile_photo_approved profile_photo_rejected campaign_nomination],
      medical: %w[medical_next medical_appointment medical_appointment_changed medical_fit medical_unfit
                  medical_not_required gamca_report_accepted],
      fee: %w[fee_pending voucher_expired payment_failed fee_paid],
      qvc: %w[documents_shared_with_qatar_bu qvc_appointment qvc_appointment_changed qvc_approved qvc_re_medical
              qvc_rejected qvc_missed],
      visa: %w[e_number_processing e_number_requested e_number_received biometric_completed
               visa_stamping_case_prepared visa_processing visa_stamping_case_sent visa_issued visa_rejected],
      travel: %w[protection_call ticket_and_flight_details ticket_handover flight_details flight_details_changed
                 mobilized]
    }.freeze

    CODES = GROUPS.values.flatten.freeze

    DEFAULT_ON = %w[
      document_rejected verified medical_appointment medical_appointment_changed fee_pending fee_paid
      qvc_appointment qvc_appointment_changed visa_issued visa_rejected protection_call flight_details
      flight_details_changed
    ].freeze

    def self.group_of(code) = GROUPS.find { |_group, codes| codes.include?(code) }.first

    def self.default_on?(code) = DEFAULT_ON.include?(code)
  end
end
