# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::CandidateMove do
  let(:actor) { create(:user, role: Role::DEVELOPER) }
  let(:common) { { actor:, request_id: 'req:1', note: 'Batch 7' } }

  def batch(from:, to:, evidence:)
    BulkStageUpdate.new(created_by: actor, from_stage_code: from, to_stage_code: to, evidence:, note: 'Batch 7',
                        candidate_count: 1, request_id: 'req')
  end

  def move(candidate, **)
    described_class.call(actor:, candidate:, bulk_stage_update: batch(**), request_id: 'req:1')
  end

  it 'records a medical result through the medical result service' do
    candidate, = qatar_candidate_at('medical_appointment')
    allow(CandidateWorkflows::MedicalResults::RecordService).to receive(:call)

    move(candidate, from: 'medical_appointment', to: 'medical_fit',
                    evidence: { 'medical_outcome_code' => 'unfit', 'medical_result_date' => '2026-12-11' })

    expect(CandidateWorkflows::MedicalResults::RecordService).to have_received(:call).with(
      **common, candidate:, expected_current_stage_code: 'medical_appointment', outcome_code: 'unfit',
                result_date: '2026-12-11'
    )
  end

  it 'books a QVC appointment through the QVC scheduling service' do
    candidate, = qatar_candidate_at('documents_shared_with_qatar_bu')
    allow(CandidateWorkflows::QvcAttempts::ScheduleService).to receive(:call)

    move(candidate, from: 'documents_shared_with_qatar_bu', to: 'qvc_appointment_booked',
                    evidence: { 'appointment_date' => '2026-12-20', 'qvc_center_name' => 'QVC Islamabad' })

    expect(CandidateWorkflows::QvcAttempts::ScheduleService).to have_received(:call).with(
      **common, candidate:, expected_current_stage_code: 'documents_shared_with_qatar_bu',
                appointment_date: '2026-12-20', center_name: 'QVC Islamabad', center_address: nil, appointment_time: nil
    )
  end

  it 'records a QVC outcome on the open attempt' do
    candidate, assignment = qatar_candidate_at('qvc_appointment_booked')
    attempt = create(:candidate_qvc_attempt, candidate_assignment: assignment)
    allow(CandidateWorkflows::QvcAttempts::OutcomeService).to receive(:call)

    move(candidate, from: 'qvc_appointment_booked', to: 'qvc_completed_outcome_received',
                    evidence: { 'qvc_outcome_code' => 'approved' })

    expect(CandidateWorkflows::QvcAttempts::OutcomeService).to have_received(:call).with(
      **common, candidate:, expected_current_stage_code: 'qvc_appointment_booked',
                qvc_attempt_public_id: attempt.public_id, outcome_code: 'approved'
    )
  end

  it 'refuses a QVC outcome without an open attempt' do
    candidate, = qatar_candidate_at('qvc_appointment_booked')

    expect do
      move(candidate, from: 'qvc_appointment_booked', to: 'qvc_completed_outcome_received',
                      evidence: { 'qvc_outcome_code' => 'approved' })
    end.to raise_error(InvalidWorkflowTransitionError)
  end

  it 'mobilizes through the mobilization service' do
    candidate, = qatar_candidate_at('flight_details_uploaded')
    allow(CandidateWorkflows::FlightDetails::MobilizeService).to receive(:call)

    move(candidate, from: 'flight_details_uploaded', to: 'mobilized', evidence: { 'mobilized_on' => '2026-12-11' })

    expect(CandidateWorkflows::FlightDetails::MobilizeService).to have_received(:call).with(
      **common, candidate:, expected_current_stage_code: 'flight_details_uploaded', mobilized_on: '2026-12-11'
    )
  end

  it 'makes any other move a plain transition with the shared values' do
    candidate, = qatar_candidate_at('appeared_for_protection')
    allow(CandidateWorkflows::TransitionService).to receive(:call)

    move(candidate, from: 'appeared_for_protection', to: 'ticket_handover',
                    evidence: { 'ticket_handed_over_on' => '2026-12-11' })

    expect(CandidateWorkflows::TransitionService).to have_received(:call).with(
      **common, candidate:, expected_current_stage_code: 'appeared_for_protection', to_stage_code: 'ticket_handover',
                evidence: { 'ticket_handed_over_on' => '2026-12-11' }
    )
  end
end
