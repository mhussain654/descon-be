# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # What approving one ready candidate would do: why they can't be approved
    # yet (`skip_reason`), and the stage they would be left at. Reads only what
    # ReadyQuery::ASSESSMENT_PRELOADS loads, so a whole list is assessed without a query per
    # candidate. The approval itself (ApproveCandidateService) still goes through
    # every workflow check.
    class Assessment
      GAMCA_PASS = ::CandidateWorkflows::GamcaReportMedicalPass
      MEDICAL_APPOINTMENT = 'medical_appointment'
      BANK_DETAIL_SKIP_REASONS = { nil => 'bank_details_missing', 'rejected' => 'bank_details_rejected' }.freeze

      attr_reader :candidate, :assignment

      # `catalog`: StageCatalog, shared by a list.
      def initialize(candidate, catalog: StageCatalog.new)
        @candidate = candidate
        @assignment = candidate.current_assignment
        @catalog = catalog
      end

      def submitted_documents
        @submitted_documents ||= assignment.candidate_documents.select do |document|
          document.current_version? && document.submission_item
        end
      end

      def required_documents = submitted_documents.select { |document| document.submission_item.required }

      # Everything marked ready, optional documents too.
      def documents_to_approve = submitted_documents.select(&:awaiting_approval?)

      def bank_detail = assignment.current_bank_detail

      def skip_reason
        status = bank_detail&.status_code
        return BANK_DETAIL_SKIP_REASONS[status] if BANK_DETAIL_SKIP_REASONS.key?(status)

        'expired_pcc' if required_documents.any? { |document| expired_police_character?(document) }
      end

      # The stage code they would be left at: from the document stages, their
      # country's medical appointment, or past the medical with an approved GAMCA
      # report; anyone already further on stays where they are.
      def stage_code
        return stage_after_medical(reached_index + 2) if passes_medical?
        return following_stage.code if appointment_next?

        stages[reached_index].code
      end

      def moves? = stage_code != assignment.current_workflow_stage.code

      # Whether approving moves them to their country's medical appointment, which needs the appointment's details.
      def books_appointment? = !passes_medical? && appointment_next?

      private

      def stages = @stages ||= @catalog.stages_for(assignment.mobilization_process_id)

      def stage_index(code) = stages.index { |stage| stage.code == code } || 0

      # Where verified documents alone bring them.
      def reached_index
        @reached_index ||= [stage_index(assignment.current_workflow_stage.code), stage_index('verified')].max
      end

      def following_stage = stages[reached_index + 1]

      def appointment_next?
        stages[reached_index].code == 'verified' && following_stage&.action_type == MEDICAL_APPOINTMENT
      end

      def expired_police_character?(document)
        document.document_type.code == CandidateDocument::PCC_REQUIREMENT_CODE &&
          document.compliance_status == 'expired'
      end

      def passes_medical?
        next_codes = stages[reached_index + 1, 2].to_a.map(&:code)
        return false unless next_codes == [GAMCA_PASS::APPOINTMENT_STAGE_CODE, GAMCA_PASS::OUTCOME_STAGE_CODE]

        submitted_documents.any? { |document| approved_medical_report?(document) }
      end

      def approved_medical_report?(document)
        document.document_type.code == GAMCA_PASS::REPORT_CODE &&
          (document.status_code == 'verified' || document.awaiting_approval?)
      end

      # A passed medical opens the fee stage when it comes next (FeeStageOpener).
      def stage_after_medical(outcome_index)
        fee_stage_code = ::CandidateWorkflows::FeeStageOpener::FEE_STAGE_CODE
        stages[outcome_index + 1]&.code == fee_stage_code ? fee_stage_code : stages[outcome_index].code
      end
    end
  end
end
