# frozen_string_literal: true

module Authentication
  # A staff sign-in or refresh: the access token and who it is for. The refresh token is
  # never in the body; it is set as an HttpOnly cookie (StaffRefreshCookie).
  class SessionSerializer
    def initialize(payload, message: nil)
      @payload = payload
      @message = message
    end

    def as_json(*)
      {
        access_token: @payload.fetch(:access_token),
        token_type: 'Bearer',
        expires_in: Authentication::TokenIssuer::ACCESS_TOKEN_TTL.to_i,
        message: @message,
        session: session_payload,
        user: Users::ProfileSerializer.new(@payload.fetch(:user)).as_json
      }.compact
    end

    private

    def session_payload
      { id: @payload.fetch(:session).public_id }
    end
  end
end
