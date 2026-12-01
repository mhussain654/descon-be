# frozen_string_literal: true

module CandidateWorkflows
  # Takes a candidate past their process's medical without one being booked:
  # into the medical-appointment stage (when it is still ahead) and then into
  # the medical-outcome stage with the given result. Both moves are silent --
  # no appointment SMS or call for a medical that never happens -- and
  # FeeStageOpener then opens the fee stage as for any passed medical, with
  # the usual fee notice. Used by GamcaReportMedicalPass and MedicalSkipService.
  class MedicalStageBypass < ApplicationService
    APPOINTMENT = 'medical_appointment'
    OUTCOME = 'medical_outcome'

    # Whether the medical is the candidate's next step: the appointment stage
    # next with the outcome stage right after it, or the outcome stage next.
    def self.available?(assignment)
      return false if assignment.blank?

      next_stage = assignment.next_process_stage
      return false if next_stage.blank?
      return true if next_stage.action_type == OUTCOME

      next_stage.action_type == APPOINTMENT &&
        assignment.mobilization_process.next_stage_after(next_stage)&.action_type == OUTCOME
    end

    # rubocop:disable Metrics/ParameterLists
    def initialize(candidate:, actor:, outcome_code:, result_date:, reason_code:, request_id:, note: nil)
      # rubocop:enable Metrics/ParameterLists
      @candidate = candidate
      @actor = actor
      @outcome_code = outcome_code
      @result_date = result_date
      @reason_code = reason_code
      @request_id = request_id
      @note = note
    end

    def call
      move_to_next if next_action_type == APPOINTMENT
      move_to_next(evidence: { 'medical_outcome_code' => @outcome_code, 'medical_result_date' => @result_date.iso8601 })
    end

    private

    def assignment = @candidate.current_assignment.reload

    def next_process_stage = assignment.next_process_stage

    def next_action_type = next_process_stage&.action_type

    def move_to_next(evidence: {})
      stage_code = WorkflowStage.where(id: next_process_stage.workflow_stage_id).pick(:code)
      TransitionService.call(
        actor: @actor, candidate: @candidate, to_stage_code: stage_code, evidence:, note: @note,
        request_id: "#{@request_id}:#{stage_code}", reason_code: @reason_code, silent: true,
        validate_permissions: false
      )
    end
  end
end
