# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Users Management', type: :request do
  include ActiveJob::TestHelper

  let(:admin_password) { 'Password123!' }

  around do |example|
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionMailer::Base.deliveries.clear
    clear_enqueued_jobs
    clear_performed_jobs
    example.run
  ensure
    Rails.cache = original_cache
    ActionMailer::Base.deliveries.clear
    clear_enqueued_jobs
    clear_performed_jobs
  end

  before do
    ensure_staff_authorization_reference_data!
  end

  def login_as(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: admin_password } }
    response.parsed_body.dig('data', 'access_token')
  end

  describe 'POST /api/v1/users' do
    it 'allows an authorized admin to invite a staff user' do
      admin = create(:user, role: 'super_user', password: admin_password)

      perform_enqueued_jobs do
        post '/api/v1/users',
             params: { user: { name: 'New Staff', email: 'invited.staff@example.com', role: 'executive' } },
             headers: { 'Authorization' => "Bearer #{login_as(admin)}" }
      end

      expect(response).to have_http_status(:created)
      invited_user = User.find_by!(email: 'invited.staff@example.com')
      expect(invited_user.staff_state).to eq('invited')
      expect(response.parsed_body.dig('data', 'user', 'staff_state')).to eq('invited')
      expect(response.parsed_body.dig('data', 'user')).not_to have_key('invitation_token_digest')
      expect(ActionMailer::Base.deliveries.last.to).to eq([invited_user.email])
      expect(
        AuditEvent.where(action_code: 'staff_user_invited', entity_type: 'User', entity_id: invited_user.id)
      ).to exist
    end

    it 'forbids a staff user without manage_staff_users permission' do
      hr_user = create(:user, role: 'executive', password: admin_password)

      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'forbidden.staff@example.com', role: 'business_unit_admin' } },
           headers: { 'Authorization' => "Bearer #{login_as(hr_user)}" }

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('forbidden')
    end

    it 'rejects duplicate email addresses with a field-addressable validation error' do
      admin = create(:user, role: 'super_user', password: admin_password)
      create(:user, email: 'duplicate.staff@example.com')

      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'duplicate.staff@example.com', role: 'executive' } },
           headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('email')
    end

    it 'rejects invalid roles' do
      admin = create(:user, role: 'super_user', password: admin_password)

      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'invalid-role@example.com', role: 'ghost_role' } },
           headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('role')
    end

    it 'rejects unsupported fields' do
      admin = create(:user, role: 'super_user', password: admin_password)

      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'mass-assign@example.com', role: 'executive', active: true } },
           headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('user.active')
    end

    it 'returns Urdu validation messages when requested' do
      admin = create(:user, role: 'super_user', password: admin_password)

      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'mass-assign-ur@example.com', role: 'executive',
                             active: true } },
           headers: { 'Authorization' => "Bearer #{login_as(admin)}", 'X-Locale' => 'ur' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq(
        I18n.t('api.errors.unsupported_attribute', locale: :ur)
      )
      expect(response.headers['Content-Language']).to eq('ur')
    end
  end

  describe 'POST /api/v1/users with a password (developer)' do
    let(:new_password) { 'Direct-Account-9' }

    def create_directly(actor, password: new_password, confirmation: new_password)
      post '/api/v1/users',
           params: { user: { name: 'New Staff', email: 'direct.staff@example.com', role: 'executive', password:,
                             password_confirmation: confirmation } },
           headers: { 'Authorization' => "Bearer #{login_as(actor)}" }
    end

    it 'creates an active account with no invitation, which can sign in straight away' do
      developer = create(:user, role: 'developer', password: admin_password)

      expect { create_directly(developer) }.not_to have_enqueued_job(Users::InvitationDeliveryJob)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body.dig('data', 'user', 'staff_state')).to eq('active')
      user = User.find_by!(email: 'direct.staff@example.com')
      expect(user).to have_attributes(staff_state: 'active', role: 'executive', invited_by: developer)
      audit = AuditEvent.find_by!(action_code: 'staff_user_created')
      expect(audit.metadata.to_json).not_to include(new_password)

      post '/api/v1/auth/login', params: { auth: { email: user.email, password: new_password } }
      expect(response.parsed_body.dig('data', 'access_token')).to be_present
    end

    it 'refuses a password from an admin: only developers create accounts directly' do
      admin = create(:user, role: 'super_user', password: admin_password)

      create_directly(admin)

      expect(response).to have_http_status(:forbidden)
      expect(User.find_by(email: 'direct.staff@example.com')).to be_nil
    end

    it 'refuses a short password or one that does not match its confirmation' do
      developer = create(:user, role: 'developer', password: admin_password)

      create_directly(developer, password: 'Short-pass1', confirmation: 'Short-pass1')
      expect(response).to have_http_status(:unprocessable_content)

      create_directly(developer, confirmation: 'Something-Else-9')
      expect(response).to have_http_status(:unprocessable_content)
      expect(User.find_by(email: 'direct.staff@example.com')).to be_nil
    end
  end

  describe 'PATCH /api/v1/users/:id' do
    it 'renames a staff member, records old and new name, and keeps their sessions' do
      admin = create(:user, role: 'super_user', password: admin_password, email: 'renaming-admin@example.com')
      target = create(:user, role: 'executive', name: 'Bilal', password: admin_password,
                             email: 'rename-target@example.com')
      target_access_token = login_as(target)

      patch "/api/v1/users/#{target.public_id}",
            params: { user: { name: 'Bilal Ahmed' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'user', 'name')).to eq('Bilal Ahmed')
      expect(AuditEvent.find_by!(action_code: 'staff_user_renamed', entity_id: target.id))
        .to have_attributes(actor: admin, metadata: include('before' => { 'name' => 'Bilal' },
                                                            'after' => { 'name' => 'Bilal Ahmed' }))
      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{target_access_token}" }
      expect(response).to have_http_status(:ok)
    end

    it 'allows an authorized admin to change role and revokes the target sessions immediately' do
      admin = create(:user, role: 'super_user', password: admin_password, email: 'acting-admin@example.com')
      target = create(:user, role: 'executive', password: admin_password, email: 'target-user@example.com')
      target_access_token = login_as(target)

      patch "/api/v1/users/#{target.public_id}",
            params: { user: { role: 'business_unit_admin' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'user', 'role')).to eq('business_unit_admin')

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{target_access_token}" }
      expect(response).to have_http_status(:unauthorized)
    end

    it 'does not revoke unrelated sessions when updating a staff user' do
      admin = create(:user, role: 'super_user', password: admin_password, email: 'actor-2@example.com')
      target = create(:user, role: 'executive', password: admin_password, email: 'target-2@example.com')
      unrelated = create(:user, role: 'business_unit_admin', password: admin_password, email: 'unrelated@example.com')
      unrelated_access_token = login_as(unrelated)

      patch "/api/v1/users/#{target.public_id}",
            params: { user: { role: 'executive' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{unrelated_access_token}" }
      expect(response).to have_http_status(:ok)
    end

    it 'rejects self-suspension' do
      admin = create(:user, role: 'super_user', password: admin_password)

      patch "/api/v1/users/#{admin.public_id}",
            params: { user: { staff_state: 'suspended' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('user.staff_state')
    end

    it 'rejects suspending the final active admin' do
      admin = create(:user, role: 'super_user', password: admin_password)

      patch "/api/v1/users/#{admin.public_id}",
            params: { user: { staff_state: 'suspended' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0,
                                      'message')).to eq(I18n.t('api.errors.min_active_super_users', count: 2))
    end

    it 'rejects demoting the final active admin' do
      admin = create(:user, role: 'super_user', password: admin_password)

      patch "/api/v1/users/#{admin.public_id}",
            params: { user: { role: 'executive' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('user.role')
    end

    it 'rejects invalid staff states' do
      admin = create(:user, role: 'super_user', password: admin_password)
      target = create(:user, role: 'executive', password: admin_password)

      patch "/api/v1/users/#{target.public_id}",
            params: { user: { staff_state: 'ghost_state' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('staff_state')
    end

    it 'rejects unsupported fields on update' do
      admin = create(:user, role: 'super_user', password: admin_password)
      target = create(:user, role: 'executive', password: admin_password)

      patch "/api/v1/users/#{target.public_id}",
            params: { user: { role: 'executive', email: 'nope@example.com' } },
            headers: { 'Authorization' => "Bearer #{login_as(admin)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('user.email')
    end
  end
end
