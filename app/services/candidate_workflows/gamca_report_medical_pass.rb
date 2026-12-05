# frozen_string_literal: true

module CandidateWorkflows
  # A KSA candidate who uploaded a GAMCA / Wafid medical report that staff
  # approved needs no medical booked: from Verified (the stage just before the
  # medical) they pass "GAMCA/Wafid Medical Pending" and "Medical
  # Completed" with a Fit result dated the day the report was approved, and
  # FeeStageOpener then opens the fee stage as for any fit candidate (the fee
  # SMS and call go out as usual). The medical moves are silent
  # (MedicalStageBypass): no appointment SMS or call for a medical never booked.
  # The one thing said about it is the app notification `gamca_report_accepted`,
  # when a developer has switched it on.
  #
  # Does nothing unless the candidate is at that point, in a process with those
  # stages, and their current report is approved. Returns true when it moved them.
  class GamcaReportMedicalPass < ApplicationService
    REPORT_CODE = 'gamca_medical_report'
    APPOINTMENT_STAGE_CODE = 'gamca_medical_pending'
    OUTCOME_STAGE_CODE = 'gamca_medical_completed'
    REASON_CODE = 'auto_gamca_report_approved'
    TIME_ZONE = 'Asia/Karachi'

    def initialize(candidate:, actor:, request_id:)
      @candidate = candidate
      @actor = actor
      @request_id = request_id
    end

    def call
      return false unless @candidate.active? && medical_next? && approved_report

      MedicalStageBypass.call(candidate: @candidate, actor: recorder, outcome_code: 'fit', result_date:,
                              reason_code: REASON_CODE, request_id: @request_id)
      notify_candidate
      true
    end

    private

    def notify_candidate
      CandidateNotifications::Record.call(assignment:, message_code: 'gamca_report_accepted',
                                          dedupe_key: "gamca_report_accepted:#{assignment.id}")
    end

    def assignment
      @assignment ||= @candidate.current_assignment
    end

    # The medical appointment is the candidate's very next stage, and the medical outcome the one after it.
    def medical_next?
      return false if assignment.blank?

      process = assignment.mobilization_process
      appointment = process.stage_with_code(APPOINTMENT_STAGE_CODE)
      outcome = process.stage_with_code(OUTCOME_STAGE_CODE)
      appointment.present? && outcome.present? && outcome.position == appointment.position + 1 &&
        assignment.next_process_stage&.id == appointment.id
    end

    def approved_report
      return @approved_report if defined?(@approved_report)

      @approved_report = assignment.candidate_documents.current_version.joins(:document_type)
                                   .find_by(document_types: { code: REPORT_CODE }, status_code: 'verified')
    end

    def result_date = approved_report.verified_at.in_time_zone(TIME_ZONE).to_date

    # The medical result needs someone to record it: whoever triggered this, else the report's approver.
    def recorder = @actor || approved_report.verified_by
  end
end
