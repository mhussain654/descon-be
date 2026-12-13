# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::DocumentApprovals do
  before do
    ensure_staff_authorization_reference_data!
    enable_document_approval!
  end

  let(:approver) { create(:user, role: Role::BUSINESS_UNIT_ADMIN) }

  def ready_query(**) = Admin::DocumentApprovals::ReadyQuery.new(scope: Candidate.all, **)

  def ready_names(**) = ready_query(**).page(limit: 10).map(&:full_name)

  def approve(candidate, evidence: {})
    Admin::DocumentApprovals::ApproveCandidateService.call(actor: approver, candidate:, evidence:, request_id: 'req')
  end

  def preview = Admin::DocumentApprovals::PreviewService.call(query: ready_query)

  describe Admin::DocumentApprovals::ReadyQuery do
    it 'lists candidates whose required documents are all marked ready, longest waiting first' do
      late = candidate_with_documents(full_name: 'Late')
      early = candidate_with_documents(full_name: 'Early')
      [*current_documents(early), early.current_assignment.current_bank_detail]
        .each { |record| record.update!(checked_at: 2.days.ago) }
      candidate_with_documents(full_name: 'Unchecked', checked: false)

      expect(ready_names).to eq(%w[Early Late])
      expect(ready_names(search: 'late')).to eq([late.full_name])
      expect(ready_names(filters: { country_code: 'saudi_arabia' })).to eq([])
    end

    it 'waits for submitted bank details to be marked ready, but not for missing ones' do
      unmarked = candidate_with_documents(full_name: 'Unmarked bank')
      unmarked.current_assignment.current_bank_detail.update!(checked_at: nil, checked_by: nil)
      candidate_with_documents(full_name: 'No bank', bank: nil)

      expect(ready_names).to eq(['No bank'])
    end

    it 'leaves out a partly checked candidate, a rejected document and one being uploaded again' do
      partly = candidate_with_documents(full_name: 'Partly')
      current_documents(partly).first.update!(checked_at: nil, checked_by: nil)
      rejected = candidate_with_documents(full_name: 'Rejected')
      reject_document(current_documents(rejected).first)
      replacing = candidate_with_documents(full_name: 'Replacing')
      old = current_documents(replacing).first
      reject_document(old)
      old.update!(superseded_at: Time.current)
      create(:candidate_document, candidate_assignment: old.candidate_assignment, document_type: old.document_type,
                                  status_code: 'uploaded')

      expect(ready_names).to eq([])
    end

    it 'counts a document submitted again on its own, and waits for the bank details once documents are approved' do
      candidate = candidate_with_documents(full_name: 'Again')
      old = current_documents(candidate).first
      reject_document(old)
      old.update!(superseded_at: Time.current)
      submission = create(:candidate_document_submission, candidate_assignment: old.candidate_assignment)
      replacement = create(:candidate_document, candidate_assignment: old.candidate_assignment,
                                                document_type: old.document_type, status_code: 'under_verification',
                                                **checked_attributes(true))
      create(:candidate_document_submission_item, candidate_document_submission: submission, required: true,
                                                  candidate_document: replacement,
                                                  requirement_code: old.document_type.code)
      bank_only = candidate_with_documents(full_name: 'Bank only')
      current_documents(bank_only).find_each do |document|
        document.update!(status_code: 'verified', verified_at: Time.current, verified_by: approver)
      end

      expect(ready_names).to contain_exactly('Again', 'Bank only')
    end

    def reject_document(document)
      document.update!(status_code: 'rejected', verified_at: Time.current, verified_by: approver,
                       rejection_reason: 'The photo is blurred.')
    end
  end

  describe Admin::DocumentApprovals::ApproveCandidateService do
    it "approves the documents and bank details and moves the candidate to their country's medical" do
      candidate = candidate_with_documents(country: :qatar)

      result = approve(candidate, evidence: { 'medical_center_name' => 'Qatar Visa Centre' })

      expect(result).to have_attributes(skip_reason: nil, stage_code: 'medical_appointment')
      expect(current_documents(candidate).pluck(:status_code, :verified_by_id).uniq).to eq([['verified', approver.id]])
      expect(candidate.reload.current_assignment.current_bank_detail.status_code).to eq('verified')
      history = candidate.current_assignment.candidate_stage_histories.order(:id).last
      expect(history.metadata).to include('medical_center_name' => 'Qatar Visa Centre')
    end

    it 'takes a KSA candidate with a checked GAMCA report past the medical to the fee stage' do
      candidate = candidate_with_documents(country: :saudi_arabia)
      assignment = candidate.current_assignment
      add_submitted_document(assignment, assignment.candidate_document_submissions.first, required: false,
                                                                                          code: 'gamca_medical_report')
      expected = Admin::DocumentApprovals::Assessment.new(Candidate.find(candidate.id)).stage_code

      expect(approve(candidate).stage_code).to eq(expected)
      expect(expected).to eq('fee_pending')
    end

    it 'leaves a candidate who is already further on at their stage' do
      candidate = candidate_with_documents(country: :qatar)
      stage = WorkflowStage.find_by!(code: 'fee_paid')
      candidate.update!(status_code: 'fee_paid')
      candidate.current_assignment.update!(current_workflow_stage: stage)

      expect(approve(Candidate.find(candidate.id)).stage_code).to eq('fee_paid')
    end

    it 'skips a candidate, changing nothing, when bank details are missing or rejected or they are not ready' do
      missing = candidate_with_documents(bank: nil)
      rejected = candidate_with_documents(bank: 'rejected')
      unchecked = candidate_with_documents(checked: false)

      expect([missing, rejected, unchecked].map { |candidate| approve(candidate).skip_reason })
        .to eq(%w[bank_details_missing bank_details_rejected documents_not_ready])
      expect(CandidateDocument.where(status_code: 'verified')).to be_empty
    end
  end

  describe Admin::DocumentApprovals::PreviewService do
    it 'groups who moves where by country and says why others are skipped' do
      2.times { candidate_with_documents(country: :qatar) }
      candidate_with_documents(country: :saudi_arabia)
      candidate_with_documents(bank: nil)

      result = preview

      expect(result).to include(ready_count: 4, candidate_count: 4, approvable_count: 3,
                                skipped: [{ reason: 'bank_details_missing', count: 1 }])
      expect(result[:moves].map { |move| [move.dig(:to_stage, :code), move[:moves], move[:candidate_count]] })
        .to eq([['medical_appointment', true, 2], ['gamca_medical_pending', true, 1]])
      expect(result.dig(:form, :fields).pluck(:name, :required))
        .to eq([['medical_center_name', true], ['medical_center_address', true],
                ['medical_appointment_date', true], ['medical_appointment_time', false]])
    end

    it 'asks for no medical appointment when nobody moves to one' do
      candidate = candidate_with_documents
      candidate.current_assignment.update!(current_workflow_stage: WorkflowStage.find_by!(code: 'fee_pending'))

      expect(preview.dig(:form, :fields)).to eq([])
    end

    it 'runs the same number of queries for one candidate as for several' do
      candidate_with_documents
      preview
      single = count_queries { preview }
      3.times { candidate_with_documents }

      expect(count_queries { preview }).to be <= single
    end

    def count_queries(&)
      count = 0
      counter = ->(*, payload) { count += 1 unless %w[SCHEMA CACHE].include?(payload[:name]) }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
      count
    end
  end

  describe Admin::DocumentApprovals::RunService do
    def batch_for(*candidates)
      batch = DocumentApprovalBatch.create!(created_by: approver, candidate_count: candidates.size, request_id: 'req')
      candidates.each.with_index(1) do |candidate, position|
        batch.items.create!(candidate:, candidate_assignment: candidate.current_assignment, position:)
      end
      batch
    end

    it 'approves each candidate, records skips and unexpected errors, and repeats nobody' do
      good = candidate_with_documents
      skipped = candidate_with_documents(bank: nil)
      broken = candidate_with_documents
      batch = batch_for(good, skipped, broken)
      allow(Admin::DocumentApprovals::ApproveCandidateService).to receive(:call).and_call_original
      allow(Admin::DocumentApprovals::ApproveCandidateService)
        .to receive(:call).with(hash_including(candidate: broken)).and_raise(RuntimeError, 'boom')
      allow(Rails.error).to receive(:report)

      Admin::DocumentApprovals::RunJob.perform_now(batch.id)

      expect(batch.reload).to have_attributes(status: 'completed', approved_count: 1, skipped_count: 2)
      expect(batch.items.map { |item| [item.status, item.skip_reason, item.stage_code] })
        .to eq([['approved', nil, 'medical_appointment'], ['skipped', 'bank_details_missing', nil],
                ['skipped', 'unexpected_error', nil]])
      expect { described_class.call(batch:) }.not_to(change(CandidateStageHistory, :count))
    end

    it 'leaves a candidate as they were when a later step is refused' do
      candidate = candidate_with_documents
      batch = batch_for(candidate)
      allow(CandidateWorkflows::TransitionService).to receive(:call).and_call_original
      allow(CandidateWorkflows::TransitionService)
        .to receive(:call).with(hash_including(to_stage_code: 'medical_appointment')).and_raise(ForbiddenError)

      described_class.call(batch:)

      expect(batch.items.first).to have_attributes(status: 'skipped', skip_reason: 'forbidden')
      expect(current_documents(candidate).pluck(:status_code).uniq).to eq(['under_verification'])
      expect(candidate.reload.status_code).to eq('under_verification')
    end
  end
end
