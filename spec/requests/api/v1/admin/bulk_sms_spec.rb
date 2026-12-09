# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Bulk SMS', type: :request do
  include ActiveJob::TestHelper

  before do
    ensure_staff_authorization_reference_data!
    create(:sms_template, message_code: 'registered', template_id_en: '20001')
  end

  let(:developer) { create(:user, role: 'developer') }
  # Staff without the bulk communications module: an Executive, by default.
  let(:admin) { create(:user, role: 'executive') }

  def headers(user, extra = {})
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}",
      'Content-Type' => 'application/json' }.merge(extra)
  end

  def start_batch(user, body, key: SecureRandom.uuid)
    post '/api/v1/admin/bulk_sms', params: { bulk_sms: body }.to_json, headers: headers(user, 'Idempotency-Key' => key)
  end

  describe 'GET /api/v1/admin/bulk_sms/templates' do
    it 'lists the messages that can be sent in bulk' do
      create(:sms_template, message_code: 'medical_appointment', template_id_en: '20003')

      get '/api/v1/admin/bulk_sms/templates', headers: headers(developer)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['data']).to eq([{ 'message_code' => 'registered', 'name' => nil,
                                                    'locales' => ['en'], 'variables' => [] }])
    end

    it 'is refused to staff without send_bulk_sms, an Executive included' do
      get '/api/v1/admin/bulk_sms/templates', headers: headers(admin)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /api/v1/admin/bulk_sms/candidates' do
    it 'lists the candidates with their SMS state, the totals and the limits' do
      sent, sent_assignment = candidate_at('verified', full_name: 'Already Sent')
      candidate_at('verified', full_name: 'Not Yet')
      sms_for(sent_assignment, 'registered', sent_at: Time.current)

      get '/api/v1/admin/bulk_sms/candidates', params: { message_code: 'registered', sent: 'all',
                                                         filter: { status: 'verified' } },
                                               headers: headers(developer)

      expect(response).to have_http_status(:ok)
      rows = response.parsed_body['data']
      expect(rows.find { |row| row['id'] == sent.public_id }).to include('sms_state' => 'sent')
      expect(rows.find { |row| row['full_name'] == 'Not Yet' }).to include('sms_state' => 'not_sent', 'last_sms' => nil)
      expect(rows.find { |row| row['id'] == sent.public_id }['mobile_number']).to eq(sent.mobile_number)
      expect(response.parsed_body['meta']).to include(
        'summary' => { 'matching' => 2, 'sent' => 1, 'remaining' => 1 }, 'batch_limit' => 500, 'per_minute' => 20
      )
    end

    it 'refuses a message that cannot be sent in bulk' do
      get '/api/v1/admin/bulk_sms/candidates', params: { message_code: 'otp' }, headers: headers(developer)

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe 'POST /api/v1/admin/bulk_sms' do
    it 'starts a batch, replays it for the same key, and shows it in the list and its detail' do
      candidate_at('verified', full_name: 'Ali Khan')
      key = SecureRandom.uuid

      start_batch(developer, { message_code: 'registered', workflow_stage_code: 'verified', limit: 50 }, key:)
      expect(response).to have_http_status(:created)
      batch_id = response.parsed_body.dig('data', 'id')
      expect(response.parsed_body['data']).to include('selected_count' => 1, 'counts' => include('pending' => 1),
                                                      'send_interval_seconds' => 3)

      start_batch(developer, { message_code: 'registered', workflow_stage_code: 'verified', limit: 50 }, key:)
      expect(response.parsed_body.dig('data', 'id')).to eq(batch_id)
      expect(BulkSmsBatch.count).to eq(1)

      get '/api/v1/admin/bulk_sms', headers: headers(developer)
      expect(response.parsed_body['data'].pluck('id')).to eq([batch_id])

      get "/api/v1/admin/bulk_sms/#{batch_id}", headers: headers(developer)
      item = response.parsed_body.dig('data', 'items').sole
      expect(item).to include('status' => 'pending', 'candidate' => include('full_name' => 'Ali Khan'))
    end

    it 'says when nobody is left, and refuses a missing limit' do
      start_batch(developer, { message_code: 'registered', limit: 5 })
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('bulk_sms_nothing_to_send')

      start_batch(developer, { message_code: 'registered', limit: 'many' })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'is refused to staff without send_bulk_sms' do
      candidate_at('verified')

      start_batch(admin, { message_code: 'registered', limit: 5 })

      expect(response).to have_http_status(:forbidden)
      expect(BulkSmsBatch.count).to eq(0)
    end
  end
end
