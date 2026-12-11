# frozen_string_literal: true

module Authentication
  class RefreshService < ApplicationService
    # A token replaced this recently is a second tab that sent the old cookie in the same
    # moment, not a stolen copy: it is refused without ending the session, and the client
    # retries with the cookie the browser now holds.
    ROTATION_GRACE = 10.seconds
    FAILURE_ERRORS = {
      superseded_token: RefreshTokenSupersededError, inactive_account: InactiveAccountError,
      revoked_session: RevokedSessionError
    }.freeze
    FAILURE_LOG_REASONS = {
      inactive_account: 'inactive_account', revoked_session: 'session_revoked',
      expired_refresh_token: 'expired_refresh_token', revoked_refresh_token: 'revoked_refresh_token',
      invalid_refresh_token: 'invalid_refresh_token'
    }.freeze

    private attr_reader :request_context

    def initialize(refresh_token:, user_agent:, ip_address:, request_id:)
      @refresh_token = refresh_token
      @request_context = RequestContextSanitizer.call(request_id:, user_agent:, ip_address:)
    end

    def call
      raise InvalidRefreshTokenError if @refresh_token.blank?

      token_record = RefreshToken.find_by(token_digest: token_digest(@refresh_token))
      return invalid_refresh_token! unless token_record

      result = nil
      session = nil
      user = nil

      RefreshToken.transaction do
        session, user = lock_authenticated_records(token_record)
        next if (result = transaction_failure_result(token_record, session, user))

        result = rotate_token_pair(token_record, session, user)
      end

      handle_result(result, user:, session:)

      result
    end

    private

    def token_digest(raw_token)
      Digest::SHA256.hexdigest(raw_token)
    end

    def invalid_refresh_token!
      log_event('refresh_failed', metadata: { reason: 'token_not_found' })
      raise InvalidRefreshTokenError
    end

    def lock_authenticated_records(token_record)
      token_record.lock!
      session = token_record.session.lock!
      user = session.user.lock!
      [session, user]
    end

    def transaction_failure_result(token_record, session, user)
      return rotated_token_result(token_record, session) if token_record.rotated?

      unless user.active_staff_account?
        session.revoke!
        return :inactive_account
      end

      return :revoked_session if session.revoked?
      return token_record_failure(token_record) unless token_record.active?

      nil
    end

    def rotate_token_pair(token_record, session, user)
      replacement_token = RefreshTokenIssuer.call(session:)
      replacement_record = RefreshToken.find_by!(token_digest: token_digest(replacement_token))
      token_record.update!(rotated_at: Time.current, replaced_by_id: replacement_record.id)
      session.update!(
        user_agent: request_context.fetch(:user_agent),
        ip_address: request_context.fetch(:ip_address),
        last_seen_at: Time.current
      )

      result = {
        user:,
        session:,
        access_token: TokenIssuer.call(user:, session:),
        refresh_token: replacement_token
      }
      log_event('refresh_succeeded', user:, session:)
      result
    end

    # A token replaced within the grace window is another tab's simultaneous request; any
    # other reuse of a replaced token is treated as theft and ends the session.
    def rotated_token_result(token_record, session)
      return :superseded_token if token_record.rotated_at > ROTATION_GRACE.ago && !session.revoked?

      session.revoke!
      log_event('refresh_token_reuse_detected', user: session.user, session:)
      :reused_token
    end

    def token_record_failure(token_record)
      return :expired_refresh_token if token_record.expired?

      token_record.revoked? ? :revoked_refresh_token : :invalid_refresh_token
    end

    # Logs the reason a refresh failed (reuse is logged where it is found) and raises its error.
    def handle_result(result, user:, session:)
      return unless result.is_a?(Symbol)

      reason = FAILURE_LOG_REASONS[result]
      log_event('refresh_failed', user:, session:, metadata: { reason: }) if reason
      raise FAILURE_ERRORS.fetch(result, InvalidRefreshTokenError)
    end

    def log_event(event_code, user: nil, session: nil, metadata: {})
      EventLogger.call(
        event_code:,
        context: request_context,
        subject: { user:, session: },
        metadata:
      )
    end
  end
end
