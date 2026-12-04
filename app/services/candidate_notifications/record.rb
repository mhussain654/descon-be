# frozen_string_literal: true

module CandidateNotifications
  # Adds one notification to a candidate's in-app list and pushes it to their
  # phone. Safe to call twice for the same event (`dedupe_key`) and inside the
  # caller's transaction: Solid Queue is DB-backed, so the push only exists if
  # that transaction commits. Independent of SMS: switching an SMS off does not
  # stop the notification. A message without in-app wording (a custom SMS) or
  # one that is not news (CandidateNotification::NOT_ANNOUNCED_CODES) records
  # nothing, as does an inactive candidate.
  class Record < ApplicationService
    def initialize(assignment:, message_code:, dedupe_key:, variables: {})
      @assignment = assignment
      @message_code = message_code.to_s
      @dedupe_key = dedupe_key
      @variables = variables
    end

    def call
      return unless announced? && @assignment.candidate.active?

      id = insert
      PushNotifications::DeliveryJob.perform_later(candidate_notification_id: id) if id && push?
    end

    private

    def announced?
      CandidateNotification::MESSAGE_CODES.include?(@message_code) &&
        CandidateNotification::NOT_ANNOUNCED_CODES.exclude?(@message_code)
    end

    def push? = PushNotifications::Configuration.enabled?

    # ON CONFLICT DO NOTHING: a unique violation would abort the caller's whole transaction.
    # Returns the new row's id, or nil when the event was already listed.
    def insert
      CandidateNotification.insert_all([row], unique_by: :dedupe_key, returning: :id).rows.flatten.first # rubocop:disable Rails/SkipsModelValidations -- the row is built complete here
    end

    def row
      {
        public_id: SecureRandom.uuid, candidate_id: @assignment.candidate_id,
        candidate_assignment_id: @assignment.id, message_code: @message_code,
        dedupe_key: @dedupe_key, variables: @variables.stringify_keys
      }
    end
  end
end
