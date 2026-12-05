# frozen_string_literal: true

module Candidates
  # One in-app notification, worded in both languages so the app can switch
  # between them without asking again.
  class NotificationSerializer
    LOCALES = %w[en ur].freeze

    # `settings`: the saved notification settings by message code, loaded once for a list.
    def initialize(notification, settings:)
      @notification = notification
      @settings = settings
    end

    def as_json(*)
      content = LOCALES.index_with do |locale|
        CandidateNotifications::Content.call(notification: @notification, locale:, settings: @settings)
      end

      {
        id: @notification.public_id, message_code: @notification.message_code, target: @notification.target,
        title: content.transform_values { |text| text[:title] },
        body: content.transform_values { |text| text[:body] },
        read: @notification.read?, created_at: @notification.created_at.utc.iso8601
      }
    end
  end
end
