# frozen_string_literal: true

module Candidates
  module DocumentSubmissions
    # A KSA candidate at "GAMCA/Wafid Medical Pending" uploads their medical
    # report from the app's Status tab. Their other documents were reviewed
    # long ago, so the report goes straight to staff review on upload: it is
    # sent as a submission of its own, with no separate submit step.
    #
    # The report is marked required on that submission because it is the one
    # thing staff must review there; it is what puts the submission in the
    # review queue (Admin::DocumentReviewQueueStatusFilter counts required
    # items). Approving it does not move the candidate: staff still record the
    # medical result themselves (client decision, Dec 2026).
    #
    # Runs inside the upload's transaction. Does nothing for any other
    # document or stage, where the usual upload-then-submit flow applies.
    class MedicalReportSubmission < ApplicationService
      REPORT_CODE = CandidateWorkflows::GamcaReportMedicalPass::REPORT_CODE
      STAGE_CODE = CandidateWorkflows::GamcaReportMedicalPass::APPOINTMENT_STAGE_CODE

      REVIEW_STATUS = 'under_verification'

      def initialize(candidate:, document:, request_id:)
        @candidate = candidate
        @document = document
        @request_id = request_id
      end

      def call
        return unless report_at_medical_stage?

        @document.update!(status_code: REVIEW_STATUS)
        submission = assignment.candidate_document_submissions.create!(request_id: @request_id,
                                                                       submitted_at: Time.current)
        submission.submission_items.create!(candidate_document: @document, requirement_code: REPORT_CODE,
                                            required: true)
        record_audit!(submission)
        schedule_submitted_sms!(submission)
      end

      private

      def assignment = @document.candidate_assignment

      def report_at_medical_stage?
        @document.document_type.code == REPORT_CODE && assignment.current_workflow_stage&.code == STAGE_CODE
      end

      def record_audit!(submission)
        SubmissionAuditCreator.call(
          candidate: @candidate, candidate_assignment: assignment, submission:, request_id: @request_id,
          metadata: {
            candidate_public_id: @candidate.public_id, candidate_assignment_public_id: assignment.public_id,
            submission_public_id: submission.public_id, submitted_document_count: 1,
            submitted_requirement_codes: [REPORT_CODE]
          }
        )
      end

      # The same confirmation every other submission gets.
      def schedule_submitted_sms!(submission)
        CandidateSms::ScheduleDelivery.call(assignment:, message_code: 'documents_submitted',
                                            dedupe_key: "documents_submitted:#{submission.id}")
      end
    end
  end
end
