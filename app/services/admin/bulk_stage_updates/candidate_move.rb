# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # Moves one candidate of a bulk stage update through the very service their
    # own page uses for that stage, so every check, record, audit event, SMS,
    # app notice, robocall and automatic next step (the fee voucher after a fit
    # result) happens exactly as for a single move. `expected_current_stage_code`
    # is the stage staff picked: a candidate moved by someone else meanwhile is
    # refused as stale. Raises the move's own error when it is refused.
    class CandidateMove < ApplicationService
      def initialize(actor:, candidate:, bulk_stage_update:, request_id:)
        @actor = actor
        @candidate = candidate
        @batch = bulk_stage_update
        @request_id = request_id
      end

      def call
        case ::MobilizationProcesses::Definitions.action_type_for(@batch.to_stage_code)
        when 'medical_outcome' then record_medical_result
        when 'qvc_appointment' then schedule_qvc
        when 'qvc_outcome' then record_qvc_outcome
        when 'mobilization' then mobilize
        else transition
        end
      end

      private

      def common
        { actor: @actor, candidate: @candidate, request_id: @request_id, note: @batch.note,
          expected_current_stage_code: @batch.from_stage_code }
      end

      def evidence = @batch.evidence

      def record_medical_result
        ::CandidateWorkflows::MedicalResults::RecordService.call(
          **common, outcome_code: evidence['medical_outcome_code'], result_date: evidence['medical_result_date']
        )
      end

      def schedule_qvc
        ::CandidateWorkflows::QvcAttempts::ScheduleService.call(
          **common, appointment_date: evidence['appointment_date'], center_name: evidence['qvc_center_name'],
                    center_address: evidence['qvc_center_address'], appointment_time: evidence['qvc_appointment_time']
        )
      end

      # The open attempt is the one booked at the QVC appointment stage.
      def record_qvc_outcome
        attempt = @candidate.current_assignment.candidate_qvc_attempts.open_attempts.latest_first.first
        raise InvalidWorkflowTransitionError.new(field: 'bulk_stage_update.to_stage_code') if attempt.nil?

        ::CandidateWorkflows::QvcAttempts::OutcomeService.call(
          **common, qvc_attempt_public_id: attempt.public_id, outcome_code: evidence['qvc_outcome_code']
        )
      end

      def mobilize
        ::CandidateWorkflows::FlightDetails::MobilizeService.call(**common, mobilized_on: evidence['mobilized_on'])
      end

      def transition
        ::CandidateWorkflows::TransitionService.call(**common, to_stage_code: @batch.to_stage_code, evidence:)
      end
    end
  end
end
