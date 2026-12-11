# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Candidate push device', type: :request do
  let(:candidate) { create(:candidate) }
  let(:session) { create(:candidate_session, candidate:) }

  def headers(for_session = session)
    token = CandidateAuthentication::TokenIssuer.call(candidate: for_session.candidate, candidate_session: for_session)
    { 'Authorization' => "Bearer #{token}" }
  end

  def register(token: 'fcm-token-1', platform: 'android', request_headers: headers)
    put '/api/v1/candidate/push_device', params: { push_device: { token:, platform: } }, headers: request_headers
  end

  it 'saves the phone against the signed-in session' do
    register

    expect(response).to have_http_status(:no_content)
    expect(CandidatePushDevice.sole).to have_attributes(candidate_session: session, token: 'fcm-token-1',
                                                        platform: 'android')
  end

  it 'saves an iPhone with its Apple token' do
    register(token: 'apns-token-1', platform: 'ios')

    expect(response).to have_http_status(:no_content)
    expect(CandidatePushDevice.sole).to have_attributes(token: 'apns-token-1', platform: 'ios')
  end

  it 'keeps the language the app is shown in, ignoring one it has no wording for' do
    put '/api/v1/candidate/push_device',
        params: { push_device: { token: 'fcm-token-1', platform: 'android', locale: 'ur' } }, headers: headers
    expect(CandidatePushDevice.sole.locale).to eq('ur')

    put '/api/v1/candidate/push_device',
        params: { push_device: { token: 'fcm-token-1', platform: 'android', locale: 'fr' } }, headers: headers
    expect(CandidatePushDevice.sole.locale).to be_nil
  end

  it 'keeps one entry per session, replacing its older token' do
    register
    register(token: 'fcm-token-2')

    expect(CandidatePushDevice.pluck(:token)).to eq(['fcm-token-2'])
  end

  it 'moves a shared phone to whoever signed in last, and re-makes its endpoint' do
    register
    CandidatePushDevice.sole.update!(endpoint_arn: 'arn:old')
    other = create(:candidate_session)

    register(request_headers: headers(other))

    expect(CandidatePushDevice.sole).to have_attributes(candidate_session: other, endpoint_arn: nil)
  end

  it 'rejects a blank token or an unknown platform' do
    register(token: '  ')
    expect(response).to have_http_status(:unprocessable_content)

    register(platform: 'windows')
    expect(response).to have_http_status(:unprocessable_content)
    expect(CandidatePushDevice.count).to eq(0)
  end

  it 'requires a signed-in candidate' do
    register(request_headers: {})

    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not log the token' do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    expect(filter.filter('push_device' => { 'token' => 'fcm-token-1' }).to_s).not_to include('fcm-token-1')
  end
end
