# frozen_string_literal: true

# A bulk SMS was started but no candidate matching the filters is left to send
# that message to (everyone has already been sent it).
class BulkSmsNothingToSendError < BaseError
  def initialize(message: nil)
    message ||= I18n.t('api.errors.bulk_sms_nothing_to_send')
    super(code: 'bulk_sms_nothing_to_send', message:, status: :unprocessable_content)
  end
end
