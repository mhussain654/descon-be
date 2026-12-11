# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 SMS Templates', type: :request do
  before do
    ensure_staff_authorization_reference_data!
    SmsTemplate::MESSAGE_CODES.reverse_each { |code| create(:sms_template, message_code: code, template_id_en: nil) }
  end

  def login_as(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    response.parsed_body.dig('data', 'access_token')
  end

  def auth_headers(user)
    { 'Authorization' => "Bearer #{login_as(user)}" }
  end

  def json_headers(user)
    auth_headers(user).merge('Content-Type' => 'application/json')
  end

  describe 'GET /api/v1/admin/sms_templates' do
    it 'lists every message in the order a candidate gets them, with the values each template must use' do
      get '/api/v1/admin/sms_templates', headers: auth_headers(create(:user, role: 'developer'))

      expect(response).to have_http_status(:ok)
      data = response.parsed_body.fetch('data')
      expect(data.pluck('message_code')).to eq(SmsTemplate::MESSAGE_CODES)
      expect(data.first).to include('message_code' => 'otp', 'enabled' => true, 'can_disable' => false,
                                    'variables' => %w[code minutes], 'template_id_en' => nil, 'updated_by' => nil)
      expect(data.find { |row| row['message_code'] == 'medical_appointment' })
        .to include('can_disable' => true, 'variables' => %w[name date])
      expect(data.find { |row| row['message_code'] == 'fee_pending' })
        .to include('can_disable' => true, 'variables' => [])
    end

    it 'forbids an admin: SMS settings are developer-only' do
      get '/api/v1/admin/sms_templates', headers: auth_headers(create(:user, role: 'super_user'))

      expect(response).to have_http_status(:forbidden)
    end

    it 'rejects an unauthenticated request' do
      get '/api/v1/admin/sms_templates'

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH /api/v1/admin/sms_templates/:message_code' do
    it 'saves the template ids and switch, recording the actor and an audit event of what changed' do
      developer = create(:user, role: 'developer')

      patch '/api/v1/admin/sms_templates/fee_pending',
            params: { sms_template: { template_id_en: '20010', template_id_ur: '20011', enabled: false } }.to_json,
            headers: json_headers(developer)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('data'))
        .to include('template_id_en' => '20010', 'template_id_ur' => '20011', 'enabled' => false,
                    'updated_by' => { 'id' => developer.public_id, 'role' => 'developer', 'name' => developer.name })
      expect(SmsTemplate.find_for(:fee_pending)).to have_attributes(template_id_en: '20010', updated_by: developer)
      audit = AuditEvent.find_by!(action_code: 'sms_template_updated')
      expect(audit.metadata).to include('message_code' => 'fee_pending')
      expect(audit.metadata['changes'].keys).to match_array(%w[template_id_en template_id_ur enabled])
    end

    it 'clears a template id with a blank value and records no audit event when nothing changed' do
      SmsTemplate.find_for(:registered).update!(template_id_en: '20001')
      headers = json_headers(create(:user, role: 'developer'))

      params = { sms_template: { template_id_en: '' } }.to_json
      2.times { patch '/api/v1/admin/sms_templates/registered', params:, headers: }

      expect(SmsTemplate.find_for(:registered).template_id_en).to be_nil
      expect(AuditEvent.where(action_code: 'sms_template_updated').count).to eq(1)
    end

    it 'refuses to switch off the OTP' do
      patch '/api/v1/admin/sms_templates/otp', params: { sms_template: { enabled: false } }.to_json,
                                               headers: json_headers(create(:user, role: 'developer'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(SmsTemplate.find_for(:otp).enabled).to be(true)
    end

    it 'rejects a template id that is not a number' do
      patch '/api/v1/admin/sms_templates/registered', params: { sms_template: { template_id_en: 'abc' } }.to_json,
                                                      headers: json_headers(create(:user, role: 'developer'))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'returns not found for an unknown message' do
      patch '/api/v1/admin/sms_templates/birthday', params: { sms_template: { enabled: false } }.to_json,
                                                    headers: json_headers(create(:user, role: 'developer'))

      expect(response).to have_http_status(:not_found)
    end

    it 'forbids an admin' do
      patch '/api/v1/admin/sms_templates/registered', params: { sms_template: { enabled: false } }.to_json,
                                                      headers: json_headers(create(:user, role: 'super_user'))

      expect(response).to have_http_status(:forbidden)
      expect(SmsTemplate.find_for(:registered).enabled).to be(true)
    end
  end

  describe 'custom messages' do
    let(:developer) { create(:user, role: 'developer') }
    let(:custom_params) do
      { sms_template: { message_code: ' Kit_Reminder ', name_en: 'Kit reminder', name_ur: 'کٹ یاد دہانی',
                        template_id_en: '22001', template_id_ur: '22002', enabled: true,
                        workflow_stage_code: 'documents_pending', custom_variables: %w[name] } }
    end

    before { ensure_canonical_workflow_stages! }

    it 'adds a custom message, lists it after the built-in ones and audits it' do
      post '/api/v1/admin/sms_templates', params: custom_params.to_json, headers: json_headers(developer)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body.fetch('data')).to include(
        'message_code' => 'kit_reminder', 'custom' => true, 'name_en' => 'Kit reminder', 'enabled' => true,
        'workflow_stage_code' => 'documents_pending', 'variables' => %w[name], 'can_disable' => true
      )
      expect(AuditEvent.where(action_code: 'sms_template_created').count).to eq(1)

      get '/api/v1/admin/sms_templates', headers: auth_headers(developer)
      expect(response.parsed_body.fetch('data').pluck('message_code').last).to eq('kit_reminder')
    end

    it 'makes the code from the name when none is given, and needs only the English name' do
      create(:sms_template, message_code: 'kit_reminder', custom: true, name_en: 'Kit', enabled: false)
      params = { sms_template: custom_params[:sms_template].except(:message_code, :name_ur) }

      post '/api/v1/admin/sms_templates', params: params.to_json, headers: json_headers(developer)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body.fetch('data')).to include('message_code' => 'kit_reminder_2', 'name_ur' => nil)
      expect(SmsTemplate.find_for('kit_reminder_2').custom_name(:ur)).to eq('Kit reminder')
    end

    it 'gives a name without Latin letters, or one matching a built-in code, a code of its own' do
      [['کٹ یاد دہانی', 'custom_sms'], ['Registered', 'registered_sms']].each do |name, code|
        params = { sms_template: custom_params[:sms_template].except(:message_code).merge(name_en: name) }
        post '/api/v1/admin/sms_templates', params: params.to_json, headers: json_headers(developer)

        expect(response.parsed_body.fetch('data').fetch('message_code')).to eq(code)
      end
    end

    it 'refuses a built-in code, an unknown value, country without name, or sending automatically without a stage' do
      [{ message_code: 'registered' }, { custom_variables: %w[date] }, { custom_variables: %w[country] },
       { workflow_stage_code: nil }, { workflow_stage_code: 'no_such_stage' }].each do |change|
        params = { sms_template: custom_params[:sms_template].merge(change) }
        post '/api/v1/admin/sms_templates', params: params.to_json, headers: json_headers(developer)

        expect(response).to have_http_status(:unprocessable_content), change.inspect
      end
      expect(SmsTemplate.where(custom: true)).to be_empty
    end

    it "edits a custom message's name, stage and values, but never a built-in message's name" do
      create(:sms_template, message_code: 'kit_reminder', custom: true, name_en: 'Kit', name_ur: 'کٹ', enabled: false)

      patch '/api/v1/admin/sms_templates/kit_reminder',
            params: { sms_template: { name_en: 'Kit reminder', workflow_stage_code: 'documents_pending',
                                      custom_variables: %w[country name], enabled: true } }.to_json,
            headers: json_headers(developer)
      expect(response).to have_http_status(:ok)
      expect(SmsTemplate.find_for('kit_reminder'))
        .to have_attributes(name_en: 'Kit reminder', custom_variables: %w[name country], enabled: true)

      patch '/api/v1/admin/sms_templates/registered',
            params: { sms_template: { name_en: 'Renamed', template_id_en: '30001' } }.to_json,
            headers: json_headers(developer)
      expect(SmsTemplate.find_for('registered')).to have_attributes(name_en: nil, template_id_en: '30001')
    end

    it 'deletes a custom message nothing was sent with, but not one that was used or a built-in one' do
      create(:sms_template, message_code: 'unused_custom', custom: true, name_en: 'A', name_ur: 'ا', enabled: false)
      create(:sms_template, message_code: 'used_custom', custom: true, name_en: 'B', name_ur: 'ب', enabled: false)
      assignment = create(:candidate_assignment)
      CandidateSmsDelivery.create!(candidate: assignment.candidate, candidate_assignment: assignment,
                                   message_code: 'used_custom', dedupe_key: 'used_custom:1', locale: 'en')

      delete '/api/v1/admin/sms_templates/unused_custom', headers: auth_headers(developer)
      expect(response).to have_http_status(:ok)
      expect(SmsTemplate.find_for('unused_custom')).to be_nil

      delete '/api/v1/admin/sms_templates/used_custom', headers: auth_headers(developer)
      expect(response).to have_http_status(:unprocessable_content)

      delete '/api/v1/admin/sms_templates/registered', headers: auth_headers(developer)
      expect(response).to have_http_status(:not_found)
      expect(SmsTemplate.where(message_code: %w[used_custom registered]).count).to eq(2)
    end

    it 'forbids an admin from adding one' do
      post '/api/v1/admin/sms_templates', params: custom_params.to_json,
                                          headers: json_headers(create(:user, role: 'super_user'))

      expect(response).to have_http_status(:forbidden)
    end
  end
end
