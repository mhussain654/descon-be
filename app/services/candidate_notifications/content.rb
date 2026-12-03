# frozen_string_literal: true

module CandidateNotifications
  # A notification's title and body in one language. A message with a value
  # missing (e.g. no protection date) uses its `body_without_details` wording.
  # A staff-written message is shown exactly as written.
  class Content < ApplicationService
    SCOPE = 'candidate_notifications'

    def initialize(notification:, locale:)
      @notification = notification
      @locale = locale.to_s
    end

    def call
      return written_content if @notification.message_code == CandidateNotification::ANNOUNCEMENT_CODE

      { title: translate('title'), body: }
    end

    private

    def written_content
      { title: @notification.variables.dig('title', @locale), body: @notification.variables.dig('body', @locale) }
    end

    # Checked here: I18n leaves "%{date}" in the text when given no values at all.
    def body
      template = translate('body')
      needed = template.scan(/%\{(\w+)\}/).flatten.map(&:to_sym)
      return translate('body_without_details') unless needed.all? { |name| values.key?(name) }

      needed.empty? ? template : translate('body', **values)
    end

    # Blank values are left out, so their wording counts as missing.
    def values
      @values ||= @notification.variables.except('target').filter_map do |name, value|
        text = value.is_a?(Hash) ? value[@locale] : value
        [name.to_sym, text] if text.present?
      end.to_h
    end

    def translate(key, **values)
      I18n.t("#{SCOPE}.#{@notification.message_code}.#{key}", locale: @locale, raise: true, **values)
    end
  end
end
