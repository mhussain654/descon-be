# frozen_string_literal: true

require 'rails_helper'

RSpec.describe MobilizationProcesses::MoveToCurrentProcessService do
  def process(code, version) = MobilizationProcess.find_by!(code:, version:)

  def stage(code) = WorkflowStage.find_by!(code:)

  # As if created while the earlier version (with Campaign Nomination) was current.
  def assignment_on(old_process, country:, stage_code:)
    create(:candidate_assignment, candidate: create(:candidate, status_code: stage_code), country:,
                                  mobilization_process: old_process, current_workflow_stage: stage(stage_code))
  end

  it 'moves a candidate at Campaign Nomination back to Verified on the current version, and audits it' do
    nominated = assignment_on(process('ksa_mobilization', 2), country: process_country(:saudi_arabia),
                                                              stage_code: 'campaign_nomination')

    expect(described_class.call).to contain_exactly(nominated)

    nominated.reload
    expect(nominated.mobilization_process).to have_attributes(code: 'ksa_mobilization', version: 3)
    expect(nominated.current_workflow_stage.code).to eq('verified')
    expect(nominated.current_mobilization_process_stage)
      .to eq(nominated.mobilization_process.stage_with_code('verified'))
    expect(nominated.candidate.reload.status_code).to eq('verified')
    expect(nominated.next_process_stage.code).to eq('gamca_medical_pending')
    expect(AuditEvent.find_by!(action_code: described_class::ACTION_CODE, entity_id: nominated.id).metadata)
      .to include('from_process_code' => 'ksa_mobilization v2', 'to_process_code' => 'ksa_mobilization v3',
                  'from_stage_code' => 'campaign_nomination', 'to_stage_code' => 'verified')
  end

  it 'keeps every other candidate at the same stage, on the current version of their own process' do
    paying = assignment_on(process('qatar_mobilization', 1), country: process_country(:qatar),
                                                             stage_code: 'fee_pending')
    uploading = assignment_on(process('uae_mobilization', 1), country: process_country(:uae),
                                                              stage_code: 'documents_uploaded')

    expect(described_class.call).to contain_exactly(paying, uploading)

    expect(paying.reload).to have_attributes(current_workflow_stage: stage('fee_pending'))
    expect(paying.mobilization_process).to have_attributes(code: 'qatar_mobilization', version: 2)
    expect(paying.candidate.reload.status_code).to eq('fee_pending')
    expect(uploading.reload.mobilization_process).to have_attributes(code: 'uae_mobilization', version: 2)
    expect(uploading.current_workflow_stage.code).to eq('documents_uploaded')
  end

  it 'leaves candidates already on the current version, or on a different process, alone, so a rerun does nothing' do
    current = create(:candidate_assignment, country: process_country(:oman), current_workflow_stage: stage('verified'))
    on_common = assignment_on(process('common_mobilization', 2), country: process_country(:qatar),
                                                                 stage_code: 'documents_pending')
    moved = assignment_on(process('ksa_mobilization', 2), country: process_country(:saudi_arabia),
                                                          stage_code: 'campaign_nomination')

    expect(described_class.call).to contain_exactly(moved)
    expect(described_class.call).to be_empty
    expect(current.reload.mobilization_process).to have_attributes(code: 'oman_mobilization', version: 2)
    expect(on_common.reload.mobilization_process).to have_attributes(code: 'common_mobilization', version: 2)
  end
end
