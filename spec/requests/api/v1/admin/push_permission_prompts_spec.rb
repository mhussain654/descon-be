# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Push Permission Prompt', type: :request do
  let(:path) { '/api/v1/admin/push_permission_prompt' }
  let(:developer) { create(:user, role: 'developer') }

  before { ensure_staff_authorization_reference_data! }

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}",
      'Content-Type' => 'application/json' }
  end

  def save(changes, user: developer)
    patch path, params: { push_permission_prompt: changes }.to_json, headers: auth_headers(user)
  end

  def data = response.parsed_body['data']

  describe 'GET' do
    it 'shows a developer the pop-up without writing a row' do
      get path, headers: auth_headers(developer)

      expect(response).to have_http_status(:ok)
      expect(data).to include('show' => true)
      expect(data['title']).to include('en' => 'Get updates on your phone')
      expect(PushPermissionPromptSetting.count).to eq(0)
    end

    it 'is refused to every other role' do
      %w[mps hr].each do |role|
        get path, headers: auth_headers(create_staff_persona(role))

        expect(response).to have_http_status(:forbidden)
      end
    end

    it 'needs a staff sign-in' do
      get path

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH' do
    it 'saves the wording and switch, with who changed it and an audit event' do
      save({ show: false, title_en: ' Hear from us ', title_ur: 'خبر پائیں',
             body_en: 'We will tell you what happens next.', body_ur: 'ہم آپ کو اگلا قدم بتائیں گے۔' })

      expect(response).to have_http_status(:ok)
      expect(data).to include('show' => false, 'title' => { 'en' => 'Hear from us', 'ur' => 'خبر پائیں' })
      expect(data['body']['en']).to eq('We will tell you what happens next.')
      expect(PushPermissionPromptSetting.sole.updated_by).to eq(developer)
      audit = AuditEvent.find_by!(action_code: 'push_permission_prompt_updated')
      expect(audit.actor).to eq(developer)
      expect(audit.metadata.dig('changes', 'show_prompt')).to eq([true, false])
    end

    it 'changes only what is sent' do
      save({ show: false })

      expect(data).to include('show' => false)
      expect(data.dig('title', 'en')).to eq('Get updates on your phone')
    end

    it 'does not record an audit event when nothing changes' do
      save({ show: true })
      headers = auth_headers(developer)

      expect { patch path, params: { push_permission_prompt: { show: true } }.to_json, headers: }
        .not_to change(AuditEvent.where(action_code: 'push_permission_prompt_updated'), :count)
    end

    it 'refuses blank or over-long wording and keeps the old one' do
      [{ title_en: '  ' }, { body_ur: nil }, { title_ur: 'a' * 81 }, { body_en: 'a' * 301 }].each do |changes|
        save(changes)

        expect(response).to have_http_status(:unprocessable_content)
      end
      expect(PushPermissionPromptSetting.effective.title_en).to eq('Get updates on your phone')
    end

    it 'refuses a switch value that is not true or false' do
      save({ show: 'off' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(PushPermissionPromptSetting.effective.show_prompt).to be(true)
    end

    it 'is refused to a Business Unit Admin' do
      save({ show: false }, user: create(:user, role: 'business_unit_admin'))

      expect(response).to have_http_status(:forbidden)
      expect(PushPermissionPromptSetting.count).to eq(0)
    end
  end
end
