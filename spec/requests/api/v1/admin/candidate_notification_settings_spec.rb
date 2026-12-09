# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Candidate Notification Settings', type: :request do
  let(:path) { '/api/v1/admin/candidate_notification_settings' }
  let(:developer) { create(:user, role: 'developer') }

  before { ensure_staff_authorization_reference_data! }

  def auth_headers(user, extra = {})
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}",
      'Content-Type' => 'application/json' }.merge(extra)
  end

  def save(code, changes, user: developer)
    patch "#{path}/#{code}", params: { candidate_notification_setting: changes }.to_json, headers: auth_headers(user)
  end

  def data = response.parsed_body['data']

  describe 'GET' do
    it 'lists every automatic notification with its switches and wording, writing nothing' do
      get path, headers: auth_headers(developer)

      expect(response).to have_http_status(:ok)
      expect(data.pluck('message_code')).to eq(CandidateNotifications::Catalog::CODES)
      expect(data.find { |row| row['message_code'] == 'fee_pending' }).to include(
        'label' => 'Fee becomes due', 'group' => 'fee', 'group_label' => 'Fee', 'in_app_enabled' => true,
        'push_enabled' => true, 'placeholders' => [], 'reworded' => false, 'plain_body' => nil,
        'title' => { 'en' => 'Fee payment due', 'ur' => 'فیس کی ادائیگی باقی ہے' }
      )
      qvc = data.find { |row| row['message_code'] == 'qvc_appointment' }
      expect(qvc['placeholders']).to eq(['date'])
      expect(qvc.dig('plain_body', 'en')).to eq('Your QVC appointment has been booked.')
      expect(CandidateNotificationSetting.count).to eq(0)
    end

    it 'labels them in the staff member’s language' do
      get path, headers: auth_headers(developer, 'X-Locale' => 'ur')

      expect(data.first['label']).to eq('امیدوار رجسٹر ہو')
    end

    it 'is refused to every other role, and without a sign-in' do
      get path, headers: auth_headers(create(:user, role: 'business_unit_admin'))
      expect(response).to have_http_status(:forbidden)

      get path
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH' do
    it 'saves one switch and leaves the other, with an audit event' do
      save('mobilized', { push_enabled: true })

      expect(response).to have_http_status(:ok)
      expect(data).to include('in_app_enabled' => false, 'push_enabled' => true)
      expect(CandidateNotificationSetting.sole.updated_by).to eq(developer)
      audit = AuditEvent.find_by!(action_code: 'candidate_notification_setting_updated')
      expect(audit.metadata).to include('message_code' => 'mobilized')
      expect(audit.metadata.dig('changes', 'push_enabled')).to eq([false, true])
    end

    it 'saves new wording, and goes back to the built-in one when a text is cleared' do
      save('verified', { title_en: 'All checked', body_ur: 'سب ٹھیک ہے۔' })
      expect(data).to include('reworded' => true, 'title' => include('en' => 'All checked'))

      save('verified', { title_en: '', body_ur: '' })
      expect(data).to include('reworded' => false, 'title' => include('en' => 'Documents verified'))
    end

    it 'does not record an audit event when nothing changes' do
      save('verified', { push_enabled: true })

      expect(AuditEvent.where(action_code: 'candidate_notification_setting_updated').count).to eq(0)
    end

    it 'refuses a switch that is not true or false, and wording with an unknown value' do
      save('verified', { push_enabled: 'yes' })
      expect(response).to have_http_status(:unprocessable_content)

      # rubocop:disable Style/FormatStringToken -- as staff would type it
      save('qvc_appointment', { body_en: 'On %{day}' })
      # rubocop:enable Style/FormatStringToken
      expect(response).to have_http_status(:unprocessable_content)
      expect(CandidateNotificationSetting.for('qvc_appointment').body_en).to be_nil
    end

    it 'does not know other codes, such as staff messages' do
      save('announcement', { push_enabled: false })

      expect(response).to have_http_status(:not_found)
    end

    it 'is refused to a Business Unit Admin' do
      save('verified', { push_enabled: false }, user: create(:user, role: 'business_unit_admin'))

      expect(response).to have_http_status(:forbidden)
      expect(CandidateNotificationSetting.count).to eq(0)
    end
  end
end
