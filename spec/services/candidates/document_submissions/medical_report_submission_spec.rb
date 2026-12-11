# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Candidates::DocumentSubmissions::MedicalReportSubmission do
  include ActiveJob::TestHelper

  before do
    only_spec_document_requirements!
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  let(:reviewer) { create(:user, role: 'executive') }

  def gamca_type
    DocumentType.find_or_create_by!(code: 'gamca_medical_report') do |record|
      record.name_en = 'GAMCA / Wafid Medical Report'
      record.name_ur = 'GAMCA / وافد میڈیکل رپورٹ'
      record.active = true
    end
  end

  # A KSA candidate whose documents were approved long ago, now at the given stage.
  def ksa_candidate(stage_code: 'gamca_medical_pending')
    candidate = create(:candidate, status_code: 'verified')
    assignment = create(:candidate_assignment, candidate:, country: process_country(:saudi_arabia),
                                               current_workflow_stage: WorkflowStage.find_by!(code: stage_code))
    create_verified_bank_detail(assignment:)
    create(:document_requirement, document_type: gamca_type, country: assignment.country, project: assignment.project,
                                  craft: assignment.craft, required: false)
    [candidate, assignment]
  end

  def upload_report(candidate)
    Candidates::Documents::UploadService.call(
      candidate:, uploaded_files: [{ file: fixture_upload('test.pdf', 'application/pdf') }],
      requirement_code: 'gamca_medical_report', request_id: 'req-medical-report'
    )
  end

  def current_report(assignment)
    assignment.candidate_documents.current_version.find_by!(document_type: gamca_type)
  end

  def review_queue(statuses)
    Admin::DocumentReviewQueueStatusFilter.new(scope: CandidateDocumentSubmission.all, statuses:).call
  end

  context 'when the candidate is at GAMCA/Wafid Medical Pending' do
    it 'sends the uploaded report straight to staff review as its own submission' do
      candidate, assignment = ksa_candidate

      result = upload_report(candidate)

      report = current_report(assignment)
      submission = report.candidate_document_submission
      expect(result.status).to eq('pending_review')
      expect(report.status_code).to eq('under_verification')
      expect(submission.submission_items.sole).to have_attributes(requirement_code: 'gamca_medical_report',
                                                                  required: true)
      # In the queue's default view; "partially reviewed" because the bank details are already approved.
      expect(review_queue(Admin::DocumentReviewQueueParams::DEFAULT_STATUSES)).to contain_exactly(submission)
      expect(AuditEvent.where(action_code: 'candidate_documents_submitted', entity_id: submission.id)).to exist
      expect(CandidateSmsDelivery.where(message_code: 'documents_submitted', candidate:)).to exist
      expect(assignment.reload.current_workflow_stage.code).to eq('gamca_medical_pending')
    end

    it 'leaves the candidate at the medical stage when staff approve it, for staff to record the result' do
      candidate, assignment = ksa_candidate
      upload_report(candidate)

      Admin::DocumentReviews::DecisionService.call(actor: reviewer, decision: 'verified',
                                                   document: current_report(assignment), request_id: 'req-approve')

      expect(assignment.reload.current_workflow_stage.code).to eq('gamca_medical_pending')
      expect(assignment.candidate_medical_results).to be_empty
      expect(review_queue(%w[verified])).to contain_exactly(current_report(assignment).candidate_document_submission)
    end

    it 'lets the candidate upload a new report after staff reject one' do
      candidate, assignment = ksa_candidate
      upload_report(candidate)
      Admin::DocumentReviews::DecisionService.call(actor: reviewer, decision: 'rejected',
                                                   document: current_report(assignment),
                                                   rejection_reason: 'The report is not readable.',
                                                   request_id: 'req-reject')

      upload_report(candidate)

      expect(current_report(assignment).status_code).to eq('under_verification')
      expect(assignment.candidate_document_submissions.count).to eq(2)
    end

    it 'refuses another upload while the report is under review' do
      candidate, = ksa_candidate
      upload_report(candidate)

      expect { upload_report(candidate) }.to raise_error(ReplacementNotAllowedError)
    end
  end

  context 'when the candidate is at any other stage' do
    it 'keeps the usual upload-then-submit flow' do
      candidate, assignment = ksa_candidate(stage_code: 'verified')

      result = upload_report(candidate)

      expect(result.status).to eq('uploaded')
      expect(current_report(assignment).candidate_document_submission).to be_nil
      expect(assignment.candidate_document_submissions).to be_empty
    end
  end
end
