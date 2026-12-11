# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin candidate medical skip', type: :request do
  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  def headers_for(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    token = response.parsed_body.dig('data', 'access_token')
    { 'Authorization' => "Bearer #{token}", 'Content-Type' => 'application/json',
      'Idempotency-Key' => SecureRandom.uuid }
  end

  def nominated_candidate
    candidate = create(:candidate, status_code: 'verified')
    nomination = WorkflowStage.find_by!(code: 'verified')
    assignment = create(:candidate_assignment, candidate:, country: process_country(:saudi_arabia),
                                               current_workflow_stage: nomination)
    create_verified_bank_detail(assignment:)
    [candidate, assignment]
  end

  def post_skip(candidate, user, reason: 'Client waived the medical')
    post "/api/v1/admin/candidates/#{candidate.public_id}/medical_skip",
         params: { medical_skip: { reason: } }.to_json, headers: headers_for(user)
  end

  it 'skips the medical and returns the new workflow state' do
    candidate, assignment = nominated_candidate

    post_skip(candidate, create(:user, role: 'business_unit_admin'))

    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig('data', 'workflow', 'candidate_id')).to eq(candidate.public_id)
    expect(assignment.reload.candidate_medical_results.sole.outcome_code).to eq('not_required')
  end

  it 'refuses a blank reason, and staff without manage_workflow' do
    candidate, = nominated_candidate

    post_skip(candidate, create(:user, role: 'business_unit_admin'), reason: '')
    expect(response).to have_http_status(:unprocessable_content)

    post_skip(candidate, create_staff_without('manage_workflow'))
    expect(response).to have_http_status(:forbidden)
  end
end
