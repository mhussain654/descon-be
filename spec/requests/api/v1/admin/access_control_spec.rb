# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Access control', type: :request do
  before do
    ensure_staff_authorization_reference_data!
    AuditEvent.delete_all
  end

  def developer = @developer ||= create(:user, role: 'developer')
  def super_user = @super_user ||= create(:user, role: 'super_user')

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
  end

  def data = response.parsed_body.fetch('data')
  def tier_json(code) = data.fetch('tiers').find { |tier| tier['code'] == code }
  def module_json(code) = data.fetch('modules').find { |access_module| access_module['code'] == code }

  describe 'GET /api/v1/admin/access_control' do
    it 'gives a developer the tiers, modules, defaults and rules' do
      create(:user, role: 'executive')

      get '/api/v1/admin/access_control', headers: auth_headers(developer)

      expect(response).to have_http_status(:ok)
      expect(data['tiers'].first(4).pluck('code')).to eq(%w[developer super_user business_unit_admin executive])
      expect(tier_json('developer')).to include('locked' => true, 'rank' => 100)
      expect(tier_json('executive')).to include('name' => 'Executive', 'scope_kind' => 'campaigns', 'active' => true,
                                                'active_staff_count' => 1, 'locked' => false)
      expect(module_json('developer_tools')).to include('locked' => true, 'allowed_levels' => %w[manage])
      expect(data.dig('defaults', 'executive')).to include('documents' => 'write')
      expect(data.dig('defaults', 'executive')).not_to have_key('payments')
      expect(data['rules']).to eq('cascade_removal' => true, 'min_active_super_users' => 1, 'active_super_users' => 0)
    end

    it 'is forbidden to a Super User' do
      get '/api/v1/admin/access_control', headers: auth_headers(super_user)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'POST /api/v1/admin/staff_tiers' do
    it 'adds a tier' do
      post '/api/v1/admin/staff_tiers',
           params: { tier: { code: 'team_lead', name_en: 'Team lead', name_ur: 'ٹیم لیڈ', rank: 50,
                             scope_kind: 'countries' } },
           headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:created)
      expect(tier_json('team_lead')).to include('name' => 'Team lead', 'rank' => 50, 'system_defined' => false)
    end

    it 'explains a rank already taken' do
      post '/api/v1/admin/staff_tiers', params: { tier: { code: 'team_lead', name_en: 'Lead', rank: 60 } },
                                        headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0)).to include('field' => 'tier.rank',
                                                               'message' => I18n.t('api.errors.rank_taken'))
    end

    it 'is forbidden to a Super User' do
      post '/api/v1/admin/staff_tiers', params: { tier: { code: 'x', name_en: 'X', rank: 50 } },
                                        headers: auth_headers(super_user), as: :json

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'PATCH /api/v1/admin/staff_tiers/:code' do
    it 'changes a tier' do
      patch '/api/v1/admin/staff_tiers/executive', params: { tier: { name_en: 'Officer', rank: 45 } },
                                                   headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:ok)
      expect(tier_json('executive')).to include('name' => 'Officer', 'name_en' => 'Officer', 'rank' => 45)
    end

    it 'keeps the developer tier' do
      patch '/api/v1/admin/staff_tiers/developer', params: { tier: { rank: 90 } },
                                                   headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'answers 404 for an unknown tier' do
      patch '/api/v1/admin/staff_tiers/nope', params: { tier: { rank: 45 } }, headers: auth_headers(developer),
                                              as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'PATCH /api/v1/admin/staff_tiers/:code/default_levels' do
    it 'sets and clears a tier’s defaults' do
      patch '/api/v1/admin/staff_tiers/executive/default_levels',
            params: { default_levels: { levels: { payments: 'read', documents: nil } } },
            headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:ok)
      expect(data.dig('defaults', 'executive')).to include('payments' => 'read')
      expect(data.dig('defaults', 'executive')).not_to have_key('documents')
    end

    it 'refuses a malformed body' do
      patch '/api/v1/admin/staff_tiers/executive/default_levels',
            params: { default_levels: { levels: { payments: %w[read] } } }, headers: auth_headers(developer), as: :json
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('defaults.payments')

      patch '/api/v1/admin/staff_tiers/executive/default_levels',
            params: { default_levels: { levels: 'read' } }, headers: auth_headers(developer), as: :json
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('default_levels.levels')
    end
  end

  describe 'PATCH /api/v1/admin/access_modules/:code' do
    it 'changes a module’s levels and whether it is in use' do
      patch '/api/v1/admin/access_modules/payments',
            params: { access_module: { allowed_levels: %w[read manage], active: false } },
            headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:ok)
      expect(module_json('payments')).to include('allowed_levels' => %w[read manage], 'active' => false)
    end
  end

  describe 'PATCH /api/v1/admin/access_control_setting' do
    it 'changes the rules and audits it' do
      patch '/api/v1/admin/access_control_setting',
            params: { access_control_setting: { cascade_removal: false, min_active_super_users: 3 } },
            headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:ok)
      expect(data['rules']).to include('cascade_removal' => false, 'min_active_super_users' => 3)
      event = AuditEvent.find_by!(action_code: 'access_rule_changed')
      expect(event.metadata).to include('before' => { 'cascade_removal' => true, 'min_active_super_users' => 1 },
                                        'after' => { 'cascade_removal' => false, 'min_active_super_users' => 3 })
    end

    it 'refuses a minimum outside 1 to 20' do
      patch '/api/v1/admin/access_control_setting', params: { access_control_setting: { min_active_super_users: 0 } },
                                                    headers: auth_headers(developer), as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe 'GET /api/v1/admin/staff_roles' do
    it 'lists the tiers a Super User may give, with added tiers' do
      Role.create!(code: 'team_lead', name_en: 'Team lead', rank: 50, scope_kind: 'countries', system_defined: false)

      get '/api/v1/admin/staff_roles', headers: auth_headers(super_user)

      expect(response).to have_http_status(:ok)
      expect(data.pluck('code')).to eq(%w[super_user business_unit_admin team_lead executive])
      expect(data.find { |role| role['code'] == 'team_lead' }).to include('name' => 'Team lead', 'rank' => 50)
    end

    it 'is forbidden without the staff users permission' do
      get '/api/v1/admin/staff_roles', headers: auth_headers(create(:user, role: 'executive'))

      expect(response).to have_http_status(:forbidden)
    end
  end
end
