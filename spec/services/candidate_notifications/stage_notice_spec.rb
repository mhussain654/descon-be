# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateNotifications::StageNotice do
  let(:assignment) { create(:candidate_assignment) }

  before { switch_on_notifications! }

  def enter(code, action_type: 'none', evidence: {})
    stage = WorkflowStage.find_by!(code:)
    # Only the entry's id is used, and a real one must belong to the assignment's own process.
    entry = instance_double(CandidateStageHistory, id: stage.position)
    context = { assignment:, destination_stage: stage,
                destination_process_stage: instance_double(MobilizationProcessStage, action_type:) }
    described_class.call(history_entry: entry, context:, evidence:)
  end

  def codes = CandidateNotification.order(:id).pluck(:message_code)

  it 'records each stage that has news without an SMS' do
    announced = described_class::ANNOUNCED_STAGES
    announced.each { |code| enter(code) }

    expect(codes).to eq(announced)
  end

  it 'stays quiet about the candidate’s own steps' do
    %w[documents_uploaded under_verification].each { |code| enter(code) }

    expect(codes).to be_empty
  end

  it 'leaves staff-work stages quiet until a developer switches them on' do
    CandidateNotificationSetting.delete_all

    %w[e_number_processing e_number_requested biometric_completed visa_stamping_case_prepared
       documents_shared_with_qatar_bu campaign_nomination].each { |code| enter(code) }

    expect(codes).to be_empty
  end

  it 'says the medical is next when it has no date yet' do
    enter('medical_pending', action_type: 'medical_appointment')
    enter('gamca_medical_pending', action_type: 'medical_appointment',
                                   evidence: { 'medical_appointment_date' => '2026-12-20' })

    expect(codes).to eq(['medical_next'])
  end

  it 'announces a fit result, and leaves an unfit one to its SMS' do
    enter('medical_completed', action_type: 'medical_outcome', evidence: { 'medical_outcome_code' => 'unfit' })
    enter('medical_fit', action_type: 'medical_outcome', evidence: { 'medical_outcome_code' => 'fit' })

    expect(codes).to eq(['medical_fit'])
  end

  it 'records each QVC result once, and a missed appointment', :aggregate_failures do
    attempts = %w[approved re_medical rejected].map.with_index(1) do |outcome_code, attempt_number|
      create(:candidate_qvc_attempt, candidate_assignment: assignment, attempt_number:, outcome_code:,
                                     outcome_recorded_at: Time.current, outcome_recorded_by: create(:user))
    end
    no_show = create(:candidate_qvc_attempt, candidate_assignment: assignment, attempt_number: 4, no_show: true,
                                             outcome_recorded_at: Time.current, outcome_recorded_by: create(:user))

    (attempts + [attempts.first, no_show]).each { |attempt| described_class.qvc_outcome(attempt) }

    expect(codes).to eq(%w[qvc_approved qvc_re_medical qvc_rejected qvc_missed])
  end

  it 'reads the QVC result from the latest attempt on the outcome stage' do
    create(:candidate_qvc_attempt, candidate_assignment: assignment, outcome_code: 'approved',
                                   outcome_recorded_at: Time.current, outcome_recorded_by: create(:user))

    enter('qvc_completed_outcome_received', action_type: 'qvc_outcome')

    expect(codes).to eq(['qvc_approved'])
  end

  it 'has both languages and a screen for every progress notification', :aggregate_failures do
    progress_codes = CandidateNotification::MESSAGE_CODES - [CandidateNotification::ANNOUNCEMENT_CODE]

    progress_codes.product(%w[en ur]).each do |message_code, locale|
      content = CandidateNotifications::Content.call(
        notification: CandidateNotification.new(message_code:, variables: {}), locale:
      )
      expect(content.values).to all(be_present)
    end
    expect(CandidateNotification::TARGETS.values.uniq).to contain_exactly('documents', 'payment', 'status', 'none')
  end
end
