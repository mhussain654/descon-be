# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Auth Sessions', type: :request do
  let!(:admin_user) { create(:user, role: 'super_user', email: 'base-admin@example.com', password: 'Password123!') }

  around do |example|
    original_cache = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    Rack::Attack.cache.store.clear
    AuthenticationEvent.delete_all
    RefreshToken.delete_all
    Session.delete_all
    AuditEvent.delete_all
    UserModuleLevel.delete_all
    User.delete_all
    ensure_staff_authorization_reference_data!
    admin_user
    example.run
  ensure
    Rack::Attack.cache.store = original_cache
  end

  def login(email:, password:, headers: {})
    post '/api/v1/auth/login', params: { auth: { email:, password: } }, headers:
  end

  # Sends the given refresh token as the cookie the browser would hold, or, without one,
  # whatever cookie the last response set.
  def refresh(refresh_token: nil, headers: {})
    cookie = refresh_token ? { 'Cookie' => "#{StaffRefreshCookie::COOKIE_NAME}=#{refresh_token}" } : {}
    post '/api/v1/auth/refresh', headers: cookie.merge(headers)
  end

  def refresh_cookie_header = Array(response.headers['Set-Cookie']).join("\n")

  # The refresh token the last response set as a cookie.
  def refresh_cookie_value
    refresh_cookie_header[/#{StaffRefreshCookie::COOKIE_NAME}=([^;\s]*)/o, 1]
  end

  def logout(access_token:, headers: {})
    delete '/api/v1/auth/logout', headers: headers.merge('Authorization' => "Bearer #{access_token}")
  end

  describe 'POST /api/v1/auth/login' do
    it 'logs in every supported staff role' do
      { 'admin' => 'super_user', 'hr' => 'executive', 'mps' => 'business_unit_admin', 'finance' => 'executive',
        'management' => 'business_unit_admin' }.each do |persona, role|
        user = create_staff_persona(persona, email: "#{persona}-staff@example.com", password: 'Password123!')

        login(email: user.email, password: 'Password123!')

        expect(response).to have_http_status(:created)
        expect(response.parsed_body.dig('data', 'user', 'role')).to eq(role)
        expect(response.parsed_body.dig('data', 'message')).to eq(I18n.t('api.authentication.login_succeeded'))
      end
    end

    it 'returns an access token and sets the refresh token only as an HttpOnly cookie' do
      login(email: admin_user.email, password: 'Password123!')

      expect(response).to have_http_status(:created)

      body = response.parsed_body
      expect(body.dig('data', 'access_token')).to be_present
      expect(body['data']).not_to have_key('refresh_token')
      expect(refresh_cookie_value).to be_present
      expect(refresh_cookie_header).to match(%r{path=/api/v1/auth}i)
        .and match(/httponly/i).and match(/samesite=strict/i)
      expect(refresh_cookie_header).not_to match(/expires=/i)
      expect(body.dig('data', 'user', 'email')).to eq(admin_user.email)
      expect(body.dig('data', 'session', 'id')).to be_present
    end

    it 'returns a generic unauthorized error for an unknown email' do
      login(email: 'missing@example.com', password: 'Password123!')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq('Invalid credentials.')
    end

    it 'returns the identical generic unauthorized error for a bad password' do
      login(email: admin_user.email, password: 'wrong-password')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq('Invalid credentials.')
    end

    it 'rejects inactive staff accounts' do
      inactive_user = create(:user, active: false, email: 'inactive@example.com', password: 'Password123!')

      login(email: inactive_user.email, password: 'Password123!')

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('inactive_account')
    end

    it 'localizes inactive-account responses to Urdu' do
      inactive_user = create(:user, active: false, email: 'inactive-ur@example.com', password: 'Password123!')

      login(email: inactive_user.email, password: 'Password123!', headers: { 'X-Locale' => 'ur' })

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.inactive_account', locale: :ur))
    end

    it 'returns a distinct locked-account error for a locked account, even with the correct password' do
      admin_user.lock_access!

      login(email: admin_user.email, password: 'Password123!')

      expect(response).to have_http_status(:locked)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('account_locked')
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.account_locked'))
    end

    it 'does not reveal the lockout reset window in the locked-account message' do
      admin_user.lock_access!

      login(email: admin_user.email, password: 'Password123!')

      message = response.parsed_body.dig('errors', 0, 'message')
      expect(message).not_to match(/\d+\s*(minute|hour)/i)
    end

    it 'still returns the generic unauthorized error for a nonexistent email, not a lock-state hint' do
      login(email: 'never-existed@example.com', password: 'Password123!')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'localizes the locked-account response to Urdu' do
      admin_user.lock_access!

      login(email: admin_user.email, password: 'Password123!', headers: { 'X-Locale' => 'ur' })

      expect(response).to have_http_status(:locked)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.account_locked', locale: :ur))
    end

    it 'records a locked-account audit event' do
      admin_user.lock_access!

      login(email: admin_user.email, password: 'Password123!')

      event = AuthenticationEvent.order(:created_at).last
      expect(event.event_code).to eq('account_locked_login_rejected')
      expect(event.user).to eq(admin_user)
    end

    it 'records a successful login audit event' do
      login(email: admin_user.email, password: 'Password123!')

      event = AuthenticationEvent.order(:created_at).last
      expect(event.event_code).to eq('login_succeeded')
      expect(event.user).to eq(admin_user)
      expect(event.session).to be_present
    end

    it 'records a masked failed-login event' do
      login(email: 'missing@example.com', password: 'Password123!')

      event = AuthenticationEvent.order(:created_at).last
      expect(event.event_code).to eq('login_failed')
      expect(event.identifier_masked).to eq('m*****g@example.com')
    end

    it 'returns bad_request when parameters are missing' do
      post '/api/v1/auth/login', params: {}

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('auth')
    end

    it 'rate-limits repeated login attempts by email' do
      (ENV.fetch('AUTH_IDENTITY_RATE_LIMIT_PER_MINUTE', 10).to_i + 1).times do
        login(email: admin_user.email, password: 'wrong-password')
      end

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('rate_limited')
    end

    it 'returns a localized Urdu rate-limit message' do
      (ENV.fetch('AUTH_IDENTITY_RATE_LIMIT_PER_MINUTE', 10).to_i + 1).times do
        login(email: admin_user.email, password: 'wrong-password', headers: { 'X-Locale' => 'ur' })
      end

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.rate_limited', locale: :ur))
      expect(response.headers['Content-Language']).to eq('ur')
    end
  end

  describe 'POST /api/v1/auth/refresh' do
    let(:login_response) do
      login(email: admin_user.email, password: 'Password123!')
      response.parsed_body.fetch('data').merge('refresh_token' => refresh_cookie_value)
    end

    it 'rotates the refresh token cookie' do
      refresh(refresh_token: login_response.fetch('refresh_token'))

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'access_token')).to be_present
      expect(response.parsed_body['data']).not_to have_key('refresh_token')
      expect(refresh_cookie_value).to be_present
      expect(refresh_cookie_value).not_to eq(login_response.fetch('refresh_token'))
      expect(response.parsed_body.dig('data', 'message')).to eq(I18n.t('api.authentication.refresh_succeeded'))
    end

    it 'uses the cookie the browser holds, with nothing in the body' do
      login_response

      refresh

      expect(response).to have_http_status(:ok)
    end

    it 'rejects a request with no cookie, without logging a sign-in event' do
      refresh

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('invalid_refresh_token')
      expect(AuthenticationEvent.count).to eq(0)
    end

    it 'refuses a request started by a page on another site' do
      refresh(refresh_token: login_response.fetch('refresh_token'), headers: { 'Origin' => 'https://evil.example' })

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.untrusted_origin'))
      expect(RefreshToken.where.not(rotated_at: nil)).to be_empty
    end

    it 'accepts a request from the app itself' do
      origin = Rails.application.config.x.trusted_frontend_origins.first
      refresh(refresh_token: login_response.fetch('refresh_token'), headers: { 'Origin' => origin })

      expect(response).to have_http_status(:ok)
    end

    it 'asks a second tab to retry, without ending the session, when it sends a token replaced a moment ago' do
      old_token = login_response.fetch('refresh_token')
      refresh(refresh_token: old_token)
      new_token = refresh_cookie_value

      refresh(refresh_token: old_token)

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('refresh_token_superseded')
      expect(Session.last).not_to be_revoked
      refresh(refresh_token: new_token)
      expect(response).to have_http_status(:ok)
    end

    it 'clears the cookie when the server no longer accepts it' do
      raw_token = login_response.fetch('refresh_token')
      RefreshToken.last.update!(expires_at: 1.minute.ago)

      refresh(refresh_token: raw_token)

      expect(response).to have_http_status(:unauthorized)
      expect(refresh_cookie_header).to match(/#{StaffRefreshCookie::COOKIE_NAME}=;/o)
    end

    it 'returns correct JWT claims' do
      access_token = login_response.fetch('access_token')
      decoded = Authentication::TokenDecoder.call(token: access_token)

      expect(decoded['iss']).to eq(ENV.fetch('JWT_ISSUER', 'descon_backend'))
      expect(decoded['aud']).to eq(ENV.fetch('JWT_AUDIENCE', 'rails_api_clients'))
      expect(decoded['sub']).to eq(admin_user.id.to_s)
      expect(decoded['jti']).to eq(Session.last.jti)
      expect(decoded['exp']).to be > decoded['iat']
    end

    it 'rejects an expired refresh token' do
      raw_token = login_response.fetch('refresh_token')
      RefreshToken.last.update!(expires_at: 1.minute.ago)

      refresh(refresh_token: raw_token)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('invalid_refresh_token')
    end

    it 'rejects a revoked session during refresh' do
      raw_token = login_response.fetch('refresh_token')
      Session.last.revoke!

      refresh(refresh_token: raw_token)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('session_revoked')
    end

    it 'rejects refresh for an inactive account and revokes the session' do
      raw_token = login_response.fetch('refresh_token')
      session = Session.last
      admin_user.update!(active: false)

      refresh(refresh_token: raw_token)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('inactive_account')
      expect(session.reload).to be_revoked
    end

    it 'revokes the session when a rotated token is reused' do
      refresh_token_value = login_response.fetch('refresh_token')
      access_token = login_response.fetch('access_token')

      refresh(refresh_token: refresh_token_value)
      expect(response).to have_http_status(:ok)

      travel(Authentication::RefreshService::ROTATION_GRACE + 1.second)
      refresh(refresh_token: refresh_token_value)
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('invalid_refresh_token')

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{access_token}" }
      expect(response).to have_http_status(:unauthorized)
      expect(AuthenticationEvent.where(event_code: 'refresh_token_reuse_detected').count).to eq(1)
    end

    it 'records a refresh audit event' do
      refresh(refresh_token: login_response.fetch('refresh_token'))

      event = AuthenticationEvent.order(:created_at).last
      expect(event.event_code).to eq('refresh_succeeded')
    end

    it 'rate-limits repeated refresh attempts' do
      raw_token = 'repeat-refresh-attempt-token'

      (ENV.fetch('AUTH_REFRESH_TOKEN_RATE_LIMIT_PER_MINUTE', 10).to_i + 1).times do
        refresh(refresh_token: raw_token)
      end

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('rate_limited')
    end
  end

  describe 'DELETE /api/v1/auth/logout' do
    def login!
      login(email: admin_user.email, password: 'Password123!')
      response.parsed_body.fetch('data')
    end

    it 'revokes the current session' do
      tokens = login!

      logout(access_token: tokens.fetch('access_token'))

      expect(response).to have_http_status(:ok)
      expect(Session.last).to be_revoked
      expect(response.parsed_body.dig('data', 'message')).to eq(I18n.t('api.authentication.logout_succeeded'))
      expect(refresh_cookie_header).to match(/#{StaffRefreshCookie::COOKIE_NAME}=;/o)
    end

    it 'drops the cookie even when the access token is no longer valid' do
      logout(access_token: 'not-a-token', headers: { 'Cookie' => "#{StaffRefreshCookie::COOKIE_NAME}=stale" })

      expect(response).to have_http_status(:unauthorized)
      expect(refresh_cookie_header).to match(/#{StaffRefreshCookie::COOKIE_NAME}=;/o)
    end

    it 'is safe to repeat without a new login' do
      tokens = login!

      logout(access_token: tokens.fetch('access_token'))
      logout(access_token: tokens.fetch('access_token'))

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'revoked')).to be(true)
      expect(AuthenticationEvent.where(event_code: 'logout_succeeded').count).to eq(1)
    end

    it 'replays a successful logout when the same idempotency key is retried' do
      tokens = login!
      create(:idempotency_key)
      headers = { 'Idempotency-Key' => 'logout-123' }
      logout_keys = IdempotencyKey.where(idempotency_scope: 'auth.logout',
                                         subject: Session.find_by!(user: admin_user))

      logout(access_token: tokens.fetch('access_token'), headers:)
      first_response = response.parsed_body

      logout(access_token: tokens.fetch('access_token'), headers:)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Idempotency-Replayed']).to eq('true')
      expect(response.parsed_body.fetch('data')).to eq(first_response.fetch('data'))
      expect(logout_keys.count).to eq(1)
    end
  end
end
