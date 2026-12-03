# frozen_string_literal: true

module CandidateNotifications
  # Adds one notification to a candidate's in-app list. Safe to call twice for the
  # same event (`dedupe_key`) and inside the caller's transaction. Independent of
  # SMS: switching an SMS off does not stop the notification. A message without
  # in-app wording (a custom SMS) records nothing, as does an inactive candidate.
  class Record < ApplicationService
    def initialize(assignment:, message_code:, dedupe_key:, variables: {})
      @assignment = assignment
      @message_code = message_code.to_s
      @dedupe_key = dedupe_key
      @variables = variables
    end

    def call
      return unless CandidateNotification::MESSAGE_CODES.include?(@message_code) && @assignment.candidate.active?

      # ON CONFLICT DO NOTHING: a unique violation would abort the caller's whole transaction.
      CandidateNotification.insert_all([row], unique_by: :dedupe_key) # rubocop:disable Rails/SkipsModelValidations -- the row is built complete here
    end

    private

    def row
      {
        public_id: SecureRandom.uuid, candidate_id: @assignment.candidate_id,
        candidate_assignment_id: @assignment.id, message_code: @message_code,
        dedupe_key: @dedupe_key, variables: @variables.stringify_keys
      }
    end
  end
end
