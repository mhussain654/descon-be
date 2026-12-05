# frozen_string_literal: true

module CandidateWorkflows
  # Staff skip the medical for a candidate the client waives it for (it is
  # expensive, so only some candidates take it). Allowed while the medical is
  # the candidate's next step; both medical stages are passed and the result is
  # recorded as `not_required` with the staff member's reason, which is saved on
  # the stage history and in the medical result's audit entry. The candidate
  # then moves on to the fee stage as after a fit result.
  class MedicalSkipService < ApplicationService
    REASON_CODE = 'medical_skipped'
    REASON_LENGTH = (3..500)
    TIME_ZONE = 'Asia/Karachi'

    def initialize(actor:, candidate:, reason:, request_id:)
      @actor = actor
      @candidate = candidate
      @reason = reason.to_s.squish
      @request_id = request_id
    end

    def call
      validate_actor!
      validate_reason!
      CandidateAssignment.transaction do
        assignment = locked_assignment
        raise InvalidWorkflowTransitionError.new(field: 'medical_skip') unless MedicalStageBypass.available?(assignment)

        bypass!
        notify_candidate(assignment)
      end
      StateSnapshotService.call(candidate: @candidate)
    end

    private

    def validate_actor!
      raise InactiveAccountError unless @actor&.active_staff_account?
      raise ForbiddenError unless @actor.permission?('manage_workflow')
    end

    def validate_reason!
      return if REASON_LENGTH.cover?(@reason.length)

      raise ValidationError.new(field: 'medical_skip.reason',
                                message: I18n.t('api.errors.medical_skip_reason_required'))
    end

    def locked_assignment
      candidate = Candidate.lock.find(@candidate.id)
      raise InactiveAccountError unless candidate.active?

      assignment = candidate.current_assignment
      raise NoCurrentAssignmentError if assignment.blank?

      CandidateAssignment.lock.find(assignment.id)
    end

    def notify_candidate(assignment)
      CandidateNotifications::Record.call(assignment:, message_code: 'medical_not_required',
                                          dedupe_key: "medical_not_required:#{assignment.id}")
    end

    def bypass!
      MedicalStageBypass.call(
        candidate: @candidate, actor: @actor, outcome_code: 'not_required',
        result_date: Time.current.in_time_zone(TIME_ZONE).to_date, reason_code: REASON_CODE,
        request_id: @request_id, note: @reason
      )
    end
  end
end
