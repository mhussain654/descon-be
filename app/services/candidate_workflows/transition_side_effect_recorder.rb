# frozen_string_literal: true

module CandidateWorkflows
  # rubocop:disable Metrics/ClassLength
  class TransitionSideEffectRecorder < ApplicationService
    NOTIFICATION_ONLY_STAGES = %w[verified fee_pending fee_paid mobilized].freeze

    def initialize(history_entry:, context:, transition:)
      @history_entry = history_entry
      @context = context
      @transition = transition
    end

    def call
      record_qvc_attempt!
      record_protection_record!
      record_outcome!
      record_flight_detail!
      notify_candidate! unless @transition[:silent]
      PostTransitionEventRecorder.call(
        history_entry: @history_entry,
        context: @context,
        transition: @transition
      )
    end

    private

    # The automatic call and the progress SMS, each a no-op for a stage without one. The fee stage's SMS
    # goes out from Payments::IssueFeeVoucherJob, once the candidate's KuickPay code has been texted to them.
    def notify_candidate!
      trigger_workflow_stage_call!
      CandidateSms::StageMessage.call(history_entry: @history_entry, context: @context, evidence:)
      record_stage_notification!
      issue_fee_voucher! if destination_stage_code == 'fee_pending'
    end

    # Stages announced in the app without an SMS of their own. The fee stage shares its
    # key with the fee SMS, which goes out later or not at all, so it is listed once.
    def record_stage_notification!
      return unless NOTIFICATION_ONLY_STAGES.include?(destination_stage_code)

      CandidateNotifications::Record.call(assignment:, message_code: destination_stage_code,
                                          dedupe_key: "#{destination_stage_code}:#{@history_entry.id}")
    end

    # Enqueued inside this transaction, like the call job: it only exists if the transition commits.
    def issue_fee_voucher!
      Payments::IssueFeeVoucherJob.perform_later(candidate_assignment_id: assignment.id,
                                                 history_entry_id: @history_entry.id)
    end

    # Enqueued unconditionally -- AiCalls::TriggerWorkflowStageCallService
    # itself checks whether the destination stage has an active script, so
    # this recorder doesn't need to know or care. Enqueuing inside this
    # transaction (Solid Queue is DB-backed) means the job only becomes
    # visible if the transition actually commits.
    def trigger_workflow_stage_call!
      AiCalls::TriggerWorkflowStageCallJob.perform_later(
        candidate_assignment_id: assignment.id, workflow_stage_code: destination_stage_code,
        request_id: @transition.fetch(:request_id), transitioned_at: @transition.fetch(:transitioned_at)
      )
    end

    def record_qvc_attempt!
      create_qvc_attempt! if destination_stage_code == 'qvc_appointment_booked'
      complete_qvc_attempt! if destination_stage_code == 'qvc_completed_outcome_received'
    end

    def create_qvc_attempt!
      attempt = assignment.candidate_qvc_attempts.create!(qvc_attempt_attributes)
      record_qvc_attempt_audit!(event: :scheduled, attempt:)
    end

    def complete_qvc_attempt!
      attempt = assignment.candidate_qvc_attempts.open_attempts.latest_first.first
      raise InvalidWorkflowTransitionError.new(field: 'candidate_workflow_transition.to_stage_code') if attempt.blank?

      update_qvc_attempt!(attempt)
      update_assignment_qvc_summary!

      record_qvc_attempt_audit!(event: :completed, attempt:)
    end

    def record_protection_record!
      record_protection_appearance! if destination_stage_code == 'appeared_for_protection'
    end

    def record_protection_appearance!
      protection_record.update!(
        appeared_on: Date.iso8601(evidence.fetch('appeared_for_protection_on')),
        appeared_recorded_at: @transition.fetch(:transitioned_at),
        appeared_recorded_by: @history_entry.actor || assignment.created_by
      )
    end

    def protection_record
      @protection_record ||= assignment.candidate_protection_record || assignment.build_candidate_protection_record
    end

    # Entering a medical-outcome stage (whatever its code in this process)
    # records the result; an unfit result then holds the candidate there.
    def record_outcome!
      record_medical_result!
      record_visa_decision!
    end

    def record_medical_result!
      return unless @context[:destination_process_stage]&.action_type == 'medical_outcome'

      result = assignment.candidate_medical_results.create!(medical_result_attributes)
      MedicalResultAuditRecorder.call(actor:, request_id: @transition.fetch(:request_id),
                                      context: { candidate:, assignment:, result: })
    end

    def medical_result_attributes
      {
        candidate_stage_history: @history_entry, recorded_by: actor, note: @history_entry.note,
        outcome_code: evidence.fetch('medical_outcome_code'),
        result_date: Date.iso8601(evidence.fetch('medical_result_date'))
      }
    end

    def record_visa_decision!
      return unless destination_stage_code == 'visa_issued_or_rejected'

      decision = assignment.candidate_visa_decisions.create!(visa_decision_attributes)
      VisaDecisionAuditRecorder.call(
        actor:,
        request_id: @transition.fetch(:request_id),
        context: { candidate:, assignment:, decision: }
      )
    end

    def visa_decision_attributes
      {
        candidate_stage_history: @history_entry,
        recorded_by: actor,
        outcome_code: evidence.fetch('visa_outcome_code'),
        decision_date: Date.iso8601(evidence.fetch('visa_outcome_date')),
        rejection_reason_code: evidence['rejection_reason_code']
      }
    end

    def record_flight_detail!
      create_flight_detail! if destination_stage_code == 'flight_details_uploaded'
      mobilize_flight_detail! if destination_stage_code == 'mobilized'
    end

    def create_flight_detail!
      detail = assignment.create_candidate_flight_detail!(flight_detail_attributes)
      record_flight_detail_audit!(event: :recorded, detail:)
    end

    def flight_detail_attributes
      {
        candidate_stage_history: @history_entry,
        recorded_by: actor,
        airline: evidence.fetch('airline'),
        flight_number: evidence.fetch('flight_reference'),
        sector: evidence['sector'],
        flight_departure_at: DateTime.iso8601(evidence.fetch('flight_date'))
      }
    end

    def mobilize_flight_detail!
      detail = assignment.candidate_flight_detail
      raise InvalidWorkflowTransitionError.new(field: 'candidate_workflow_transition.to_stage_code') if detail.blank?

      detail.update!(
        mobilized_on: Date.iso8601(evidence.fetch('mobilized_on')),
        mobilized_stage_history: @history_entry,
        mobilized_recorded_by: actor
      )
      record_flight_detail_audit!(event: :mobilized, detail:)
    end

    def record_flight_detail_audit!(event:, detail:)
      FlightDetailAuditRecorder.call(
        event:,
        actor:,
        request_id: @transition.fetch(:request_id),
        context: { candidate:, assignment:, detail: }
      )
    end

    def next_attempt_number
      assignment.candidate_qvc_attempts.maximum(:attempt_number).to_i + 1
    end

    def qvc_attempt_attributes
      {
        scheduled_by: actor,
        attempt_number: next_attempt_number,
        appointment_date: Date.iso8601(evidence.fetch('appointment_date')),
        center_name: evidence['qvc_center_name'],
        center_address: evidence['qvc_center_address'],
        appointment_time: evidence['qvc_appointment_time'],
        internal_note: @history_entry.note
      }
    end

    def record_qvc_attempt_audit!(event:, attempt:)
      QvcAttemptAuditRecorder.call(
        event:,
        actor: @history_entry.actor,
        request_id: @transition.fetch(:request_id),
        context: { candidate:, assignment:, attempt: }
      )
    end

    def actor
      @history_entry.actor || assignment.created_by
    end

    def update_qvc_attempt!(attempt)
      attempt.update!(
        outcome_code: normalized_qvc_outcome_code(evidence.fetch('qvc_outcome_code')),
        outcome_recorded_at: transitioned_at,
        outcome_recorded_by: actor,
        internal_note: @history_entry.note
      )
    end

    def update_assignment_qvc_summary!
      assignment.update!(
        qvc_outcome_code: normalized_qvc_outcome_code(evidence.fetch('qvc_outcome_code')),
        qvc_outcome_date: transitioned_at.to_date,
        updated_at: transitioned_at
      )
    end

    def transitioned_at
      @transition.fetch(:transitioned_at)
    end

    def normalized_qvc_outcome_code(value)
      normalized = value.to_s.strip.downcase
      return 're_medical' if normalized == 're_medical_required'

      normalized
    end

    def destination_stage_code
      @context.fetch(:destination_stage).code
    end

    def assignment
      @context.fetch(:assignment)
    end

    def candidate
      @context.fetch(:candidate)
    end

    def evidence
      @transition.fetch(:evidence)
    end
  end
  # rubocop:enable Metrics/ClassLength
end
