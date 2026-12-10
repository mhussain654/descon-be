# frozen_string_literal: true

require 'rails_helper'

# Ticket 2: with the App Settings switch `access_scoping` on, each staff member
# sees and acts on only the candidates in the countries or campaigns they cover.
RSpec.describe 'API V1 Admin data scoping', type: :request do
  def pakistan = @pakistan ||= create(:country, code: 'scope_pk', name_en: 'Scope Pakistan')
  def oman = @oman ||= create(:country, code: 'scope_om', name_en: 'Scope Oman')
  def pakistan_campaign = @pakistan_campaign ||= create(:campaign, country: pakistan)
  def oman_campaign = @oman_campaign ||= create(:campaign, country: oman)

  def assignment_named(full_name, country:, campaign:)
    create(:candidate_assignment, country:, campaign:, candidate: create(:candidate, full_name:))
  end

  def pakistan_assignment
    @pakistan_assignment ||= assignment_named('Pakistan Candidate', country: pakistan, campaign: pakistan_campaign)
  end

  def oman_assignment = @oman_assignment ||= assignment_named('Oman Candidate', country: oman, campaign: oman_campaign)

  def super_user = @super_user ||= create(:user, role: 'super_user')

  def country_admin
    @country_admin ||= create(:user, role: 'business_unit_admin').tap do |user|
      user.country_scopes.create!(country: pakistan)
    end
  end

  def campaign_executive
    @campaign_executive ||= create(:user, role: 'executive').tap do |user|
      user.campaign_scopes.create!(campaign: oman_campaign)
    end
  end

  before do
    ensure_staff_authorization_reference_data!
    pakistan_assignment
    oman_assignment
    ensure_canonical_workflow_stages!
    AuditEvent.delete_all
    AppFeatureSetting.current.update!(access_scoping_enabled: true)
  end

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
  end

  def listed_names(user)
    get '/api/v1/admin/candidates', headers: auth_headers(user)
    expect(response).to have_http_status(:ok)
    response.parsed_body.fetch('data').pluck('full_name')
  end

  describe 'candidate lists' do
    it 'shows a Business Unit Admin only candidates in their countries' do
      expect(listed_names(country_admin)).to eq(['Pakistan Candidate'])
    end

    it 'shows an Executive only candidates in their campaigns' do
      expect(listed_names(campaign_executive)).to eq(['Oman Candidate'])
    end

    it 'shows a Super User every candidate' do
      expect(listed_names(super_user)).to contain_exactly('Pakistan Candidate', 'Oman Candidate')
    end

    it 'shows everyone everything while the switch is off' do
      AppFeatureSetting.current.update!(access_scoping_enabled: false)

      expect(listed_names(campaign_executive)).to contain_exactly('Pakistan Candidate', 'Oman Candidate')
    end
  end

  describe 'a candidate outside the person’s scope' do
    it 'is not found, as if it did not exist' do
      get "/api/v1/admin/candidates/#{oman_assignment.candidate.public_id}", headers: auth_headers(country_admin)

      expect(response).to have_http_status(:not_found)
    end

    it 'is found when covered' do
      get "/api/v1/admin/candidates/#{pakistan_assignment.candidate.public_id}", headers: auth_headers(country_admin)

      expect(response).to have_http_status(:ok)
    end

    it 'hides its payments' do
      create(:payment, candidate_assignment: pakistan_assignment)
      hidden = create(:payment, candidate_assignment: oman_assignment)
      headers = auth_headers(create(:user, :finance).tap do |user|
        user.campaign_scopes.create!(campaign: pakistan_campaign)
      end)

      get '/api/v1/admin/payments', headers: headers
      expect(response.parsed_body.fetch('data').pluck('id')).not_to include(hidden.public_id)

      get "/api/v1/admin/payments/#{hidden.public_id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'the audit log' do
    it 'shows a Business Unit Admin only events about candidates they cover' do
      covered = create(:audit_event, candidate_assignment: pakistan_assignment)
      create(:audit_event, candidate_assignment: oman_assignment)

      get '/api/v1/admin/audit_events', headers: auth_headers(country_admin)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('data').pluck('id')).to eq([covered.id])
    end
  end

  describe 'campaigns' do
    it 'lists only the campaigns the person covers' do
      get '/api/v1/admin/campaigns', headers: auth_headers(campaign_executive)

      expect(response.parsed_body.fetch('data').pluck('id')).to eq([oman_campaign.public_id])
    end

    it 'refuses a working campaign the person does not cover' do
      patch '/api/v1/users/profile', params: { profile: { selected_campaign_id: pakistan_campaign.public_id } },
                                     headers: auth_headers(campaign_executive)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('profile.selected_campaign_id')
    end

    it 'lets a Business Unit Admin create campaigns only in their countries' do
      headers = auth_headers(country_admin).merge('Idempotency-Key' => SecureRandom.uuid)
      post '/api/v1/admin/campaigns', params: { campaign: { country_code: oman.code } }, headers: headers

      expect(response).to have_http_status(:unprocessable_content)

      post '/api/v1/admin/campaigns', params: { campaign: { country_code: pakistan.code } },
                                      headers: headers.merge('Idempotency-Key' => SecureRandom.uuid)
      expect(response).to have_http_status(:created)
    end
  end
end
