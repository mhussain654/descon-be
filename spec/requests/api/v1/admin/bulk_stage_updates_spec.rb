# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Bulk Stage Updates', type: :request do
  include ActiveJob::TestHelper

  before do
    ensure_staff_authorization_reference_data!
    MedicalAppointmentSetting.current.update!(center_name: 'Al-Shifa GAMCA Centre', appointment_time: '09:00')
  end

  let(:mover) { staff_with_bulk_stage_updates('write') }

  def token_for(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    response.parsed_body.dig('data', 'access_token')
  end

  def headers_for(user, key: nil)
    { 'Authorization' => "Bearer #{token_for(user)}", 'Idempotency-Key' => key }.compact
  end

  def body = response.parsed_body

  def medical_result_params(candidates, **evidence)
    { bulk_stage_update: {
      from_stage_code: 'medical_appointment', to_stage_code: 'medical_fit', candidate_ids: candidates.map(&:public_id),
      evidence: { medical_outcome_code: 'fit', medical_result_date: '2026-12-11' }.merge(evidence)
    } }
  end

  describe 'GET /api/v1/admin/bulk_stage_updates/candidates' do
    it "offers only the working campaign's country stages" do
      mover.update!(selected_campaign: create(:campaign, country: process_country(:qatar)))

      get '/api/v1/admin/bulk_stage_updates/candidates', headers: headers_for(mover)

      codes = body.dig('meta', 'from_stages').pluck('code')
      expect(codes).to include('medical_appointment', 'qvc_appointment_booked')
      expect(codes).not_to include('gamca_medical_pending', 'medical_pending', 'e_number_received')
    end

    it 'lists the stages to pick from, then the next stages, then a page with the form' do
      qatar_candidate_at('medical_appointment', candidate: { full_name: 'Zain Ali' })
      qatar_candidate_at('medical_appointment', candidate: { full_name: 'Ahmed Khan' })
      headers = headers_for(mover)

      get '/api/v1/admin/bulk_stage_updates/candidates', headers: headers
      expect(body.dig('meta', 'from_stages').pluck('code')).to include('medical_appointment', 'medical_pending')

      get '/api/v1/admin/bulk_stage_updates/candidates', params: { stage_code: 'medical_appointment' }, headers: headers
      expect(body.dig('meta', 'next_stages')).to contain_exactly(
        include('code' => 'medical_fit', 'name' => 'Medical Completed', 'action_type' => 'medical_outcome',
                'count' => 2)
      )
      expect(body['data']).to eq([])

      get '/api/v1/admin/bulk_stage_updates/candidates',
          params: { stage_code: 'medical_appointment', to_stage_code: 'medical_fit' }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(body['data'].pluck('full_name')).to eq(['Ahmed Khan', 'Zain Ali'])
      expect(body['data'].first).to include('movable' => true, 'hold_reason' => nil,
                                            'onboarding_fee' => include('own_fee' => false))
      expect(body.dig('meta', 'totals')).to eq('candidate_count' => 2, 'movable_count' => 2, 'held_count' => 0)
      expect(body.dig('meta', 'form', 'fields').first).to include('name' => 'medical_outcome_code',
                                                                  'values' => %w[fit unfit], 'default' => 'fit')
    end

    it 'lists a candidate whose flight has not left after the rest, as held' do
      _, waiting = qatar_candidate_at('flight_details_uploaded', candidate: { full_name: 'Aamir' })
      _, flown = qatar_candidate_at('flight_details_uploaded', candidate: { full_name: 'Zubair' })
      create(:candidate_flight_detail, candidate_assignment: waiting, flight_departure_at: 3.days.from_now)
      create(:candidate_flight_detail, candidate_assignment: flown, flight_departure_at: 3.days.ago)

      get '/api/v1/admin/bulk_stage_updates/candidates',
          params: { stage_code: 'flight_details_uploaded', to_stage_code: 'mobilized' }, headers: headers_for(mover)

      expect(body['data'].map { |row| row.values_at('full_name', 'hold_reason') })
        .to eq([['Zubair', nil], %w[Aamir flight_not_departed]])
      expect(body.dig('meta', 'totals', 'held_count')).to eq(1)
    end

    it 'refuses an unknown stage, a next stage not moved in bulk and an oversized page' do
      headers = headers_for(mover)

      get '/api/v1/admin/bulk_stage_updates/candidates', params: { stage_code: 'nowhere' }, headers: headers
      expect(response).to have_http_status(:bad_request)

      get '/api/v1/admin/bulk_stage_updates/candidates',
          params: { stage_code: 'qvc_completed_outcome_received', to_stage_code: 'visa_issued_or_rejected' },
          headers: headers
      expect(response).to have_http_status(:bad_request)

      get '/api/v1/admin/bulk_stage_updates/candidates',
          params: { stage_code: 'medical_appointment', to_stage_code: 'medical_fit', page: { size: 101 } },
          headers: headers
      expect(response).to have_http_status(:bad_request)
    end

    it 'is for staff who can run a batch only' do
      get '/api/v1/admin/bulk_stage_updates/candidates', headers: headers_for(staff_with_bulk_stage_updates('read'))
      expect(response).to have_http_status(:forbidden)

      get '/api/v1/admin/bulk_stage_updates/candidates', headers: headers_for(create(:user, role: Role::SUPER_USER))
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'POST /api/v1/admin/bulk_stage_updates/preview' do
    it 'counts who moves, says the verified ones move on to the fee and gives the voucher amounts' do
      OnboardingFeeSetting.current.update!(amount: 26_800, kuickpay_voucher_fee: 60)
      ahmed, ahmed_assignment = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Ahmed' })
      bilal, bilal_assignment = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Bilal' },
                                                                          onboarding_fee_amount: 20_000)
      unverified, = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Chen' },
                                                              onboarding_fee_amount: 15_000)
      [ahmed_assignment, bilal_assignment].each { |assignment| create_all_verified_required_documents(assignment:) }

      post '/api/v1/admin/bulk_stage_updates/preview', params: medical_result_params([ahmed, bilal, unverified]),
                                                       headers: headers_for(mover), as: :json

      expect(response).to have_http_status(:ok)
      expect(body['data']).to include('candidate_count' => 3, 'movable_count' => 3, 'skipped' => [],
                                      'stays_at_stage' => false,
                                      'then_moves_to' => [include('code' => 'fee_pending')])
      expect(body.dig('data', 'fee_voucher')).to eq(
        'candidate_count' => 2, 'not_ready_count' => 1,
        'fee_amount' => '26800.00', 'kuickpay_fee' => '60.00', 'voucher_amount' => '26860.00',
        'own_fee_candidates' => [{ 'id' => bilal.public_id, 'full_name' => 'Bilal', 'voucher_amount' => '20060.00' }]
      )
      expect(BulkStageUpdate.count).to eq(0)
    end

    it 'says nobody moves on to the fee while their documents are not verified' do
      candidate, = qatar_candidate_at('medical_appointment')

      post '/api/v1/admin/bulk_stage_updates/preview', params: medical_result_params([candidate]),
                                                       headers: headers_for(mover), as: :json

      expect(body['data']).to include('then_moves_to' => [],
                                      'fee_voucher' => include('candidate_count' => 0, 'not_ready_count' => 1))
    end

    it 'says unfit candidates stay, with no voucher' do
      candidate, = qatar_candidate_at('medical_appointment')

      post '/api/v1/admin/bulk_stage_updates/preview',
           params: medical_result_params([candidate], medical_outcome_code: 'unfit'), headers: headers_for(mover),
           as: :json

      expect(body['data']).to include('stays_at_stage' => true, 'then_moves_to' => [], 'fee_voucher' => nil)
    end

    it 'refuses a value the shared form does not take, a missing one and too many candidates' do
      candidate, = qatar_candidate_at('medical_appointment')
      headers = headers_for(mover)

      post '/api/v1/admin/bulk_stage_updates/preview',
           params: medical_result_params([candidate], medical_outcome_code: 'not_required'), headers:, as: :json
      expect(response).to have_http_status(:unprocessable_content)

      params = medical_result_params([candidate])
      params[:bulk_stage_update][:evidence].delete(:medical_result_date)
      post '/api/v1/admin/bulk_stage_updates/preview', params:, headers:, as: :json
      expect(body.dig('errors', 0, 'field')).to eq('bulk_stage_update.evidence.medical_result_date')

      params = medical_result_params([candidate])
      params[:bulk_stage_update][:candidate_ids] = Array.new(101) { SecureRandom.uuid }
      post '/api/v1/admin/bulk_stage_updates/preview', params:, headers:, as: :json
      expect(body.dig('errors', 0, 'field')).to eq('bulk_stage_update.candidate_ids')
    end
  end

  describe 'POST /api/v1/admin/bulk_stage_updates' do
    it 'moves every ticked candidate as a single move would, skipping one moved meanwhile' do
      first, first_assignment = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Ahmed' })
      second, = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Bilal' })
      left_out, = qatar_candidate_at('medical_appointment', candidate: { full_name: 'Chaudhry' })

      post '/api/v1/admin/bulk_stage_updates', params: medical_result_params([first, second]),
                                               headers: headers_for(mover, key: 'bulk-1'), as: :json

      expect(response).to have_http_status(:accepted)
      expect(body['data']).to include('status' => 'queued', 'candidate_count' => 2)
      CandidateWorkflows::MedicalResults::RecordService.call(
        actor: mover, candidate: second, outcome_code: 'fit', result_date: '2026-12-10',
        expected_current_stage_code: 'medical_appointment', request_id: 'by-hand'
      )

      perform_enqueued_jobs(only: Admin::BulkStageUpdates::RunJob)

      expect(first_assignment.reload.current_workflow_stage.code).to eq('medical_fit')
      expect(first_assignment.candidate_medical_results.sole).to have_attributes(outcome_code: 'fit',
                                                                                 recorded_by_id: mover.id)
      expect(left_out.reload.status_code).to eq('medical_appointment')
      expect(AuditEvent.where(action_code: 'bulk_stage_update_requested').count).to eq(1)

      get "/api/v1/admin/bulk_stage_updates/#{body.dig('data', 'id')}", headers: headers_for(mover)

      expect(body['data']).to include('status' => 'completed', 'moved_count' => 1, 'skipped_count' => 1)
      expect(body.dig('data', 'items').map { |item| item.values_at('status', 'skip_reason') })
        .to eq([['moved', nil], %w[skipped workflow_transition_stale]])
    end

    it 'needs an Idempotency-Key and refuses a next stage not moved in bulk' do
      candidate, = qatar_candidate_at('medical_appointment')

      post '/api/v1/admin/bulk_stage_updates', params: medical_result_params([candidate]),
                                               headers: headers_for(mover), as: :json
      expect(response).to have_http_status(:bad_request)

      params = medical_result_params([candidate])
      params[:bulk_stage_update][:to_stage_code] = 'visa_issued_or_rejected'
      post '/api/v1/admin/bulk_stage_updates', params:, headers: headers_for(mover, key: 'bulk-2'), as: :json
      expect(body.dig('errors', 0, 'field')).to eq('bulk_stage_update.to_stage_code')
    end

    it 'refuses when none of the ticked candidates is at the stage any more' do
      candidate, = qatar_candidate_at('medical_fit')

      post '/api/v1/admin/bulk_stage_updates', params: medical_result_params([candidate]),
                                               headers: headers_for(mover, key: 'bulk-3'), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(BulkStageUpdate.count).to eq(0)
    end

    it 'is refused to someone who may only look at the history' do
      candidate, = qatar_candidate_at('medical_appointment')

      post '/api/v1/admin/bulk_stage_updates', params: medical_result_params([candidate]),
                                               headers: headers_for(staff_with_bulk_stage_updates('read'),
                                                                    key: 'bulk-4'), as: :json

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /api/v1/admin/bulk_stage_updates' do
    it 'lists batches newest first for someone who may look at the history' do
      older = create_batch(created_at: 2.days.ago)
      newer = create_batch(created_at: 1.hour.ago)

      get '/api/v1/admin/bulk_stage_updates', headers: headers_for(staff_with_bulk_stage_updates('read'))

      expect(response).to have_http_status(:ok)
      expect(body['data'].pluck('id')).to eq([newer.public_id, older.public_id])
      expect(body.dig('data', 0,
                      'to_stage')).to eq('code' => 'medical_fit',
                                         'name' => 'Medical Completed')
      expect(body.dig('meta', 'pagination', 'total_count')).to eq(2)
    end

    it 'is refused without the module' do
      get '/api/v1/admin/bulk_stage_updates', headers: headers_for(create(:user, role: Role::SUPER_USER))

      expect(response).to have_http_status(:forbidden)
    end

    def create_batch(created_at:)
      BulkStageUpdate.create!(created_by: create(:user, role: Role::DEVELOPER), from_stage_code: 'medical_appointment',
                              to_stage_code: 'medical_fit', candidate_count: 1, request_id: SecureRandom.uuid,
                              created_at:)
    end
  end
end
