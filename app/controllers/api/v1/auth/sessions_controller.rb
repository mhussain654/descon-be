# frozen_string_literal: true

module Api
  module V1
    module Auth
      # Handles staff login, token refresh, and logout for the internal (non-candidate) auth flow.
      # The access token comes back in the body; the refresh token only ever travels in an
      # HttpOnly cookie (StaffRefreshCookie), shared by every tab of the browser.
      class SessionsController < BaseController
        include StaffRefreshCookie

        before_action :require_trusted_origin!
        # Signing out always drops the cookie, even when the access token turns out invalid.
        before_action :clear_staff_refresh_cookie, only: :destroy

        # Authenticates a staff user by email/password and returns a new access token, setting
        # the refresh token cookie.
        def create
          result = Authentication::LoginService.call(**login_service_params)
          write_staff_refresh_cookie(result.fetch(:refresh_token))
          render_success(
            data: serialized_session(result, message: t('api.authentication.login_succeeded')),
            status: :created
          )
        end

        # Exchanges the refresh token cookie for a new access token and a rotated cookie. A
        # cookie the server no longer accepts is cleared, so the browser stops sending it.
        def refresh
          result = Authentication::RefreshService.call(**refresh_service_params)
          write_staff_refresh_cookie(result.fetch(:refresh_token))
          render_success(data: serialized_session(result, message: t('api.authentication.refresh_succeeded')))
        rescue InvalidRefreshTokenError, RevokedSessionError, InactiveAccountError
          clear_staff_refresh_cookie
          raise
        end

        # Revokes the current session (logout), including an already-revoked session so the
        # request is safely idempotent; replays via Idempotency-Key are supported.
        def destroy
          session = session_from_token(allow_revoked: true)

          render_idempotent_response(scope: 'auth.logout', subject: session) do
            Authentication::LogoutService.call(
              session:,
              request_id: request.request_id,
              ip_address: request.remote_ip,
              user_agent: request.user_agent
            )
            success_payload(data: { revoked: true, message: t('api.authentication.logout_succeeded') })
          end
        end

        private

        # Strong-params the login credentials.
        def login_params
          params.expect(auth: %i[email password])
        end

        # Builds the argument hash passed to the login service, including request/client metadata.
        def login_service_params
          {
            email: login_params.fetch(:email),
            password: login_params.fetch(:password),
            user_agent: request.user_agent,
            ip_address: request.remote_ip,
            request_id: request.request_id
          }
        end

        # Builds the argument hash passed to the refresh service, including request/client metadata.
        def refresh_service_params
          {
            refresh_token: staff_refresh_cookie,
            user_agent: request.user_agent,
            ip_address: request.remote_ip,
            request_id: request.request_id
          }
        end

        # Serializes a login/refresh result (tokens plus user) into the response body.
        def serialized_session(result, message:)
          Authentication::SessionSerializer.new(result, message:).as_json
        end
      end
    end
  end
end
