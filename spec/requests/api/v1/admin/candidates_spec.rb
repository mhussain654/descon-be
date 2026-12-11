# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Candidates', type: :request do
  self.use_transactional_tests = false

  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  around do |example|
    IdempotencyKey.delete_all
    AuthenticationEvent.delete_all
    AuditEvent.delete_all
    RefreshToken.delete_all
    CandidateRefreshToken.delete_all
    CandidateWorkflowEvent.delete_all
    CandidateVisaDecision.delete_all
    CandidateFlightDetail.delete_all
    CandidateMedicalResult.delete_all
    CandidateStageHistory.delete_all
    CandidateQvcAttempt.delete_all
    CandidateProtectionRecord.delete_all
    Payment.delete_all
    CandidateDocumentSubmission.delete_all
    CandidateSmsDelivery.delete_all
    CandidateNotification.delete_all
    CandidateBankDetail.delete_all
    CandidateAssignment.delete_all
    Campaign.where(kind: 'regular').delete_all
    CandidateSession.delete_all
    CandidateConsent.delete_all
    Candidate.delete_all
    Session.delete_all
    UserModuleLevel.delete_all
    User.delete_all
    example.run
  ensure
    IdempotencyKey.delete_all
    AuthenticationEvent.delete_all
    AuditEvent.delete_all
    RefreshToken.delete_all
    CandidateRefreshToken.delete_all
    CandidateWorkflowEvent.delete_all
    CandidateVisaDecision.delete_all
    CandidateFlightDetail.delete_all
    CandidateMedicalResult.delete_all
    CandidateStageHistory.delete_all
    CandidateQvcAttempt.delete_all
    CandidateProtectionRecord.delete_all
    Payment.delete_all
    CandidateSmsDelivery.delete_all
    CandidateNotification.delete_all
    CandidateBankDetail.delete_all
    CandidateAssignment.delete_all
    Campaign.where(kind: 'regular').delete_all
    CandidateSession.delete_all
    CandidateConsent.delete_all
    Candidate.delete_all
    Session.delete_all
    UserModuleLevel.delete_all
    User.delete_all
  end

  def access_token_for(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    response.parsed_body.dig('data', 'access_token')
  end

  def candidate_token_for(candidate)
    candidate_session = create(:candidate_session, candidate:)
    CandidateAuthentication::TokenIssuer.call(candidate:, candidate_session:)
  end

  def workflow_stage(code)
    WorkflowStage.find_by!(code:)
  end

  # A new candidate always goes into a campaign of their country.
  def create_candidate_params(overrides = {})
    country = Country.order(:id).first
    {
      full_name: 'Jane Applicant', cnic: '42101-1234567-1', mobile_number: '+923001234567', preferred_locale: 'en',
      country_code: country.code, project_code: Project.first.code, craft_code: Craft.first.code,
      registration_number: '500001', campaign_id: create(:campaign, country:).public_id
    }.merge(overrides)
  end

  describe 'GET /api/v1/admin/candidates' do
    it 'includes a zero-filled per-status summary in meta, scoped by every filter except status' do
      admin = create(:user, role: 'super_user')
      country = create(:country)
      matching = create(:candidate, status_code: 'fee_paid')
      create(:candidate_assignment, candidate: matching, country:)
      other_country = create(:candidate, status_code: 'fee_paid')
      create(:candidate_assignment, candidate: other_country)

      get '/api/v1/admin/candidates', params: { filter: { country_code: country.code } },
                                      headers: { 'Authorization' => "Bearer #{access_token_for(admin)}" }

      expect(response).to have_http_status(:ok)
      summary = response.parsed_body.dig('meta', 'summary')
      expect(summary.size).to eq(WorkflowStage::CANONICAL_STAGES.size - WorkflowStage::RETIRED_CODES.size)
      expect(summary.find { |row| row['code'] == 'fee_paid' }).to eq('code' => 'fee_paid', 'count' => 1)
    end

    it 'filters by boarding pass among candidates with a recorded flight and counts both groups' do
      admin = create(:user, role: 'super_user')
      uploaded = create(:candidate, full_name: 'Uploaded Candidate')
      create(:candidate_flight_detail, candidate_assignment: create(:candidate_assignment, candidate: uploaded),
                                       boarding_pass_uploaded_at: Time.current)
      missing = create(:candidate, full_name: 'Missing Candidate')
      create(:candidate_flight_detail, candidate_assignment: create(:candidate_assignment, candidate: missing))
      create(:candidate_assignment, candidate: create(:candidate, full_name: 'No Flight Candidate'))
      headers = { 'Authorization' => "Bearer #{access_token_for(admin)}" }

      get '/api/v1/admin/candidates', params: { filter: { boarding_pass: 'missing' } }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('data').pluck('full_name')).to eq(['Missing Candidate'])
      expect(response.parsed_body.dig('meta', 'boarding_pass_summary')).to eq('uploaded' => 1, 'missing' => 1)

      get '/api/v1/admin/candidates', params: { filter: { boarding_pass: 'uploaded' } }, headers: headers
      expect(response.parsed_body.fetch('data').pluck('full_name')).to eq(['Uploaded Candidate'])

      get '/api/v1/admin/candidates', params: { filter: { boarding_pass: 'sometimes' } }, headers: headers
      expect(response).to have_http_status(:bad_request)
    end

    it 'narrows to one import batch by registered date in Pakistan time, with country' do
      admin = create(:user, role: 'super_user')
      country = create(:country)
      registered = lambda do |name, at, assignment_country = country|
        candidate = create(:candidate, full_name: name, created_at: at)
        create(:candidate_assignment, candidate:, country: assignment_country)
      end
      # 01:00 on 20 Nov in Pakistan is 20:00 UTC on 19 Nov.
      registered.call('Batch Early', Time.utc(2026, 11, 19, 20, 0))
      registered.call('Batch Late', Time.utc(2026, 11, 20, 18, 30))
      registered.call('Day Before', Time.utc(2026, 11, 19, 18, 30))
      registered.call('Other Country', Time.utc(2026, 11, 20, 6, 0), create(:country))
      headers = { 'Authorization' => "Bearer #{access_token_for(admin)}" }

      get '/api/v1/admin/candidates', params: { filter: { registered_from: '2026-11-20', registered_to: '2026-11-20',
                                                          country_code: country.code }, sort: 'full_name' },
                                      headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('data').pluck('full_name')).to eq(['Batch Early', 'Batch Late'])

      get '/api/v1/admin/candidates', params: { filter: { registered_from: 'yesterday' } }, headers: headers
      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('filter.registered_from')
    end

    it 'forbids a staff member without view_candidates/manage_candidates' do
      finance = create_staff_without('view_candidates', 'finance')

      get '/api/v1/admin/candidates', headers: { 'Authorization' => "Bearer #{access_token_for(finance)}" }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'POST /api/v1/admin/candidates' do
    it 'creates a candidate and its initial assignment, auto-advancing to documents_pending' do
      actor = create(:user, role: 'executive')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-1' }

      expect(response).to have_http_status(:created)
      data = response.parsed_body.fetch('data')
      expect(data.fetch('full_name')).to eq('Jane Applicant')
      expect(data.fetch('cnic')).to eq('42101-1234567-1')
      expect(data.fetch('candidate_status')).to eq('documents_pending')
      expect(data.dig('assignment', 'registration_number')).to eq(500_001)
      expect(data.dig('assignment', 'current_workflow_stage', 'code')).to eq('documents_pending')
      expect(AuditEvent.where(action_code: 'candidate_created').count).to eq(1)
    end

    it 'persists and returns normalized next-of-kin profile fields' do
      actor = create(:user, role: 'executive')
      params = create_candidate_params(
        next_of_kin_name: 'Ayesha Ali',
        next_of_kin_relationship: 'Sister',
        next_of_kin_mobile_number: '+92 300 123 4567',
        next_of_kin_cnic: '4210112345671'
      )

      headers = {
        'Authorization' => "Bearer #{access_token_for(actor)}",
        'Idempotency-Key' => 'candidate-next-kin'
      }
      post '/api/v1/admin/candidates', params: { candidate: params }, headers: headers

      expect(response).to have_http_status(:created)
      data = response.parsed_body.fetch('data')
      expect(data).to include(
        'next_of_kin_name' => 'Ayesha Ali',
        'next_of_kin_relationship' => 'Sister',
        'next_of_kin_mobile_number' => '+923001234567',
        'next_of_kin_cnic' => '42101-1234567-1'
      )
      expect(AuditEvent.last.metadata.fetch('changed_fields')).to include('next_of_kin_cnic')
    end

    it 'replays an identical retry under the same idempotency key without creating a second candidate' do
      actor = create(:user, role: 'executive')
      token = access_token_for(actor)
      params = { candidate: create_candidate_params }

      retry_headers = { 'Authorization' => "Bearer #{token}", 'Idempotency-Key' => 'candidate-create-retry' }

      post '/api/v1/admin/candidates', params:, headers: retry_headers
      expect(response).to have_http_status(:created)

      post '/api/v1/admin/candidates', params:, headers: retry_headers
      expect(response).to have_http_status(:created)
      expect(response.headers['Idempotency-Replayed']).to eq('true')
      expect(Candidate.where(cnic: '42101-1234567-1').count).to eq(1)
    end

    it 'is forbidden for a staff member without manage_candidates' do
      actor = create_staff_without('manage_candidates', 'mps')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-forbidden' }

      expect(response).to have_http_status(:forbidden)
      expect(Candidate.count).to eq(0)
    end

    it 'rejects a duplicate CNIC clearly' do
      actor = create(:user, role: 'executive')
      create(:candidate, cnic: '42101-1234567-1')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(registration_number: '500002') },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-dup-cnic' }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('duplicate_cnic')
      expect(error.fetch('field')).to eq('cnic')
    end

    it 'rejects a duplicate mobile number clearly' do
      actor = create(:user, role: 'executive')
      create(:candidate, mobile_number: '+923009998888')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(mobile_number: '+923009998888', cnic: '42101-7654321-9') },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-dup-mobile' }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('duplicate_mobile_number')
      expect(error.fetch('field')).to eq('mobile_number')
    end

    it 'rejects a duplicate passport number clearly' do
      actor = create(:user, role: 'executive')
      create(:candidate, passport_number: 'AB123456')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(passport_number: 'ab123456') },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-dup-passport' }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('duplicate_passport_number')
      expect(error.fetch('field')).to eq('passport_number')
    end

    it 'rejects a registration number already used in the same campaign, but not in another one' do
      actor = create(:user, role: 'executive')
      campaign = create(:campaign, country: Country.order(:id).first)
      create(:candidate_assignment, candidate: create(:candidate), campaign:, registration_number: 500_001,
                                    current_workflow_stage: create(:workflow_stage, :registered))

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(cnic: '42101-7654321-2', campaign_id: campaign.public_id) },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-dup-ref' }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('duplicate_registration_number')
      expect(error.fetch('field')).to eq('registration_number')
    end

    it 'creates a candidate without a registration number, and refuses one that is not a whole number' do
      actor = create(:user, role: 'executive')
      headers = { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      post '/api/v1/admin/candidates', params: { candidate: create_candidate_params(registration_number: 'DES-1') },
                                       headers: headers.merge('Idempotency-Key' => 'candidate-create-bad-file')
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('registration_number')

      post '/api/v1/admin/candidates', params: { candidate: create_candidate_params(registration_number: '') },
                                       headers: headers.merge('Idempotency-Key' => 'candidate-create-no-file')
      expect(response).to have_http_status(:created)
      expect(response.parsed_body.dig('data', 'assignment', 'registration_number')).to be_nil
    end

    it 'maps an unknown project code to the correct field' do
      actor = create(:user, role: 'executive')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(project_code: 'not_a_real_project') },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-unknown-project' }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('field')).to eq('project_code')
    end

    it 'requires the full name' do
      actor = create(:user, role: 'executive')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(full_name: '') },
           headers: { 'Authorization' => "Bearer #{access_token_for(actor)}",
                      'Idempotency-Key' => 'candidate-create-missing-name' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('full_name')
    end

    it 'localizes the duplicate CNIC message to Urdu' do
      actor = create(:user, role: 'executive')
      create(:candidate, cnic: '42101-1234567-1')

      post '/api/v1/admin/candidates',
           params: { candidate: create_candidate_params(registration_number: '500003') },
           headers: {
             'Authorization' => "Bearer #{access_token_for(actor)}",
             'Idempotency-Key' => 'candidate-create-dup-cnic-ur',
             'X-Locale' => 'ur'
           }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'message')).to include('شناختی کارڈ')
    end
  end

  describe 'GET /api/v1/admin/candidates/:id' do
    it 'returns the full unmasked candidate detail with private no-store headers' do
      actor = create(:user, role: 'business_unit_admin')
      candidate = create(:candidate, passport_number: 'AB123456', email: 'candidate@example.com')
      assignment = create(:candidate_assignment, candidate:,
                                                 current_workflow_stage: create(:workflow_stage, :registered))

      get "/api/v1/admin/candidates/#{candidate.public_id}",
          headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to eq('private, no-store')
      expect(response.headers['ETag']).to be_present
      data = response.parsed_body.fetch('data')
      expect(data.fetch('cnic')).to eq(candidate.cnic)
      expect(data.fetch('passport_number')).to eq('AB123456')
      expect(data.fetch('email')).to eq('candidate@example.com')
      expect(data.dig('assignment', 'registration_number')).to eq(assignment.registration_number)
    end

    it 'is not found, not forbidden, for a role lacking view/manage_candidates (excluded by policy scope first)' do
      actor = create_staff_without('view_candidates')
      candidate = create(:candidate)

      get "/api/v1/admin/candidates/#{candidate.public_id}",
          headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:not_found)
    end

    it 'returns not found for an unknown candidate id' do
      actor = create(:user, role: 'business_unit_admin')

      get "/api/v1/admin/candidates/#{SecureRandom.uuid}",
          headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:not_found)
    end

    it 'rejects a candidate session token -- this endpoint is staff-only' do
      candidate = create(:candidate)

      get "/api/v1/admin/candidates/#{candidate.public_id}",
          headers: { 'Authorization' => "Bearer #{candidate_token_for(candidate)}" }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH /api/v1/admin/candidates/:id' do
    it "lets a developer correct a candidate's CNIC, audited by field name only" do
      candidate = create(:candidate, cnic: '42101-1111111-1')
      create(:candidate_assignment, candidate:)

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { cnic: '4210122222221' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(create(:user, role: 'developer'))}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'cnic')).to eq('42101-2222222-1')
      expect(candidate.reload.cnic).to eq('42101-2222222-1')
      expect(Candidate.active.find_by(cnic: '42101-2222222-1')).to eq(candidate)
      expect(AuditEvent.last.metadata.fetch('changed_fields')).to eq(['cnic'])
      expect(AuditEvent.last.metadata.to_json).not_to include('2222222')
    end

    it 'refuses a CNIC change from staff without edit_candidate_cnic' do
      candidate = create(:candidate, cnic: '42101-1111111-2')
      create(:candidate_assignment, candidate:)

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { cnic: '42101-3333333-2', full_name: 'Changed Name' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(create_staff_without('edit_candidate_cnic',
                                                                                          'admin'))}" }

      expect(response).to have_http_status(:forbidden)
      expect(candidate.reload).to have_attributes(cnic: '42101-1111111-2', full_name: candidate.full_name)
    end

    it "refuses a malformed CNIC, another candidate's CNIC and the store review CNIC" do
      candidate = create(:candidate, cnic: '42101-1111111-3')
      create(:candidate_assignment, candidate:)
      create(:candidate, cnic: '42101-4444444-3')
      headers = { 'Authorization' => "Bearer #{access_token_for(create(:user, role: 'developer'))}" }
      path = "/api/v1/admin/candidates/#{candidate.public_id}"

      patch path, params: { candidate: { cnic: '42101-12' } }, headers: headers
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('cnic')

      patch path, params: { candidate: { cnic: '42101-4444444-3' } }, headers: headers
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('duplicate_cnic')

      allow(StoreReview::Account).to receive(:cnic?).and_return(true)
      patch path, params: { candidate: { cnic: '42101-5555555-3' } }, headers: headers
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'message'))
        .to eq("The store review account's CNIC cannot be changed or reused.")
      expect(candidate.reload.cnic).to eq('42101-1111111-3')
    end

    it 'updates a complete next-of-kin contact set' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:)

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: {
              next_of_kin_name: 'Ayesha Ali',
              next_of_kin_relationship: 'Sister',
              next_of_kin_mobile_number: '+92 300 123 4567',
              next_of_kin_cnic: '4210112345671'
            } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'next_of_kin_cnic')).to eq('42101-1234567-1')
      expect(AuditEvent.last.metadata.fetch('changed_fields')).to include('next_of_kin_name')
    end

    it 'sets, changes and clears the registration number at any stage, unique across the organisation' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, campaign: create(:campaign), registration_number: nil,
                                    current_workflow_stage: WorkflowStage.find_by!(code: 'registered'))
      create(:candidate_assignment, campaign: create(:campaign), registration_number: 800_002)
      headers = { 'Authorization' => "Bearer #{access_token_for(actor)}" }
      path = "/api/v1/admin/candidates/#{candidate.public_id}"

      patch path, params: { candidate: { registration_number: '800001' } }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'assignment', 'registration_number')).to eq(800_001)

      patch path, params: { candidate: { registration_number: '800002' } }, headers: headers
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('duplicate_registration_number')

      patch path, params: { candidate: { registration_number: 'abc' } }, headers: headers
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('registration_number')

      patch path, params: { candidate: { registration_number: '' } }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'assignment', 'registration_number')).to be_nil
    end

    it 'creates the waiting fee voucher once staff add the registration number at Fee Pending' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      fee_pending = WorkflowStage.find_by!(code: 'fee_pending')
      assignment = create(:candidate_assignment, candidate:, registration_number: nil,
                                                 current_workflow_stage: fee_pending)
      entry = create(:candidate_stage_history, candidate_assignment: assignment, to_workflow_stage: fee_pending)
      headers = { 'Authorization' => "Bearer #{access_token_for(actor)}" }
      path = "/api/v1/admin/candidates/#{candidate.public_id}"

      expect { patch path, params: { candidate: { registration_number: '800003' } }, headers: headers }
        .to have_enqueued_job(Payments::IssueFeeVoucherJob)
        .with(candidate_assignment_id: assignment.id, history_entry_id: entry.id)

      expect { patch path, params: { candidate: { registration_number: '800004' } }, headers: headers }
        .not_to have_enqueued_job(Payments::IssueFeeVoucherJob)
    end

    it "adds, corrects and clears the candidate's email" do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate, email: 'old@example.com')
      create(:candidate_assignment, candidate:)
      headers = { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      patch "/api/v1/admin/candidates/#{candidate.public_id}", params: { candidate: { email: ' New@Example.com ' } },
                                                               headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'email')).to eq('new@example.com')
      expect(AuditEvent.last.metadata.fetch('changed_fields')).to eq(['email'])

      patch "/api/v1/admin/candidates/#{candidate.public_id}", params: { candidate: { email: '' } }, headers: headers

      expect(candidate.reload.email).to be_nil
    end

    it 'refuses a malformed email on the email field' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:)

      headers = { 'Authorization' => "Bearer #{access_token_for(actor)}" }
      patch "/api/v1/admin/candidates/#{candidate.public_id}", params: { candidate: { email: 'bad@' } },
                                                               headers: headers

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.slice('code', 'field')).to eq('code' => 'invalid_email', 'field' => 'email')
      expect(candidate.reload.email).to be_nil
    end

    it "updates the candidate's own profile fields" do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'Updated Name', mobile_number: '+923001112222' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      data = response.parsed_body.fetch('data')
      expect(data.fetch('full_name')).to eq('Updated Name')
      expect(data.fetch('mobile_number')).to eq('+923001112222')
      expect(AuditEvent.where(action_code: 'candidate_updated').count).to eq(1)
    end

    it 'records each changed field with its old and new value, masking identity numbers' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate, full_name: 'Old Name', passport_number: 'AB1234567')
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))
      old_mobile = candidate.mobile_number

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'New Name', mobile_number: '+923001112222',
                                   passport_number: 'CD7654321' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      event = AuditEvent.find_by!(action_code: 'candidate_updated')
      expect(event.actor).to eq(actor)
      expect(event.metadata.fetch('changes')).to eq(
        'full_name' => ['Old Name', 'New Name'],
        'mobile_number' => [old_mobile, '+923001112222'],
        'passport_number' => %w[*****4567 *****4321]
      )
    end

    it 'clears the passport number when sent blank' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate, passport_number: 'AB123456')
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { passport_number: '' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'passport_number')).to be_nil
    end

    it 'rejects blanking the required full_name' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: '' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('full_name')
    end

    it 'rejects an invalid mobile number' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { mobile_number: 'not-a-number' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('mobile_number')
    end

    it 'rejects an unsupported preferred_locale' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { preferred_locale: 'fr' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('preferred_locale')
    end

    it 'maps an unknown country/project/craft code to the correct field while still at documents_pending' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: workflow_stage('documents_pending'))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { country_code: 'not_a_real_country' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('country_code')
    end

    it 'rejects a malformed expected_updated_at as a validation error, not a stale conflict' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'New Name', expected_updated_at: 'not-a-timestamp' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('expected_updated_at')
    end

    it 'rejects a duplicate passport number on update' do
      actor = create(:user, role: 'executive')
      create(:candidate, passport_number: 'CD999999')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { passport_number: 'cd999999' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('duplicate_passport_number')
    end

    it 'rejects a duplicate mobile number on update' do
      actor = create(:user, role: 'executive')
      create(:candidate, mobile_number: '+923007776666')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { mobile_number: '+923007776666' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('duplicate_mobile_number')
      expect(error.fetch('field')).to eq('mobile_number')
    end

    it 'allows editing project/country/craft while the assignment has not moved past documents_pending' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: workflow_stage('documents_pending'))
      new_project = create(:project)

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { project_code: new_project.code } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'assignment', 'project', 'code')).to eq(new_project.code)
      expect(response.parsed_body.dig('data', 'assignment', 'fields_editable')).to be(true)
    end

    it 'locks project/country/craft once a document has been uploaded' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: workflow_stage('documents_uploaded'))
      new_craft = create(:craft)

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { craft_code: new_craft.code } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:unprocessable_content)
      error = response.parsed_body.dig('errors', 0)
      expect(error.fetch('code')).to eq('candidate_assignment_field_locked')
      expect(error.fetch('field')).to eq('craft_code')
    end

    it 'exposes fields_editable: false on GET once a document is uploaded, so the frontend need not infer the lock' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: workflow_stage('documents_uploaded'))

      get "/api/v1/admin/candidates/#{candidate.public_id}",
          headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'assignment', 'fields_editable')).to be(false)
    end

    it 'rejects a stale update when expected_updated_at does not match the current state' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'Stale Attempt', expected_updated_at: 1.hour.ago.utc.iso8601 } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('stale_candidate')
    end

    it 'accepts a matching expected_updated_at' do
      actor = create(:user, role: 'executive')
      candidate = create(:candidate)
      assignment = create(:candidate_assignment, candidate:,
                                                 current_workflow_stage: create(:workflow_stage, :registered))
      expected = [candidate.updated_at, assignment.updated_at].max.utc.iso8601

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'Fresh Update', expected_updated_at: expected } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'full_name')).to eq('Fresh Update')
    end

    it 'is forbidden for a staff member without manage_candidates' do
      actor = create_staff_without('manage_candidates', 'mps')
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, current_workflow_stage: create(:workflow_stage, :registered))

      patch "/api/v1/admin/candidates/#{candidate.public_id}",
            params: { candidate: { full_name: 'Blocked Update' } },
            headers: { 'Authorization' => "Bearer #{access_token_for(actor)}" }

      expect(response).to have_http_status(:forbidden)
    end
  end
end
