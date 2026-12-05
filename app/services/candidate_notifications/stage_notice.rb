# frozen_string_literal: true

module CandidateNotifications
  # The progress news that has no SMS of its own (CandidateSms::StageMessage
  # covers the rest, and its events are recorded too). Called by
  # CandidateWorkflows::TransitionSideEffectRecorder for a move that is not
  # silent, and by the services that record a result without a stage change.
  # Which of these reach the candidate is CandidateNotificationSetting's choice.
  class StageNotice < ApplicationService
    # Entering one of these is announced under the stage's own code. The fee stage
    # shares its message with the fee SMS, which goes out later or not at all.
    ANNOUNCED_STAGES = %w[
      verified campaign_nomination fee_pending fee_paid documents_shared_with_qatar_bu e_number_processing
      e_number_requested e_number_received biometric_completed visa_stamping_case_prepared visa_processing
      visa_stamping_case_sent mobilized
    ].freeze

    def initialize(history_entry:, context:, evidence:)
      @history_entry = history_entry
      @context = context
      @evidence = evidence
    end

    def call
      return self.class.qvc_outcome(latest_qvc_attempt) if stage_code == 'qvc_completed_outcome_received'

      message_code = ANNOUNCED_STAGES.include?(stage_code) ? stage_code : medical_message_code
      return unless message_code

      Record.call(assignment:, message_code:, dedupe_key: "#{message_code}:#{@history_entry.id}")
    end

    # Also used for a result recorded without a stage change, including a no-show.
    def self.qvc_outcome(attempt)
      message_code = attempt&.no_show? ? 'qvc_missed' : attempt&.outcome_code.presence&.then { |code| "qvc_#{code}" }
      return unless message_code

      Record.call(assignment: attempt.candidate_assignment, message_code:, dedupe_key: "qvc_outcome:#{attempt.id}")
    end

    # A candidate held as unfit who later passes (re-medical or appeal).
    def self.medical_fit(result)
      return unless result.outcome_code == 'fit'

      Record.call(assignment: result.candidate_assignment, message_code: 'medical_fit',
                  dedupe_key: "medical_fit:result:#{result.id}")
    end

    private

    # The medical stages differ per country, so they are matched by what they record.
    # With a date, and for an unfit result, CandidateSms::StageMessage has the message.
    def medical_message_code
      case @context[:destination_process_stage]&.action_type
      when 'medical_appointment' then 'medical_next' if @evidence['medical_appointment_date'].blank?
      when 'medical_outcome' then 'medical_fit' if @evidence['medical_outcome_code'] == 'fit'
      end
    end

    def latest_qvc_attempt = assignment.candidate_qvc_attempts.latest_first.first

    def stage_code = @context.fetch(:destination_stage).code

    def assignment = @context.fetch(:assignment)
  end
end
