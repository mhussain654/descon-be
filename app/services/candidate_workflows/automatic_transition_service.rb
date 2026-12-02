# frozen_string_literal: true

module CandidateWorkflows
  # Advances a candidate, one step at a time along their own process, up to the
  # stage an event implies (stopping early at any step whose prerequisites
  # aren't met). An event whose target isn't in the candidate's process -- or
  # is already behind them -- does nothing. A target listed as several codes is
  # the first of them the candidate's process has.
  #
  # Moves that need nothing typed and no decision from staff happen here, so
  # staff only act where they have something to enter (client request, Nov 2026):
  # approved documents carry on to Verified (the medical comes next), and a paid fee carries on
  # to the first step of the country's next phase -- Tasheer registration (KSA)
  # or the visa (UAE, Oman and the common process). A Qatar candidate stays at
  # Fee Paid: staff must share the documents with the Qatar BU first and then
  # confirm "Documents Shared with Qatar BU" themselves. After approved
  # documents, a KSA candidate whose GAMCA / Wafid report was approved also
  # passes the medical stages (CandidateWorkflows::GamcaReportMedicalPass).
  class AutomaticTransitionService < ApplicationService
    EVENT_TARGETS = {
      assignment_created: 'documents_pending',
      documents_uploaded: 'documents_uploaded',
      documents_submitted: 'under_verification',
      documents_reviewed: 'verified',
      fee_paid: %w[e_number_processing visa_processing fee_paid]
    }.freeze

    def initialize(candidate:, event:, actor: nil, request_id: nil)
      @candidate = candidate
      @event = event.to_sym
      @actor = actor
      @request_id = request_id
    end

    def call
      return if assignment.blank? || !@candidate.active?
      return assignment.current_workflow_stage if stays_at_current_stage?

      advance_one_stage! while current_position < target_process_stage.position && advanceable_next_stage
      pass_medical_with_approved_report if @event == :documents_reviewed
      assignment.current_workflow_stage
    end

    private

    def assignment
      @assignment ||= @candidate.current_assignment
    end

    def pass_medical_with_approved_report
      return unless GamcaReportMedicalPass.call(candidate: @candidate, actor: @actor, request_id: transition_request_id)

      assignment.reload
    end

    # The store reviewer account stays at Enrolled (see StoreReview::Account).
    def stays_at_current_stage?
      target_process_stage.blank? || StoreReview::Account.candidate?(@candidate)
    end

    def current_position
      assignment.current_mobilization_process_stage.position
    end

    # The next stage in the candidate's process, if its prerequisites are met.
    def advanceable_next_stage
      next_process_stage = assignment.next_process_stage
      return if next_process_stage.blank?

      next_stage = WorkflowStage.find(next_process_stage.workflow_stage_id)
      next_stage if next_stage_allowed?(next_stage)
    end

    def advance_one_stage!
      next_process_stage = assignment.next_process_stage
      transition_to_next_stage!(WorkflowStage.find(next_process_stage.workflow_stage_id), next_process_stage)
      assignment.reload
    end

    def target_process_stage
      return @target_process_stage if defined?(@target_process_stage)

      process = assignment.mobilization_process
      @target_process_stage = Array(EVENT_TARGETS.fetch(@event)).lazy.filter_map do |code|
        process.stage_with_code(code)
      end.first
    end

    def next_stage_allowed?(next_stage)
      TransitionService.transition_prerequisite_result(
        candidate: @candidate,
        assignment:,
        destination_stage: next_stage
      ).allowed
    end

    # A concurrent writer may have already moved the candidate past this step;
    # that's fine -- only re-raise if they're still behind it.
    def transition_to_next_stage!(next_stage, next_process_stage)
      TransitionService.call(actor: @actor, candidate: @candidate, to_stage_code: next_stage.code,
                             request_id: transition_request_id, reason_code:, validate_permissions: false)
    rescue InvalidWorkflowTransitionError
      assignment.reload
      raise unless current_position >= next_process_stage.position
    end

    def transition_request_id
      @request_id.presence || "workflow-auto-#{@event}-#{assignment.public_id}"
    end

    def reason_code
      "auto_#{@event}"
    end
  end
end
