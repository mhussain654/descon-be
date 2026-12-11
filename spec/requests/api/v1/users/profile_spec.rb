# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 User Profile', type: :request do
  before do
    ensure_staff_authorization_reference_data!
  end

  def login_as(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    response.parsed_body.fetch('data')
  end

  describe 'GET /api/v1/users/profile' do
    it 'returns the authenticated profile for every supported active staff role' do
      %w[admin hr mps finance management].each do |role|
        user = create_staff_persona(role, email: "#{role}-profile@example.com", password: 'Password123!')
        tokens = login_as(user)

        get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.dig('data', 'email')).to eq(user.email)
        expect(response.parsed_body.dig('data', 'role')).to eq(user.role)
        expect(response.parsed_body.dig('data', 'permissions')).to eq(user.effective_permission_codes)
      end
    end

    it 'returns active effective permission codes in deterministic order' do
      user = create(:user, role: 'super_user', email: 'permissions-profile@example.com', password: 'Password123!')
      deactivate_module_for!('manage_staff_users')
      tokens = login_as(user)

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'permissions')).to eq(user.reload.effective_permission_codes)
      expect(response.parsed_body.dig('data', 'permissions')).not_to include('manage_staff_users')
      expect(response.parsed_body.dig('data', 'permissions')).to eq(
        response.parsed_body.dig('data', 'permissions').sort
      )
    end

    it 'returns an empty permissions array when the role has no module levels' do
      user = create(:user, role: 'executive', email: 'no-permissions-profile@example.com', password: 'Password123!')
      user.staff_role.module_levels.delete_all
      tokens = login_as(user)

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'permissions')).to eq([])
    end

    it 'denies access when the role is inactive' do
      user = create(:user, role: 'business_unit_admin', email: 'inactive-role-profile@example.com',
                           password: 'Password123!')
      tokens = login_as(user)
      user.staff_role.update!(active: false)

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('forbidden')
    end

    it 'rejects requests without authentication' do
      get '/api/v1/users/profile'

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'rejects an invalid jwt' do
      get '/api/v1/users/profile', headers: { 'Authorization' => 'Bearer invalid.token' }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'rejects an expired staff token' do
      user = create(:user, role: 'business_unit_admin', email: 'management-profile@example.com',
                           password: 'Password123!')
      tokens = login_as(user)

      travel_to((Authentication::TokenIssuer::ACCESS_TOKEN_TTL + 1.second).from_now) do
        get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }
      end

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'rejects a candidate token on a staff endpoint' do
      candidate = create(:candidate)
      candidate_session = create(:candidate_session, candidate:)
      token = CandidateAuthentication::TokenIssuer.call(candidate:, candidate_session:)

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{token}" }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'rejects revoked staff sessions even with an otherwise valid access token' do
      user = create(:user, role: 'business_unit_admin', email: 'revoked-management@example.com',
                           password: 'Password123!')
      tokens = login_as(user)
      Session.last.revoke!

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unauthorized')
    end

    it 'rejects inactive users even with a previously issued token' do
      user = create(:user, role: 'business_unit_admin', email: 'inactive-management@example.com',
                           password: 'Password123!')
      tokens = login_as(user)
      user.update!(active: false)

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{tokens.fetch('access_token')}" }

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('inactive_account')
    end
  end

  describe 'PATCH /api/v1/users/profile' do
    let(:user) { create(:user, role: 'executive') }
    let(:headers) { { 'Authorization' => "Bearer #{login_as(user).fetch('access_token')}" } }

    it 'saves the working campaign and shows it on the profile' do
      campaign = create(:campaign)

      patch '/api/v1/users/profile', params: { profile: { selected_campaign_id: campaign.public_id } }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data',
                                      'selected_campaign')).to include('id' => campaign.public_id,
                                                                       'code' => campaign.code)
      expect(user.reload.selected_campaign).to eq(campaign)

      get '/api/v1/users/profile', headers: headers
      expect(response.parsed_body.dig('data', 'selected_campaign', 'id')).to eq(campaign.public_id)
    end

    it "gives the working campaign's country stages in order, and none for a campaign with no country" do
      user.update!(selected_campaign: create(:campaign, country: process_country(:qatar)))

      get '/api/v1/users/profile', headers: headers

      stage_codes = response.parsed_body.dig('data', 'selected_campaign', 'stage_codes')
      expect(stage_codes.first(2)).to eq(%w[registered documents_pending])
      expect(stage_codes).to include('qvc_appointment_booked')
      expect(stage_codes).not_to include('gamca_medical_pending', 'campaign_nomination')

      user.update!(selected_campaign: create(:campaign, :test))
      get '/api/v1/users/profile', headers: headers
      expect(response.parsed_body.dig('data', 'selected_campaign', 'stage_codes')).to be_nil
    end

    it 'goes back to all campaigns with an empty value' do
      user.update!(selected_campaign: create(:campaign))

      patch '/api/v1/users/profile', params: { profile: { selected_campaign_id: '' } }, headers: headers

      expect(response.parsed_body.dig('data', 'selected_campaign')).to be_nil
      expect(user.reload.selected_campaign).to be_nil
    end

    it 'refuses an unknown or retired campaign' do
      retired = create(:campaign, active: false)

      patch '/api/v1/users/profile', params: { profile: { selected_campaign_id: retired.public_id } }, headers: headers

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('profile.selected_campaign_id')
    end

    it 'lets staff set their own name, records old and new name, and leaves the campaign alone' do
      campaign = create(:campaign)
      user.update!(name: 'Adil', selected_campaign: campaign)

      patch '/api/v1/users/profile', params: { profile: { name: '  Adil   Raza ' } }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'name')).to eq('Adil Raza')
      expect(user.reload).to have_attributes(name: 'Adil Raza', selected_campaign: campaign)
      expect(AuditEvent.find_by!(action_code: 'staff_user_renamed', entity_id: user.id))
        .to have_attributes(actor: user, metadata: include('before' => { 'name' => 'Adil' },
                                                           'after' => { 'name' => 'Adil Raza' }))
    end

    it 'refuses a blank name, and records nothing when the name is unchanged' do
      user.update!(name: 'Adil')

      patch '/api/v1/users/profile', params: { profile: { name: ' ' } }, headers: headers
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('profile.name')

      patch '/api/v1/users/profile', params: { profile: { name: 'Adil' } }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(AuditEvent.where(action_code: 'staff_user_renamed')).not_to exist
    end

    it 'rejects an unauthenticated request' do
      patch '/api/v1/users/profile', params: { profile: { selected_campaign_id: '' } }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'staff profile photo' do
    let(:user) { create(:user, role: 'executive') }
    let(:headers) { { 'Authorization' => "Bearer #{login_as(user).fetch('access_token')}" } }

    it 'adds, exposes, replaces, and removes only the signed-in user photo' do
      other = create(:user, role: 'executive')

      put '/api/v1/users/profile/photo',
          params: { profile_photo: { photo: fixture_upload('test.jpg', 'image/jpeg') } }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to eq('private, no-store')
      expect(response.parsed_body.dig('data', 'photo_url')).to start_with('/rails/active_storage/blobs/proxy/')
      expect(user.reload.profile_photo).to be_attached
      expect(other.profile_photo).not_to be_attached
      first_blob_id = user.profile_photo.blob_id

      put '/api/v1/users/profile/photo',
          params: { profile_photo: { photo: fixture_upload('test.png', 'image/png') } }, headers: headers
      expect(user.reload.profile_photo.blob_id).not_to eq(first_blob_id)

      get '/api/v1/users/profile', headers: headers
      expect(response.parsed_body.dig('data', 'photo_url')).to be_present

      delete '/api/v1/users/profile/photo', headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'photo_url')).to be_nil
      expect(user.reload.profile_photo).not_to be_attached
      expect(AuditEvent.where(actor: user).pluck(:action_code)).to include(
        'staff_profile_photo_updated', 'staff_profile_photo_removed'
      )
    end

    it 'rejects missing, non-image, oversized, and unauthenticated uploads' do
      put '/api/v1/users/profile/photo', params: { profile_photo: { photo: '' } }, headers: headers
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('missing_file')

      put '/api/v1/users/profile/photo',
          params: { profile_photo: { photo: fixture_upload('test.pdf', 'image/jpeg') } }, headers: headers
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('unsupported_file_type')

      stub_const('Users::ProfilePhotos::UpdateService::MAX_FILE_BYTES', 10)
      put '/api/v1/users/profile/photo',
          params: { profile_photo: { photo: fixture_upload('test.jpg', 'image/jpeg') } }, headers: headers
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('file_too_large')

      put '/api/v1/users/profile/photo', params: { profile_photo: { photo: fixture_upload('test.jpg', 'image/jpeg') } }
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
