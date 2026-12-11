# frozen_string_literal: true

# A refresh token another tab of the same browser replaced a moment ago
# (Authentication::RefreshService::ROTATION_GRACE): try again with the current cookie.
class RefreshTokenSupersededError < BaseError
  def initialize(message: nil)
    message ||= I18n.t('api.errors.refresh_token_superseded')
    super(code: 'refresh_token_superseded', message:, status: :conflict)
  end
end
