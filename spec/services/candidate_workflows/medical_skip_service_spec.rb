# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateWorkflows::MedicalSkipService do
  include ActiveJob::TestHelper

  before do
    only_spec_document_requirements!
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  let(:staff) { create(:user, role: 'business_unit_admin') }

  def stage(code) = WorkflowStage.find_by!(code:)

  # A KSA candidate at `stage_code` whose documents and bank details are approved.
  def candidate_at(stage_code, country: :saudi_arabia)
    candidate = create(:candidate, status_code: stage_code)
    assignment = create(:candidate_assignment, candidate:, country: process_country(country),
                                               current_workflow_stage: stage(stage_code))
    approve_documents(assignment)
    [candidate, assignment]
  end

  def approve_documents(assignment)
    passport = DocumentType.find_or_create_by!(code: 'passport') do |record|
      record.name_en = 'Passport'
      record.name_ur = 'پاسپورٹ'
      record.active = true
    end
    create(:document_requirement, document_type: passport, country: assignment.country,
                                  project: assignment.project, craft: assignment.craft, required: true)
    create(:candidate_document, candidate_assignment: assignment, document_type: passport, status_code: 'verified',
                                verified_by: staff, verified_at: Time.current)
    create_verified_bank_detail(assignment:)
  end

  def skip(candidate, reason: 'Client waived the medical', actor: staff)
    described_class.call(actor:, candidate:, reason:, request_id: 'req-skip')
  end

  it 'passes both medical stages from Verified, records "not required" with the reason, and opens the fee' do
    candidate, assignment = candidate_at('verified')

    skip(candidate)

    assignment.reload
    expect(assignment.current_workflow_stage.code).to eq('fee_pending')
    expect(assignment.candidate_stage_histories.order(:id).last(3).map(&:stage_code))
      .to eq(%w[gamca_medical_pending gamca_medical_completed fee_pending])
    expect(assignment.candidate_medical_results.sole)
      .to have_attributes(outcome_code: 'not_required', recorded_by: staff, note: 'Client waived the medical')
    expect(AuditEvent.where(action_code: 'candidate_medical_result_recorded').sole.metadata)
      .to include('outcome_code' => 'not_required')
  end

  it 'tells the candidate no medical is needed, once that notification is switched on' do
    switch_on_notifications!('medical_not_required')
    candidate, = candidate_at('verified')

    skip(candidate)

    expect(CandidateNotification.where(message_code: 'medical_not_required').count).to eq(1)
  end

  it 'also skips from the medical appointment stage once the medical was booked' do
    candidate, assignment = candidate_at('gamca_medical_pending')

    skip(candidate)

    expect(assignment.reload.current_workflow_stage.code).to eq('fee_pending')
  end

  it 'sends no medical SMS or call, only the usual fee notice' do
    candidate, = candidate_at('verified')

    skip(candidate)

    called_stages = enqueued_jobs.select { |job| job['job_class'] == 'AiCalls::TriggerWorkflowStageCallJob' }
                                 .map { |job| job['arguments'].first['workflow_stage_code'] }
    expect(called_stages).to eq(['fee_pending'])
  end

  it 'works for any process with a medical, such as Qatar' do
    candidate, assignment = candidate_at('verified', country: :qatar)

    skip(candidate)

    expect(assignment.reload.candidate_medical_results.sole.outcome_code).to eq('not_required')
  end

  it 'refuses when the medical is not the next step' do
    candidate, assignment = candidate_at('under_verification')

    expect { skip(candidate) }.to raise_error(InvalidWorkflowTransitionError)
    expect(assignment.reload.current_workflow_stage.code).to eq('under_verification')
  end

  it 'refuses a missing reason and staff without manage_workflow' do
    candidate, = candidate_at('verified')

    expect { skip(candidate, reason: ' ') }.to raise_error(ValidationError)
    expect { skip(candidate, actor: create_staff_without('manage_workflow')) }.to raise_error(ForbiddenError)
  end
end
