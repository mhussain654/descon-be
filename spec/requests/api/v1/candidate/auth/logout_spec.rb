# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Candidate Auth Logout', type: :request do
  let!(:candidate) { create(:candidate) }
  let(:candidate_session) { create(:candidate_session, candidate:) }
  let!(:refresh_token) { CandidateAuthentication::RefreshTokenIssuer.call(candidate_session:) }

  around do |example|
    original_cache = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rack::Attack.cache.store = original_cache
  end

  def logout(token)
    delete '/api/v1/candidate/auth/logout', params: { candidate: { refresh_token: token } }, as: :json
  end

  def refresh(token)
    post '/api/v1/candidate/auth/refresh', params: { candidate: { refresh_token: token } }
  end

  it 'ends the session on the server, so the refresh token stops working at once' do
    logout(refresh_token)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('data', 'revoked')).to be(true)
    expect(candidate_session.reload).to be_revoked
    expect(candidate_session.candidate_refresh_tokens.active).to be_empty

    refresh(refresh_token)
    expect(response).to have_http_status(:unauthorized)
  end

  it 'also ends the session when given a token already rotated by a refresh' do
    refresh(refresh_token)

    logout(refresh_token)

    expect(response).to have_http_status(:ok)
    expect(candidate_session.reload).to be_revoked
  end

  it 'succeeds silently for an unknown token or a session already ended, changing nothing else' do
    other_session = create(:candidate_session, candidate:)

    logout('not-a-real-token')
    expect(response).to have_http_status(:ok)

    logout(refresh_token)
    logout(refresh_token)
    expect(response).to have_http_status(:ok)
    expect(other_session.reload).not_to be_revoked
  end

  it 'requires the refresh token field' do
    delete '/api/v1/candidate/auth/logout', params: {}, as: :json

    expect(response).to have_http_status(:bad_request)
  end
end
