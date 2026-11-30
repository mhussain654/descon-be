# frozen_string_literal: true

class SmsTemplate
  # The code a developer-added SMS gets from its name: "Kit reminder" ->
  # kit_reminder, or kit_reminder_2 when that is taken. A name with no Latin
  # letters gives custom_sms; one matching a built-in code gets _sms added.
  class CustomCode
    MAX_BASE_LENGTH = 45

    def initialize(name) = @name = name.to_s

    def available_code
      taken = SmsTemplate.where('message_code LIKE ?', "#{SmsTemplate.sanitize_sql_like(base)}%").pluck(:message_code)
      return base unless taken.include?(base)

      "#{base}_#{(2..).find { |number| taken.exclude?("#{base}_#{number}") }}"
    end

    private

    def base
      @base ||= begin
        code = @name.parameterize(separator: '_').first(MAX_BASE_LENGTH).delete_suffix('_').presence || 'custom_sms'
        SmsTemplate::MESSAGE_CODES.include?(code) ? "#{code}_sms" : code
      end
    end
  end
end
