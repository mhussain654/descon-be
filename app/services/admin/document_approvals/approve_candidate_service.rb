# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # Approves one ready candidate: every document marked ready and their bank
    # details, each through its own decision service (so the audit entries, app
    # notices and automatic stage moves are those of a single approval), then
    # moves them from Documents Verified to their country's medical appointment
    # with the details entered for the whole batch. All or nothing: an error
    # leaves the candidate exactly as they were.
    class ApproveCandidateService < ApplicationService
      NOT_READY = 'documents_not_ready'
      # The country only labels the preview's rows.
      PRELOADS = (ReadyQuery::ASSESSMENT_PRELOADS - [:country]).freeze

      Result = Data.define(:skip_reason, :stage_code)

      def initialize(actor:, candidate:, evidence:, request_id:)
        @actor = actor
        @candidate = candidate
        @evidence = evidence
        @request_id = request_id
      end

      def call
        CandidateAssignment.transaction do
          @candidate.current_assignment&.lock!
          assessment = fresh_assessment
          reason = assessment ? assessment.skip_reason : NOT_READY
          next Result.new(skip_reason: reason, stage_code: nil) if reason

          approve!(assessment)
          move_to_medical!
          Result.new(skip_reason: nil, stage_code: assignment.current_workflow_stage.code)
        end
      end

      private

      def fresh_assessment
        ready = ReadyQuery.new(scope: Candidate.where(id: @candidate.id)).page(limit: 1, preloads: PRELOADS).first
        ready && Assessment.new(ready)
      end

      def approve!(assessment)
        assessment.documents_to_approve.each do |document|
          DocumentReviews::DecisionService.call(actor: @actor, decision: 'verified', document:, request_id: @request_id)
        end
        return unless assessment.bank_detail.status_code == 'submitted'

        CandidateBankDetails::DecisionService.call(actor: @actor, candidate: fresh_candidate, decision: 'verified',
                                                   request_id: @request_id)
      end

      # Each step moves the candidate, so the next one starts from a fresh copy.
      def fresh_candidate = Candidate.find(@candidate.id)

      def assignment = fresh_candidate.current_assignment

      def move_to_medical!
        current = assignment
        following = current.next_process_stage
        return unless current.current_workflow_stage.code == 'verified' &&
                      following&.action_type == Assessment::MEDICAL_APPOINTMENT

        ::CandidateWorkflows::TransitionService.call(
          actor: @actor, candidate: fresh_candidate, to_stage_code: following.workflow_stage.code,
          request_id: @request_id, expected_current_stage_code: 'verified', evidence: @evidence
        )
      end
    end
  end
end
