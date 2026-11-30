# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Workflow Stage Call Scripts', type: :request do
  before do
    ensure_staff_authorization_reference_data!
    # db:seed creates real WorkflowStageCallScript rows (including for
    # 'verified'/'fee_paid'/'mobilized') against a freshly prepared test
    # database (see spec/tasks/db_seed_spec.rb's comment on db:prepare
    # running seeds outside any rolled-back RSpec transaction). These
    # examples assert about exactly which rows exist per stage code, so
    # they need a clean slate regardless of what seeded earlier.
    WorkflowStageCallScript.delete_all
  end

  def login_as(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    response.parsed_body.dig('data', 'access_token')
  end

  def auth_headers(user)
    { 'Authorization' => "Bearer #{login_as(user)}" }
  end

  describe 'GET /api/v1/admin/workflow_stage_call_scripts' do
    it 'lists scripts ordered by workflow_stage_code for an authorized admin' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified')
      create(:workflow_stage_call_script, workflow_stage_code: 'fee_paid')

      get '/api/v1/admin/workflow_stage_call_scripts', headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      codes = response.parsed_body['data'].pluck('workflow_stage_code')
      expect(codes).to eq(%w[fee_paid verified])
    end

    it 'forbids a staff member without manage_ai_call_scripts' do
      finance = create(:user, role: 'finance')

      get '/api/v1/admin/workflow_stage_call_scripts', headers: auth_headers(finance)

      expect(response).to have_http_status(:forbidden)
    end

    it 'rejects an unauthenticated request' do
      get '/api/v1/admin/workflow_stage_call_scripts'

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH /api/v1/admin/workflow_stage_call_scripts/:workflow_stage_code' do
    it 'updates both language announcements and the active flag, recording the actor and an audit event' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified', active: false)

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: {
              announcement_en: 'Approved wording.', announcement_ur: 'منظور شدہ عبارت۔', active: true
            } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'announcement_en')).to eq('Approved wording.')
      expect(response.parsed_body.dig('data', 'announcement_ur')).to eq('منظور شدہ عبارت۔')
      expect(response.parsed_body.dig('data', 'active')).to be(true)
      expect(response.parsed_body.dig('data', 'updated_by', 'id')).to eq(admin.public_id)

      audit = AuditEvent.find_by(entity_type: 'WorkflowStageCallScript',
                                 action_code: 'workflow_stage_call_script_updated')
      expect(audit.actor).to eq(admin)
      expect(audit.metadata['workflow_stage_code']).to eq('verified')
    end

    it 'allows clearing announcement_ur back to blank (Urdu wording not ready yet)' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified', announcement_ur: 'موجودہ عبارت')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { announcement_ur: '' } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'announcement_ur')).to be_nil
    end

    it "renames a call block, and clearing the name shows the stage's name again" do
      developer = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified')
      headers = auth_headers(developer).merge('Content-Type' => 'application/json')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { title_en: ' Documents verified call ',
                                                    title_ur: 'تصدیق کال' } }.to_json,
            headers: headers
      expect(response.parsed_body.fetch('data')).to include('title_en' => 'Documents verified call',
                                                            'title_ur' => 'تصدیق کال')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { title_en: '', title_ur: '' } }.to_json, headers: headers
      expect(response.parsed_body.fetch('data')).to include('title_en' => nil, 'title_ur' => nil)
    end

    it 'returns 404 for a stage with no script row' do
      admin = create(:user, role: 'developer')

      patch '/api/v1/admin/workflow_stage_call_scripts/mobilized',
            params: { workflow_stage_call_script: { active: true } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:not_found)
    end

    it 'forbids a staff member without manage_ai_call_scripts' do
      finance = create(:user, role: 'finance')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { active: true } }.to_json,
            headers: auth_headers(finance).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:forbidden)
    end

    it 'sets and returns the RoboCall voice id, which replaces the need for announcement text' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified', active: false)

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { voice_id: '102', announcement_en: nil, active: true } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'voice_id')).to eq('102')
      expect(response.parsed_body.dig('data', 'active')).to be(true)
    end

    it 'rejects a malformed voice id' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { voice_id: 'bad id!' } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'rejects an invalid update (blank announcement_en)' do
      admin = create(:user, role: 'developer')
      create(:workflow_stage_call_script, workflow_stage_code: 'verified')

      patch '/api/v1/admin/workflow_stage_call_scripts/verified',
            params: { workflow_stage_call_script: { announcement_en: '' } }.to_json,
            headers: auth_headers(admin).merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
