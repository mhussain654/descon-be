# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Candidate Application Progress', type: :request do
  before do
    ensure_canonical_workflow_stages!
  end

  def existing_or_create_document_type(code)
    DocumentType.find_or_create_by!(code:) do |document_type|
      document_type.name_en = code.humanize
      document_type.name_ur = code.humanize
      document_type.active = true
      document_type.requires_number = false
      document_type.requires_expiry = false
    end
  end

  def candidate_access_token_for(candidate)
    candidate_session = create(:candidate_session, candidate:)
    CandidateAuthentication::TokenIssuer.call(candidate:, candidate_session:)
  end

  def candidate_auth_headers(candidate, extra_headers = {})
    { 'Authorization' => "Bearer #{candidate_access_token_for(candidate)}" }.merge(extra_headers)
  end

  def create_requirement(assignment:, code:, required: true)
    document_type = existing_or_create_document_type(code)
    create(
      :document_requirement,
      document_type:,
      country: assignment.country,
      project: assignment.project,
      craft: assignment.craft,
      required:
    )
    document_type
  end

  def pcc_code
    CandidateDocument::PCC_REQUIREMENT_CODE
  end

  def resolved_required_requirements(candidate:, assignment:)
    Candidates::Documents::RequirementResolver.call(candidate:, assignment:).select(&:required)
  end

  def create_required_documents(candidate:, assignment:, default_status: 'uploaded')
    resolved_required_requirements(candidate:, assignment:).each do |requirement|
      create(
        :candidate_document,
        candidate_assignment: assignment,
        document_type: requirement.document_type,
        status_code: default_status,
        **pcc_attributes_for(requirement.document_type)
      )
    end
  end

  # The globally-required `police_character` document type (see
  # db/seeds.rb) additionally requires `issued_on` regardless of status --
  # every helper here that creates one document per resolved requirement
  # must supply it for that one type.
  def pcc_attributes_for(document_type)
    return {} unless document_type.code == pcc_code

    { issued_on: Time.zone.today }
  end

  describe 'GET /api/v1/candidate/application_progress' do
    it 'returns no_assignment progress for a candidate without a current assignment' do
      candidate = create(:candidate)

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to eq('private, no-store')
      expect(response.headers['ETag']).to be_present
      expect(response.parsed_body.dig('data', 'documents', 'submission_state')).to eq('no_assignment')
      expect(response.parsed_body.dig('data', 'documents', 'required_total')).to eq(0)
      # No assignment means no mobilization process yet, so no stages to list.
      expect(response.parsed_body.dig('data', 'workflow', 'timeline')).to eq([])
      expect(response.parsed_body.dig('data', 'workflow', 'mobilization_process')).to be_nil
      expect(response.parsed_body.dig('data', 'workflow', 'progress_percentage')).to eq(0)
      expect(response.parsed_body.dig('data', 'payment', 'blocking_reasons')).to eq(['no_current_assignment'])
    end

    it "names the candidate's mobilization process, so the app shows their country's steps" do
      candidate = create(:candidate)
      create(:candidate_assignment, candidate:, country: process_country(:qatar))

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)

      expect(response.parsed_body.dig('data', 'workflow', 'mobilization_process'))
        .to include('code' => 'qatar_mobilization', 'country_code' => 'qatar')
    end

    it 'reports the latest medical and visa outcomes, so the journey can show a step as rejected' do
      candidate = create(:candidate)
      assignment = create(:candidate_assignment, candidate:)

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)
      expect(response.parsed_body.dig('data', 'workflow', 'outcomes'))
        .to eq('medical' => nil, 'visa' => nil, 'boarding_pass' => nil)

      create(:candidate_medical_result, candidate_assignment: assignment, outcome_code: 'unfit')
      create(:candidate_medical_result, candidate_assignment: assignment, outcome_code: 'fit')
      create(:candidate_visa_decision, :rejected, candidate_assignment: assignment)

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)
      expect(response.parsed_body.dig('data', 'workflow', 'outcomes'))
        .to eq('medical' => 'fit', 'visa' => 'rejected', 'boarding_pass' => nil)
    end

    it 'reports the latest QVC booking with where and when to go' do
      candidate = create(:candidate)
      assignment = create(:candidate_assignment, candidate:)

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)
      expect(response.parsed_body.dig('data', 'workflow', 'qvc_appointment')).to be_nil

      create(:candidate_qvc_attempt, candidate_assignment: assignment, scheduled_by: assignment.created_by,
                                     attempt_number: 1, appointment_date: Date.new(2026, 12, 3),
                                     appointment_time: '08:30', center_name: 'QVC Islamabad',
                                     center_address: 'Blue Area')

      get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)
      expect(response.parsed_body.dig('data', 'workflow', 'qvc_appointment')).to include(
        'appointment_date' => '2026-12-03', 'appointment_time' => '08:30', 'center_name' => 'QVC Islamabad',
        'center_address' => 'Blue Area', 'status' => 'scheduled'
      )
    end

    it 'returns blocking requirements and localized names for the authenticated candidate only' do
      candidate = create(:candidate, preferred_locale: 'ur')
      assignment = create(:candidate_assignment, candidate:)
      create(:candidate_bank_detail, candidate_assignment: assignment)
      other_candidate = create(:candidate)
      other_assignment = create(:candidate_assignment, candidate: other_candidate)
      create_requirement(assignment:, code: 'passport')
      create_requirement(assignment: other_assignment, code: 'cv')
      create_required_documents(candidate:, assignment:)

      get '/api/v1/candidate/application_progress',
          params: { candidate_id: other_candidate.public_id },
          headers: candidate_auth_headers(candidate, 'X-Locale' => 'ur')

      expect(response).to have_http_status(:ok)
      documents = response.parsed_body.dig('data', 'documents')
      expect(documents.fetch('uploaded')).to be >= 1
      expect(response.parsed_body.dig('data', 'documents', 'submission_state')).to eq('ready')
      expect(response.parsed_body.dig('data', 'current_workflow_stage', 'name')).to be_present
      expect(response.parsed_body.dig('data', 'workflow', 'timeline', 0, 'code')).to eq('registered')
      expect(response.parsed_body.dig('data', 'workflow', 'timeline', 0, 'status')).to eq('current')
      expect(response.parsed_body.dig('data', 'payment', 'blocking_reasons')).to eq(['payment_stage_not_reached'])
      expect(response.headers['Content-Language']).to eq('ur')
    end

    it 'reports stage 4 progress using completed exit timestamps and current-stage entry timestamps' do
      travel_to(Time.zone.parse('2026-08-29T12:00:00Z')) do
        candidate = create(:candidate)
        assignment = create(
          :candidate_assignment,
          candidate:,
          current_workflow_stage: WorkflowStage.find_by!(code: 'under_verification'),
          created_at: Time.zone.parse('2026-08-29T08:00:00Z'),
          updated_at: Time.zone.parse('2026-08-29T11:00:00Z')
        )

        create(
          :candidate_stage_history,
          candidate_assignment: assignment,
          from_workflow_stage: WorkflowStage.find_by!(code: 'registered'),
          to_workflow_stage: WorkflowStage.find_by!(code: 'documents_pending'),
          occurred_at: Time.zone.parse('2026-08-29T09:00:00Z')
        )
        create(
          :candidate_stage_history,
          candidate_assignment: assignment,
          from_workflow_stage: WorkflowStage.find_by!(code: 'documents_pending'),
          to_workflow_stage: WorkflowStage.find_by!(code: 'documents_uploaded'),
          occurred_at: Time.zone.parse('2026-08-29T10:00:00Z')
        )
        create(
          :candidate_stage_history,
          candidate_assignment: assignment,
          from_workflow_stage: WorkflowStage.find_by!(code: 'documents_uploaded'),
          to_workflow_stage: WorkflowStage.find_by!(code: 'under_verification'),
          occurred_at: Time.zone.parse('2026-08-29T11:00:00Z')
        )

        get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.dig('data', 'workflow', 'completed_count')).to eq(3)
        expect(response.parsed_body.dig('data', 'workflow', 'total_count')).to eq(18)
        expect(response.parsed_body.dig('data', 'workflow', 'progress_percentage')).to eq(16)
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 0, 'completed_at'))
          .to eq('2026-08-29T09:00:00Z')
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 1, 'completed_at'))
          .to eq('2026-08-29T10:00:00Z')
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 2, 'completed_at'))
          .to eq('2026-08-29T11:00:00Z')
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 3, 'status')).to eq('current')
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 3, 'started_at')).to eq('2026-08-29T11:00:00Z')
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 3, 'completed_at')).to be_nil
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 4, 'started_at')).to be_nil
        expect(response.parsed_body.dig('data', 'workflow', 'timeline', 4, 'completed_at')).to be_nil
      end
    end

    it 'treats an expired required PCC as a blocking requirement with stable expired reason' do
      travel_to(Time.zone.local(2026, 8, 28, 12, 0, 0)) do
        candidate = create(:candidate)
        assignment = create(:candidate_assignment, candidate:)
        pcc = create_requirement(assignment:, code: pcc_code)
        create(
          :candidate_document,
          candidate_assignment: assignment,
          document_type: pcc,
          status_code: 'verified',
          verified_by: create(:user),
          verified_at: Time.current,
          issued_on: Date.new(2026, 1, 1)
        )

        get '/api/v1/candidate/application_progress', headers: candidate_auth_headers(candidate)

        expect(response).to have_http_status(:ok)
        blocking_requirements = response.parsed_body.dig('data', 'documents', 'blocking_requirements')
        blocking_requirement = blocking_requirements.find { |item| item['requirement_code'] == pcc_code }

        expect(response.parsed_body.dig('data', 'documents', 'can_submit')).to be(false)
        expect(blocking_requirement).to be_present
        expect(blocking_requirement.fetch('reason')).to eq('expired')
        expect(response.parsed_body.dig('data', 'documents', 'verified')).to eq(1)
      end
    end

    it 'rejects inactive candidates and staff tokens' do
      candidate = create(:candidate, active: false)

      get '/api/v1/candidate/application_progress',
          headers: { 'Authorization' => "Bearer #{candidate_access_token_for(candidate)}" }
      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('inactive_account')

      ensure_staff_authorization_reference_data!
      user = create(:user, role: 'super_user', password: 'Password123!')
      post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }

      get '/api/v1/candidate/application_progress',
          headers: { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
