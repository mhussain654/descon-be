# frozen_string_literal: true

module CandidateNotifications
  # A notification's title and body in one language, in the wording developers
  # saved (CandidateNotificationSetting) or else the built-in one. A message with
  # a value missing (e.g. no protection date) uses its wording without details.
  # A staff-written message is shown exactly as written. Pass `settings` (rows by
  # message code) when wording many at once.
  class Content < ApplicationService
    def initialize(notification:, locale:, settings: nil)
      @notification = notification
      @locale = locale.to_s
      @settings = settings
    end

    def call
      return written_content if @notification.message_code == CandidateNotification::ANNOUNCEMENT_CODE

      { title: setting.wording('title', @locale), body: }
    end

    private

    def written_content
      { title: @notification.variables.dig('title', @locale), body: @notification.variables.dig('body', @locale) }
    end

    def setting
      @setting ||= if @settings
                     @settings[@notification.message_code] ||
                       CandidateNotificationSetting.with_defaults(@notification.message_code)
                   else
                     CandidateNotificationSetting.for(@notification.message_code)
                   end
    end

    # Filled in here rather than by I18n: the wording may come from the database.
    def body
      template = setting.wording('body', @locale)
      needed = template.scan(CandidateNotificationSetting::PLACEHOLDER).flatten.map(&:to_sym)
      return setting.wording('plain_body', @locale) unless needed.all? { |name| values.key?(name) }

      template.gsub(CandidateNotificationSetting::PLACEHOLDER) { values[Regexp.last_match(1).to_sym] }
    end

    # Blank values are left out, so their wording counts as missing.
    def values
      @values ||= @notification.variables.except('target').filter_map do |name, value|
        text = value.is_a?(Hash) ? value[@locale] : value
        [name.to_sym, text] if text.present?
      end.to_h
    end
  end
end
