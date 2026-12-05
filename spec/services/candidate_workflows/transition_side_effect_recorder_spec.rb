# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateWorkflows::TransitionSideEffectRecorder do
  let(:assignment) { create(:candidate_assignment) }
  let(:candidate) { assignment.candidate }
  let(:destination_stage) { WorkflowStage.find_by!(code: 'verified') }
  let(:history_entry) do
    create(:candidate_stage_history, candidate_assignment: assignment, to_workflow_stage: destination_stage)
  end

  let(:transitioned_at) { Time.current }

  def call_recorder
    described_class.call(
      history_entry:,
      context: { candidate:, assignment:, destination_stage:, current_stage: nil },
      transition: { request_id: 'req-1', transitioned_at:, evidence: {} }
    )
  end

  it 'enqueues AiCalls::TriggerWorkflowStageCallJob with the assignment, destination stage and transitioned_at' do
    expect { call_recorder }.to have_enqueued_job(AiCalls::TriggerWorkflowStageCallJob).with(
      candidate_assignment_id: assignment.id, workflow_stage_code: 'verified', request_id: 'req-1', transitioned_at:
    )
  end

  def enter(code, silent: false)
    stage = WorkflowStage.find_by!(code:)
    evidence = { 'mobilized_on' => Time.zone.yesterday.iso8601 }
    entry = create(:candidate_stage_history, candidate_assignment: assignment, to_workflow_stage: stage)
    described_class.call(
      history_entry: entry, context: { candidate:, assignment:, destination_stage: stage, current_stage: nil },
      transition: { request_id: 'req-n', transitioned_at:, silent:, evidence: }
    )
  end

  it 'adds an in-app notification for the stages announced without an SMS' do
    switch_on_notifications!('mobilized')
    create(:candidate_flight_detail, candidate_assignment: assignment, flight_departure_at: 2.days.ago)

    %w[verified fee_pending fee_paid mobilized].each { |code| enter(code) }

    expect(CandidateNotification.order(:id).pluck(:message_code)).to eq(%w[verified fee_pending fee_paid mobilized])
  end

  it 'adds no notification for a silent move' do
    enter('verified', silent: true)

    expect(CandidateNotification.count).to eq(0)
  end

  it 'queues the candidate’s progress SMS for the stage, if it has one' do
    stage = WorkflowStage.find_by!(code: 'documents_pending')

    expect do
      described_class.call(
        history_entry: create(:candidate_stage_history, candidate_assignment: assignment, to_workflow_stage: stage),
        context: { candidate:, assignment:, destination_stage: stage, current_stage: nil },
        transition: { request_id: 'req-3', transitioned_at:, evidence: {} }
      )
    end.to have_enqueued_job(CandidateSms::DeliveryJob)
    expect(CandidateSmsDelivery.sole.message_code).to eq('registered')
  end

  it 'queues the fee voucher job when the candidate enters the fee stage, and only then' do
    fee_stage = WorkflowStage.find_by!(code: 'fee_pending')
    fee_entry = create(:candidate_stage_history, candidate_assignment: assignment, to_workflow_stage: fee_stage)

    expect { call_recorder }.not_to have_enqueued_job(Payments::IssueFeeVoucherJob)
    expect do
      described_class.call(
        history_entry: fee_entry,
        context: { candidate:, assignment:, destination_stage: fee_stage, current_stage: nil },
        transition: { request_id: 'req-3', transitioned_at:, evidence: {} }
      )
    end.to have_enqueued_job(Payments::IssueFeeVoucherJob)
      .with(candidate_assignment_id: assignment.id, history_entry_id: fee_entry.id)
  end

  it 'enqueues the job for every destination stage, not only ones with other side effects' do
    other_stage = WorkflowStage.find_by!(code: 'documents_pending')
    other_transitioned_at = Time.current

    expect do
      described_class.call(
        history_entry: create(:candidate_stage_history, candidate_assignment: assignment,
                                                        to_workflow_stage: other_stage),
        context: { candidate:, assignment:, destination_stage: other_stage, current_stage: nil },
        transition: { request_id: 'req-2', transitioned_at: other_transitioned_at, evidence: {} }
      )
    end.to have_enqueued_job(AiCalls::TriggerWorkflowStageCallJob).with(
      candidate_assignment_id: assignment.id, workflow_stage_code: 'documents_pending', request_id: 'req-2',
      transitioned_at: other_transitioned_at
    )
  end
end
