# frozen_string_literal: true

module CandidateNotifications
  # Records one event for a candidate as developers have set it up
  # (CandidateNotificationSetting): in the app's list, pushed to the phone, both
  # or neither. Safe to call twice for the same event (`dedupe_key`) and inside
  # the caller's transaction: Solid Queue is DB-backed, so the push only exists
  # if that transaction commits. Independent of SMS: switching an SMS off does not
  # stop the notification. A message without in-app wording (a custom SMS) records
  # nothing, as does an inactive candidate.
  class Record < ApplicationService
    def initialize(assignment:, message_code:, dedupe_key:, variables: {})
      @assignment = assignment
      @message_code = message_code.to_s
      @dedupe_key = dedupe_key
      @variables = variables
    end

    def call
      return unless CandidateNotifications::Catalog::CODES.include?(@message_code) && @assignment.candidate.active?

      setting = CandidateNotificationSetting.for(@message_code)
      return unless setting.in_app_enabled || setting.push_enabled

      id = create_once(listed: setting.in_app_enabled)
      PushNotifications::DeliveryJob.perform_later(candidate_notification_id: id) if id && push?(setting)
    end

    private

    def push?(setting) = setting.push_enabled && PushNotifications::Configuration.enabled?

    # ON CONFLICT DO NOTHING: a unique violation would abort the caller's whole transaction.
    # Returns the new row's id, or nil when the event was already recorded.
    def create_once(listed:)
      CandidateNotification.insert_all([row.merge(listed:)], unique_by: :dedupe_key, returning: :id).rows.flatten.first # rubocop:disable Rails/SkipsModelValidations -- the row is built complete here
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
