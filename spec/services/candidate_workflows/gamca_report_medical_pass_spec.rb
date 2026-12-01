# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateWorkflows::GamcaReportMedicalPass do
  include ActiveJob::TestHelper

  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  let(:reviewer) { create(:user, role: 'hr') }

  def gamca_type
    DocumentType.find_or_create_by!(code: 'gamca_medical_report') do |record|
      record.name_en = 'GAMCA / Wafid Medical Report'
      record.name_ur = 'GAMCA / وافد میڈیکل رپورٹ'
      record.active = true
    end
  end

  # A candidate at Campaign Nomination with approved documents and bank details.
  def nominated_candidate(country: :saudi_arabia)
    candidate = create(:candidate, status_code: 'campaign_nomination')
    assignment = create(:candidate_assignment, candidate:, country: process_country(country),
                                               current_workflow_stage: stage('campaign_nomination'))
    create_verified_bank_detail(assignment:)
    # The report is the one required document here, so approving it means the documents are approved.
    create(:document_requirement, document_type: gamca_type, country: assignment.country, project: assignment.project,
                                  craft: assignment.craft, required: true)
    [candidate, assignment]
  end

  def add_report(assignment, status_code: 'verified')
    attributes = status_code == 'verified' ? { verified_by: reviewer, verified_at: Time.current } : {}
    create(:candidate_document, candidate_assignment: assignment, document_type: gamca_type, status_code:,
                                **attributes)
  end

  def stage(code) = WorkflowStage.find_by!(code:)

  def run(candidate, actor: reviewer) = described_class.call(candidate:, actor:, request_id: 'req-gamca')

  it 'passes both medical stages with a Fit result and opens the fee stage' do
    candidate, assignment = nominated_candidate
    add_report(assignment)

    expect(run(candidate)).to be(true)

    assignment.reload
    expect(assignment.current_workflow_stage.code).to eq('fee_pending')
    expect(assignment.candidate_stage_histories.order(:id).last(3).map(&:stage_code))
      .to eq(%w[gamca_medical_pending gamca_medical_completed fee_pending])
    expect(assignment.candidate_medical_results.sole)
      .to have_attributes(outcome_code: 'fit', recorded_by: reviewer,
                          result_date: Time.current.in_time_zone('Asia/Karachi').to_date)
  end

  it 'sends no appointment SMS or call for the skipped medical, but the fee notice goes out as usual' do
    candidate, assignment = nominated_candidate
    add_report(assignment)

    run(candidate)

    called_stages = enqueued_jobs.select { |job| job['job_class'] == 'AiCalls::TriggerWorkflowStageCallJob' }
                                 .map { |job| job['arguments'].first['workflow_stage_code'] }
    expect(called_stages).to eq(['fee_pending'])
    expect(CandidateSmsDelivery.where(candidate_assignment: assignment, message_code: 'medical_appointment'))
      .to be_empty
    expect(Payments::IssueFeeVoucherJob).to have_been_enqueued
  end

  it 'does nothing without an approved report' do
    candidate, assignment = nominated_candidate
    add_report(assignment, status_code: 'under_verification')

    expect(run(candidate)).to be(false)
    expect(assignment.reload.current_workflow_stage.code).to eq('campaign_nomination')
  end

  it 'does nothing for a candidate not at the stage just before the medical' do
    candidate, assignment = nominated_candidate
    add_report(assignment)
    assignment.update!(current_workflow_stage: stage('under_verification'),
                       current_mobilization_process_stage: assignment.mobilization_process
                                                                     .stage_with_code('under_verification'))

    expect(run(candidate)).to be(false)
  end

  it 'does nothing in a process without the GAMCA medical stages' do
    candidate, assignment = nominated_candidate(country: :qatar)
    add_report(assignment)

    expect(run(candidate)).to be(false)
    expect(assignment.reload.current_workflow_stage.code).to eq('campaign_nomination')
  end

  it 'records the report approver as the recorder when no one triggered it' do
    candidate, assignment = nominated_candidate
    add_report(assignment)

    run(candidate, actor: nil)

    expect(assignment.candidate_medical_results.sole.recorded_by).to eq(reviewer)
  end

  it 'runs after documents are approved, through the automatic transitions' do
    candidate, assignment = nominated_candidate
    add_report(assignment)

    CandidateWorkflows::AutomaticTransitionService.call(candidate:, event: :documents_reviewed, actor: reviewer)

    expect(assignment.reload.current_workflow_stage.code).to eq('fee_pending')
  end
end
