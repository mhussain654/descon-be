# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Staff user passwords', type: :request do
  before { ensure_staff_authorization_reference_data! }

  let(:developer) { create(:user, role: 'developer') }
  let(:target) { create(:user, role: 'super_user') }
  let(:new_password) { 'BrandNewPass456!' }

  def sign_in(user, password: 'Password123!')
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: } }
    response.parsed_body.dig('data', 'access_token')
  end

  def change_password(user, as:, password: new_password, confirmation: password, headers: {})
    token = as && sign_in(as)
    headers = headers.merge('Authorization' => "Bearer #{token}") if token
    patch "/api/v1/users/#{user.public_id}/password",
          params: { user: { password:, password_confirmation: confirmation } }, headers: headers
  end

  it 'lets a developer set a new password, which works at once while the old one stops' do
    change_password(target, as: developer)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('data', 'user', 'id')).to eq(target.public_id)
    expect(sign_in(target)).to be_nil
    expect(sign_in(target, password: new_password)).to be_present
  end

  it 'signs the person out everywhere' do
    old_token = sign_in(target)
    change_password(target, as: developer)

    get '/api/v1/users/profile', headers: { 'Authorization' => "Bearer #{old_token}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'unlocks an account locked by too many wrong passwords' do
    target.update!(failed_attempts: 5, locked_at: Time.current)

    change_password(target, as: developer)

    expect(target.reload).to have_attributes(failed_attempts: 0, locked_at: nil)
  end

  it 'audits who changed whose password, without the password' do
    change_password(target, as: developer)

    event = AuditEvent.find_by!(action_code: 'staff_user_password_changed')
    expect(event).to have_attributes(actor_id: developer.id, entity_id: target.id)
    expect(event.metadata).to eq('target_public_id' => target.public_id)
  end

  it 'refuses a short, blank or unconfirmed password and keeps the old one' do
    [['short', 'short', 'password'], ['', '', 'password'],
     [new_password, 'Different456!', 'password_confirmation']].each do |password, confirmation, field|
      change_password(target, as: developer, password:, confirmation:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq(field)
    end
    expect(sign_in(target)).to be_present
  end

  it 'refuses a developer account and an invited person' do
    [create(:user, role: 'developer'), create(:user, role: 'executive', staff_state: 'invited')].each do |user|
      expect { change_password(user, as: developer) }.not_to(change { user.reload.encrypted_password })
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "refuses one's own password" do
    change_password(developer, as: developer)

    expect(response).to have_http_status(:forbidden)
  end

  it 'refuses an unauthenticated request' do
    change_password(target, as: nil)

    expect(response).to have_http_status(:unauthorized)
  end

  context 'with a Super User' do
    let(:super_user) { create(:user, role: 'super_user') }

    it 'is refused by default' do
      change_password(create(:user, role: 'executive'), as: super_user)

      expect(response).to have_http_status(:forbidden)
    end

    it 'may once the permission is handed on, but never reaches a developer' do
      grant_permission!('super_user', 'change_staff_passwords')

      change_password(create(:user, role: 'executive'), as: super_user)
      expect(response).to have_http_status(:ok)

      change_password(developer, as: super_user)
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'needs manage_staff_users as well' do
    grant_permission!('executive', 'change_staff_passwords')

    change_password(create(:user, role: 'executive'), as: create(:user, role: 'executive'))

    expect(response).to have_http_status(:not_found).or have_http_status(:forbidden)
  end
end
