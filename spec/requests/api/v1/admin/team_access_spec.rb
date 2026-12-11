# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Team access', type: :request do
  let(:qatar) { create(:country, code: 'team_qa', name_en: 'Team Qatar') }
  let(:qatar_campaign) { create(:campaign, country: qatar, name: 'Qatar November') }
  let(:super_user) { create(:user, role: 'super_user', name: 'Sara Super') }
  let(:executive) { create(:user, role: 'executive', name: 'Ehsan Executive') }

  before do
    ensure_staff_authorization_reference_data!
    AuditEvent.delete_all
  end

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
  end

  def access_path(user) = "/api/v1/admin/team_members/#{user.public_id}/access"

  def data = response.parsed_body.fetch('data')

  describe 'GET /api/v1/admin/team_members' do
    it 'lists the people below the staff member, with what each covers' do
      executive.campaign_scopes.create!(campaign: qatar_campaign)
      create(:user, role: 'super_user')

      get '/api/v1/admin/team_members', headers: auth_headers(super_user)

      expect(response).to have_http_status(:ok)
      expect(data.pluck('id')).to eq([executive.public_id])
      expect(data.first).to include('role' => 'executive', 'scope_kind' => 'campaigns', 'countries' => [],
                                    'campaigns' => [{ 'id' => qatar_campaign.public_id, 'code' => qatar_campaign.code,
                                                      'name' => 'Qatar November' }])
      expect(response.parsed_body.dig('meta', 'pagination')).to include('page' => 1)
    end

    it 'is forbidden without team access' do
      get '/api/v1/admin/team_members', headers: auth_headers(executive)

      expect(response).to have_http_status(:forbidden)
    end

    it 'rejects an unauthenticated request' do
      get '/api/v1/admin/team_members'

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /api/v1/admin/team_members/:id/access' do
    it 'shows each module’s level, where it comes from, and what may be given' do
      UserModuleLevel.create!(user: executive, access_module: AccessModule.find_by!(code: 'payments'),
                              level: 'read', granted_by: super_user)
      qatar_campaign

      get access_path(executive), headers: auth_headers(super_user)

      expect(response).to have_http_status(:ok)
      expect(data['editable']).to be(true)
      modules = data['modules'].index_by { |row| row['code'] }
      expect(modules['documents']).to include('tier_level' => 'write', 'level' => 'write', 'source' => 'tier',
                                              'set_by' => nil, 'editable' => true)
      expect(modules['payments']).to include('tier_level' => 'none', 'level' => 'read', 'source' => 'personal',
                                             'set_by' => { 'id' => super_user.public_id, 'role' => 'super_user',
                                                           'name' => 'Sara Super' })
      expect(modules['backups']['editable']).to be(false)
      expect(data['options']['countries']).to eq([])
      expect(data['options']['campaigns'].pluck('id')).to include(qatar_campaign.public_id)
    end

    it 'leaves out the modules the viewer cannot use, but shows a developer every module' do
      get access_path(executive), headers: auth_headers(super_user)

      codes = data['modules'].pluck('code')
      expect(codes).to include('documents', 'backups')
      expect(codes).not_to include('audit_log', 'global_announcements', 'developer_tools')

      get access_path(executive), headers: auth_headers(create(:user, role: Role::DEVELOPER))

      expect(data['modules'].pluck('code')).to include('developer_tools')
    end

    it 'hides from a Business Unit Admin what their own role does not reach' do
      admin = create(:user, role: Role::BUSINESS_UNIT_ADMIN)

      get access_path(executive), headers: auth_headers(admin)

      codes = data['modules'].pluck('code')
      expect(codes).to include('documents', 'candidates')
      expect(codes).not_to include('global_announcements', 'settings', 'workflow_corrections', 'developer_tools')
    end

    it 'returns 404 for someone outside the team' do
      get access_path(create(:user, role: 'super_user')), headers: auth_headers(super_user)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'PATCH /api/v1/admin/team_members/:id/access' do
    def patch_access(body, as: super_user)
      patch access_path(executive), params: { access: body }.to_json,
                                    headers: auth_headers(as).merge('Content-Type' => 'application/json')
    end

    it 'sets levels and campaigns, puts a module back to its default, and audits each change' do
      UserModuleLevel.create!(user: executive, access_module: AccessModule.find_by!(code: 'documents'), level: 'none')

      patch_access({ levels: { payments: 'write', documents: nil }, campaign_ids: [qatar_campaign.public_id] })

      expect(response).to have_http_status(:ok)
      modules = data['modules'].index_by { |row| row['code'] }
      expect(modules['payments']).to include('level' => 'write', 'source' => 'personal')
      expect(modules['documents']).to include('level' => 'write', 'source' => 'tier')
      expect(data.dig('user', 'campaigns').pluck('id')).to eq([qatar_campaign.public_id])
      expect(AuditEvent.where(entity_id: executive.id).pluck(:action_code))
        .to contain_exactly('staff_access_level_changed', 'staff_access_level_changed', 'staff_scope_granted')
    end

    it 'refuses a module the staff member does not manage' do
      patch_access({ levels: { audit_log: 'read' } })

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'message'))
        .to eq(I18n.t('api.errors.access_level_not_grantable'))
    end

    it 'lets a Business Unit Admin give campaigns but not levels' do
      admin = create(:user, role: 'business_unit_admin').tap { |user| user.country_scopes.create!(country: qatar) }

      patch_access({ campaign_ids: [qatar_campaign.public_id] }, as: admin)
      expect(response).to have_http_status(:ok)

      patch_access({ levels: { payments: 'read' } }, as: admin)
      expect(response).to have_http_status(:forbidden)
    end

    it 'rejects a malformed body' do
      patch_access({ levels: { payments: 5 } })
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('access.levels.payments')

      patch_access({ campaign_ids: 'everything' })
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('access.campaign_ids')

      patch_access({ levels: 'all' })
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('access.levels')
    end

    it 'is forbidden with team access read only' do
      viewer = create(:user, role: 'business_unit_admin', module_levels_by_code: { 'team_assignments' => 'read' })

      patch_access({ campaign_ids: [] }, as: viewer)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'scope kind on PATCH /api/v1/admin/team_members/:id/access' do
    it 'lets a developer change it and shows it' do
      developer = create(:user, role: 'developer')

      patch access_path(executive), params: { access: { scope_kind: 'countries' } },
                                    headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:ok)
      expect(data['scope_kind']).to eq('own' => 'countries', 'tier' => 'campaigns', 'editable' => true)
      expect(data.dig('user', 'scope_kind')).to eq('countries')
    end

    it 'offers a developer both kinds of choice, and takes the new kind with its countries in one save' do
      developer = create(:user, role: 'developer')
      qatar_campaign
      headers = auth_headers(developer)

      get access_path(executive), headers: headers
      expect(data['options']['countries'].pluck('code')).to include(qatar.code)
      expect(data['options']['campaigns'].pluck('id')).to include(qatar_campaign.public_id)

      patch access_path(executive), params: { access: { scope_kind: 'countries', country_codes: [qatar.code] } },
                                    headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(data.dig('user', 'scope_kind')).to eq('countries')
      expect(executive.reload.country_scopes.map(&:country)).to eq([qatar])
    end

    it 'is refused for a Super User and does not offer it' do
      get access_path(executive), headers: auth_headers(super_user)
      expect(data['scope_kind']).to include('editable' => false)

      patch access_path(executive), params: { access: { scope_kind: 'all' } },
                                    headers: auth_headers(super_user), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it 'refuses a scope kind that is not text' do
      patch access_path(executive), params: { access: { scope_kind: %w[all] } },
                                    headers: auth_headers(create(:user, role: 'developer')), as: :json

      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('access.scope_kind')
    end
  end
end
