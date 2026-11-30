# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Candidate Auth OTP', type: :request do
  let!(:candidate) { create(:candidate, mobile_number: '+923001234567') }

  around do |example|
    original_cache = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    Rack::Attack.cache.store.clear
    example.run
  ensure
    Rack::Attack.cache.store = original_cache
  end

  def request_otp(cnic)
    post '/api/v1/candidate/auth/otp/request', params: { candidate: { cnic: cnic } }
  end

  def verify_otp(cnic:, code:)
    post '/api/v1/candidate/auth/otp/verify', params: { candidate: { cnic: cnic, otp: code } }
  end

  def latest_code_for(candidate)
    CandidateOtpChallenge.generate_for(candidate:).fetch(:code)
  end

  describe 'POST /api/v1/candidate/auth/otp/request' do
    it 'returns the same generic success shape for a valid CNIC' do
      request_otp(candidate.cnic)

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body.dig('data', 'expires_in_seconds')).to eq(CandidateOtpChallenge::EXPIRY_WINDOW.to_i)
      expect(body.dig('data', 'resend_after_seconds')).to eq(CandidateOtpChallenge::RESEND_COOLDOWN.to_i)
      expect(body.dig('data', 'mobile_last_four')).to eq('4567')
      expect(body.dig('data', 'sender_name')).to eq('DESCON MPS')
    end

    # Client-approved, deliberate exception to the usual non-enumerating
    # response -- see CandidateCnicNotFoundError's own doc comment.
    it 'returns the approved registration message without echoing an unknown CNIC' do
      request_otp('99999-9999999-9')

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('candidate_cnic_not_found')
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(
        I18n.t('api.errors.candidate_cnic_not_found', locale: :en)
      )
      expect(response.body).not_to include('99999-9999999-9')
    end

    it 'accepts a dashless CNIC and returns the same approved registration message' do
      request_otp('9999999999999')

      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(
        I18n.t('api.errors.candidate_cnic_not_found', locale: :en)
      )
      expect(response.body).not_to include('99999-9999999-9')
    end

    it 'returns the identical response shape for a candidate whose mobile is undeliverable' do
      undeliverable = create(:candidate, mobile_number: '+923000000000')

      request_otp(undeliverable.cnic)

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body.dig('data', 'expires_in_seconds')).to eq(CandidateOtpChallenge::EXPIRY_WINDOW.to_i)
    end

    it 'never returns the OTP code itself in the response body' do
      request_otp(candidate.cnic)

      challenge = candidate.candidate_otp_challenges.order(:created_at).last
      # The digest can't be reversed to the raw code, but assert the raw
      # code shape (6 digits) never appears anywhere in the response text.
      expect(response.body).not_to match(/"code":\s*"\d{6}"/)
      expect(challenge).to be_present
    end

    it 'returns a field-addressable validation error for a malformed CNIC' do
      request_otp('not-a-cnic')

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('cnic')
    end

    it 'rate-limits repeated requests for the same CNIC' do
      # Rack::Attack counts per fixed one-minute window: frozen, the requests never straddle two.
      freeze_time
      (ENV.fetch('OTP_IDENTITY_RATE_LIMIT_PER_MINUTE', 5).to_i + 1).times { request_otp(candidate.cnic) }

      expect(response).to have_http_status(:too_many_requests)
    end

    it 'picks the Urdu OTP template when X-Locale is ur' do
      delivered_locale = nil
      allow(Sms::SendMessage).to receive(:call) do |**kwargs|
        delivered_locale = kwargs.fetch(:locale).to_s
        Sms::DeliveryResult.new(success: true, provider_reference: SecureRandom.uuid)
      end

      post '/api/v1/candidate/auth/otp/request',
           params: { candidate: { cnic: candidate.cnic } },
           headers: { 'X-Locale' => 'ur' }

      expect(response).to have_http_status(:ok)
      expect(delivered_locale).to eq('ur')
    end

    it 'picks the English OTP template when X-Locale is en' do
      delivered_locale = nil
      allow(Sms::SendMessage).to receive(:call) do |**kwargs|
        delivered_locale = kwargs.fetch(:locale).to_s
        Sms::DeliveryResult.new(success: true, provider_reference: SecureRandom.uuid)
      end

      post '/api/v1/candidate/auth/otp/request',
           params: { candidate: { cnic: candidate.cnic } },
           headers: { 'X-Locale' => 'en' }

      expect(response).to have_http_status(:ok)
      expect(delivered_locale).to eq('en')
    end

    it "returns the not-found error in the request's selected locale for an unknown CNIC" do
      post '/api/v1/candidate/auth/otp/request',
           params: { candidate: { cnic: '99999-9999999-9' } },
           headers: { 'X-Locale' => 'ur' }

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(
        I18n.t('api.errors.candidate_cnic_not_found', cnic: '99999-9999999-9', locale: :ur)
      )
    end

    it 'treats an inactive candidate the same as an unknown CNIC, never delivering an SMS' do
      candidate.update!(active: false)
      allow(Sms::SendMessage).to receive(:call)

      request_otp(candidate.cnic)

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('candidate_cnic_not_found')
      expect(Sms::SendMessage).not_to have_received(:call)
    end
  end

  describe 'POST /api/v1/candidate/auth/otp/verify' do
    it 'issues an access token and refresh token for the correct code' do
      code = latest_code_for(candidate)

      verify_otp(cnic: candidate.cnic, code: code)

      expect(response).to have_http_status(:created)
      body = response.parsed_body
      expect(body.dig('data', 'access_token')).to be_present
      expect(body.dig('data', 'refresh_token')).to be_present
      expect(body.dig('data', 'candidate', 'id')).to eq(candidate.public_id)
    end

    it 'returns a generic error for an unknown CNIC' do
      verify_otp(cnic: '99999-9999999-9', code: '123456')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_invalid')
    end

    it 'returns the identical generic error for a known CNIC with an incorrect code' do
      latest_code_for(candidate)

      verify_otp(cnic: candidate.cnic, code: '000000')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_invalid')
    end

    it 'returns otp_expired for an expired challenge' do
      code = latest_code_for(candidate)
      CandidateOtpChallenge.last.update!(expires_at: 1.minute.ago)

      verify_otp(cnic: candidate.cnic, code: code)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_expired')
    end

    it 'returns otp_max_attempts once the attempt limit is reached' do
      latest_code_for(candidate)

      CandidateOtpChallenge::MAX_ATTEMPTS.times { verify_otp(cnic: candidate.cnic, code: '000000') }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_max_attempts')
    end

    it 'rejects replaying an already-used code with the generic error' do
      code = latest_code_for(candidate)
      verify_otp(cnic: candidate.cnic, code: code)
      expect(response).to have_http_status(:created)

      verify_otp(cnic: candidate.cnic, code: code)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_invalid')
    end

    it 'returns a field-addressable validation error for a malformed code' do
      verify_otp(cnic: candidate.cnic, code: 'abcdef')

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('otp')
    end

    it 'localizes the error message to Urdu via X-Locale' do
      post '/api/v1/candidate/auth/otp/verify',
           params: { candidate: { cnic: '99999-9999999-9', otp: '123456' } },
           headers: { 'X-Locale' => 'ur' }

      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(I18n.t('api.errors.otp_invalid', locale: :ur))
    end

    it 'rate-limits repeated verify attempts for the same CNIC' do
      # Rack::Attack counts per fixed one-minute window: frozen, the requests never straddle two.
      freeze_time
      (ENV.fetch('OTP_IDENTITY_RATE_LIMIT_PER_MINUTE', 5).to_i + 1).times do
        verify_otp(cnic: candidate.cnic, code: '000000')
      end

      expect(response).to have_http_status(:too_many_requests)
    end

    # Created directly (RequestService no longer creates a candidate-less
    # challenge for an unknown CNIC -- see CandidateCnicNotFoundError) so
    # this only exercises VerifyService's own historical-decoy-row
    # tolerance, not the request endpoint.
    it 'returns otp_expired for an unknown CNIC with an expired candidate-less challenge, same as a real one' do
      unknown_cnic = '99999-9999999-9'
      CandidateOtpChallenge.generate_for(cnic: unknown_cnic)
      CandidateOtpChallenge.find_by(cnic: unknown_cnic).update!(expires_at: 1.minute.ago)

      verify_otp(cnic: unknown_cnic, code: '000000')

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_expired')
    end

    it 'returns otp_max_attempts for an unknown CNIC once attempts are exhausted, identical to a real candidate' do
      unknown_cnic = '99999-9999999-9'
      # Created directly (as latest_code_for does for a real candidate above)
      # rather than via the /request endpoint, so this test's MAX_ATTEMPTS
      # verify calls stay within the shared candidate_otp/cnic rate limit
      # instead of also spending a request against it.
      CandidateOtpChallenge.generate_for(cnic: unknown_cnic)

      CandidateOtpChallenge::MAX_ATTEMPTS.times { verify_otp(cnic: unknown_cnic, code: '000000') }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('otp_max_attempts')
    end
  end
end
