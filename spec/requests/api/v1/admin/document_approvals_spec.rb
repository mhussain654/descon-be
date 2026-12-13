# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Document Approvals', type: :request do
  include ActiveJob::TestHelper

  before do
    ensure_staff_authorization_reference_data!
    enable_document_approval!
  end

  let(:executive) { create(:user, role: Role::EXECUTIVE) }
  let(:approver) { create(:user, role: Role::BUSINESS_UNIT_ADMIN) }

  def headers_for(user, key: nil)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{body.dig('data', 'access_token')}", 'Idempotency-Key' => key }.compact
  end

  def body = response.parsed_body

  def decide(user, document, action, **params)
    post "/api/v1/admin/candidate_documents/#{document.public_id}/#{action}",
         params:, headers: headers_for(user, key: SecureRandom.uuid)
  end

  describe 'POST /api/v1/admin/candidate_documents/:id/checks' do
    let(:candidate) { candidate_with_documents(checked: false) }
    let(:document) { current_documents(candidate).first }

    it 'lets an Executive mark a document ready: still under review, audited, nothing sent' do
      expect { decide(executive, document, 'checks') }.not_to change(CandidateNotification, :count)

      expect(response).to have_http_status(:created)
      expect(body.dig('data', 'document')).to include('status' => 'pending_review',
                                                      'checked_by' => include('id' => executive.public_id))
      expect(body.dig('data', 'submission', 'review')).to include('checked' => 1, 'pending_review' => 3)
      expect(document.reload).to have_attributes(status_code: 'under_verification', checked_by: executive)
      expect(AuditEvent.where(action_code: 'candidate_document_checked', entity_id: document.id)).to exist
      expect(candidate.reload.status_code).to eq('under_verification')
    end

    it 'keeps the dates entered, and they survive the approval' do
      decide(executive, document, 'checks', issued_on: '2024-01-02', expires_on: '2034-01-01')
      decide(approver, document, 'verifications')

      expect(document.reload).to have_attributes(status_code: 'verified', issued_on: Date.new(2024, 1, 2),
                                                 expires_on: Date.new(2034, 1, 1), checked_by: executive,
                                                 verified_by: approver)
    end

    it 'takes back an automatic rejection staff disagree with' do
      document.update!(status_code: 'rejected', rejected_automatically: true, verified_at: Time.current,
                       rejection_reason: 'Not an ID card.')

      decide(executive, document, 'checks')

      expect(document.reload).to have_attributes(status_code: 'under_verification', rejected_automatically: false,
                                                 rejection_reason: nil, checked_by: executive)
    end

    it 'refuses a document already marked ready, already decided, or with the step switched off' do
      decide(executive, document, 'checks')
      decide(executive, document, 'checks')
      expect(body.dig('errors', 0, 'code')).to eq('document_already_checked')

      decide(approver, document, 'verifications')
      decide(executive, document, 'checks')
      expect(body.dig('errors', 0, 'code')).to eq('document_already_reviewed')

      AppFeatureSetting.current.update!(document_approval_enabled: false)
      decide(executive, current_documents(candidate).last, 'checks')
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'the final decision' do
    let(:document) { current_documents(candidate_with_documents(checked: false)).first }

    it 'is the approver’s, even on a document nobody marked ready; an Executive can still reject' do
      decide(executive, document, 'verifications')
      expect(response).to have_http_status(:forbidden)

      decide(executive, document, 'rejections', rejection: { reason: 'The photo is too dark to read.' })
      expect(response).to have_http_status(:created)

      other = current_documents(Candidate.last).last
      decide(approver, other, 'verifications')
      expect(response).to have_http_status(:created)
    end

    it 'stays with anyone who manages documents while the switch is off' do
      AppFeatureSetting.current.update!(document_approval_enabled: false)

      decide(executive, document, 'verifications')

      expect(response).to have_http_status(:created)
    end

    it 'lets an approver review bank details without managing payments, only while the switch is on' do
      candidate = candidate_with_documents
      path = "/api/v1/admin/candidates/#{candidate.public_id}/bank_details/verification"

      post path, headers: headers_for(executive, key: 'bank-1')
      expect(response).to have_http_status(:forbidden)

      AppFeatureSetting.current.update!(document_approval_enabled: false)
      post path, headers: headers_for(approver, key: 'bank-2')
      expect(response).to have_http_status(:forbidden)

      enable_document_approval!
      post path, headers: headers_for(approver, key: 'bank-3')
      expect(response).to have_http_status(:created)
    end

    it 'lets an Executive see the bank details and mark them ready, only while the switch is on' do
      candidate = candidate_with_documents
      bank_detail = candidate.current_assignment.current_bank_detail
      bank_detail.update!(checked_at: nil, checked_by: nil)
      path = "/api/v1/admin/candidates/#{candidate.public_id}/bank_details"

      AppFeatureSetting.current.update!(document_approval_enabled: false)
      post "#{path}/check", headers: headers_for(executive, key: 'bank-check-1')
      expect(response).to have_http_status(:forbidden)

      enable_document_approval!
      post "#{path}/check", headers: headers_for(executive, key: 'bank-check-2')
      expect(response).to have_http_status(:created)
      expect(body['data']).to include('status' => 'submitted', 'checked_at' => be_present,
                                      'checked_by' => include('id' => executive.public_id))

      post "#{path}/check", headers: headers_for(executive, key: 'bank-check-3')
      expect(body.dig('errors', 0, 'code')).to eq('document_already_checked')

      get path, headers: headers_for(executive)
      expect(body.dig('data', 'account_number')).to eq(bank_detail.account_number)
      expect(AuditEvent.where(action_code: 'candidate_bank_detail_viewed_unmasked', actor: executive)).to exist
    end
  end

  describe 'GET /api/v1/admin/document_approvals/candidates' do
    it 'lists ready candidates for an approver, in their working campaign' do
      candidate = candidate_with_documents(full_name: 'Ahmed Ali')
      candidate_with_documents(checked: false)

      get '/api/v1/admin/document_approvals/candidates', headers: headers_for(approver)

      expect(response).to have_http_status(:ok)
      expect(body.dig('meta', 'pagination', 'total_count')).to eq(1)
      expect(body['data'].first).to include(
        'id' => candidate.public_id, 'checked_count' => 2, 'waiting_count' => 2, 'bank_detail_status' => 'submitted',
        'checked_by' => [include('name' => 'Umair Shouqat')], 'country' => include('code' => 'qatar')
      )

      approver.update!(selected_campaign: create(:campaign))
      get '/api/v1/admin/document_approvals/candidates', headers: headers_for(approver)
      expect(body['data']).to eq([])
    end

    it 'shows only the countries an approver covers while access scoping is on' do
      candidate_with_documents(country: :qatar)
      candidate_with_documents(country: :saudi_arabia, full_name: 'Saudi')
      AppFeatureSetting.current.update!(access_scoping_enabled: true)
      UserCountryScope.create!(user: approver, country: process_country(:saudi_arabia),
                               granted_by: create(:user, role: 'developer'))

      get '/api/v1/admin/document_approvals/candidates', headers: headers_for(approver)

      expect(body['data'].pluck('full_name')).to eq(['Saudi'])
    end

    it 'refuses an Executive, an oversized page, and everyone while the switch is off' do
      get '/api/v1/admin/document_approvals/candidates', headers: headers_for(executive)
      expect(response).to have_http_status(:forbidden)

      get '/api/v1/admin/document_approvals/candidates', params: { page: { size: 101 } }, headers: headers_for(approver)
      expect(response).to have_http_status(:bad_request)

      AppFeatureSetting.current.update!(document_approval_enabled: false)
      get '/api/v1/admin/document_approvals/candidates', headers: headers_for(approver)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'approving all candidates' do
    # Bulk document approval starts with Super Users; these examples hand it to Business Unit Admins.
    before { grant_permission!('business_unit_admin', 'bulk_approve_candidate_documents') }

    let(:appointment) do
      { medical_center_name: 'Qatar Visa Centre', medical_center_address: 'Blue Area, Islamabad',
        medical_appointment_date: '2026-12-20', medical_appointment_time: '09:30' }
    end

    it 'previews, then approves exactly the candidates shown and reports each result' do
      first = candidate_with_documents(full_name: 'Ahmed')
      headers = headers_for(approver, key: 'approve-all')
      post '/api/v1/admin/document_approvals/preview', headers:, params: { document_approval: { search: 'ahmed' } }
      ids = body.dig('data', 'candidate_ids')
      expect(ids).to eq([first.public_id])
      later = candidate_with_documents(full_name: 'Ahmed Later')

      perform_enqueued_jobs do
        post '/api/v1/admin/document_approvals', headers:, params: {
          document_approval: { candidate_ids: ids, evidence: appointment.except(:medical_appointment_time) }
        }
      end
      expect(response).to have_http_status(:accepted)

      get "/api/v1/admin/document_approvals/#{body.dig('data', 'id')}", headers: headers_for(approver)
      expect(body['data']).to include('status' => 'completed', 'approved_count' => 1, 'skipped_count' => 0)
      expect(body.dig('data', 'items', 0)).to include('status' => 'approved',
                                                      'stage' => include('code' => 'medical_appointment'))
      expect(later.reload.status_code).to eq('under_verification')
      expect(AuditEvent.where(action_code: 'document_approval_batch_requested')).to exist
    end

    it 'refuses bad details, nobody ready, an Executive, and an approver who cannot move candidates' do
      candidate = candidate_with_documents
      post_batch = lambda do |user, ids, evidence = {}|
        post '/api/v1/admin/document_approvals', params: { document_approval: { candidate_ids: ids, evidence: } },
                                                 headers: headers_for(user, key: SecureRandom.uuid)
      end

      post_batch.call(approver, [candidate.public_id], appointment.merge(medical_appointment_date: 'soon'))
      expect(response).to have_http_status(:unprocessable_content)
      post_batch.call(approver, [candidate.public_id], appointment.except(:medical_center_address))
      expect(body.dig('errors', 0)).to include('code' => 'validation_failed',
                                               'field' => 'document_approval.evidence.medical_center_address')
      post_batch.call(approver, [SecureRandom.uuid])
      expect(body.dig('errors', 0, 'field')).to eq('document_approval.candidate_ids')
      post_batch.call(executive, [candidate.public_id])
      expect(response).to have_http_status(:forbidden)
      revoke_permission!('business_unit_admin', 'manage_workflow')
      post_batch.call(approver, [candidate.public_id])
      expect(response).to have_http_status(:forbidden)
      expect(DocumentApprovalBatch.count).to eq(0)
    end

    it 'starts with Super Users only: a Business Unit Admin needs Bulk document approval handed on' do
      candidate = candidate_with_documents
      revoke_permission!('business_unit_admin', 'bulk_approve_candidate_documents')
      preview = lambda do |user|
        post '/api/v1/admin/document_approvals/preview', params: { document_approval: {} },
                                                         headers: headers_for(user, key: SecureRandom.uuid)
        response.status
      end

      expect(preview.call(approver)).to eq(403)
      expect(preview.call(create(:user, role: Role::SUPER_USER))).to eq(200)
      expect(body.dig('data', 'candidate_ids')).to eq([candidate.public_id])
    end

    it "does not show another approver's batch" do
      batch = DocumentApprovalBatch.create!(created_by: create(:user, role: 'super_user'), candidate_count: 1,
                                            request_id: 'x')

      get "/api/v1/admin/document_approvals/#{batch.public_id}", headers: headers_for(approver)

      expect(response).to have_http_status(:not_found)
    end
  end

  it 'lists submissions with documents still to check, counts them, and hides others outside the scope' do
    waiting = candidate_with_documents(checked: false)
    candidate_with_documents
    bank_waiting = candidate_with_documents
    bank_waiting.current_assignment.current_bank_detail.update!(checked_at: nil, checked_by: nil)

    get '/api/v1/admin/document_submissions', params: { filter: { status: 'awaiting_check' } },
                                              headers: headers_for(executive)

    expect(body['data'].map { |row| row.dig('candidate', 'id') })
      .to contain_exactly(waiting.public_id, bank_waiting.public_id)
    expect(body.dig('meta', 'summary', 'awaiting_check')).to eq(2)

    submission = waiting.current_assignment.candidate_document_submissions.first
    AppFeatureSetting.current.update!(access_scoping_enabled: true)
    get "/api/v1/admin/document_submissions/#{submission.public_id}", headers: headers_for(executive)
    expect(response).to have_http_status(:not_found)
  end

  it 'tells the web app and the dashboard about the step only while it is on' do
    candidate_with_documents
    super_user = create(:user, role: 'super_user')
    codes = lambda do
      get '/api/v1/admin/dashboard', headers: headers_for(super_user)
      body.dig('data', 'requires_attention').to_h { |row| row.values_at('code', 'count') }
    end
    expect(codes.call).to include('documents_ready_for_approval' => 1)
    get '/api/v1/users/profile', headers: headers_for(executive)
    expect(body.dig('data', 'document_approval_enabled')).to be(true)

    AppFeatureSetting.current.update!(document_approval_enabled: false)
    expect(codes.call).not_to have_key('documents_ready_for_approval')
  end
end
