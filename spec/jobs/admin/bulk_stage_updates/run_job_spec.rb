# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::RunJob do
  it 'runs the bulk stage update' do
    batch = BulkStageUpdate.create!(created_by: create(:user, role: Role::DEVELOPER),
                                    from_stage_code: 'medical_appointment', to_stage_code: 'medical_fit',
                                    candidate_count: 1, request_id: 'req')
    allow(Admin::BulkStageUpdates::RunService).to receive(:call)

    described_class.perform_now(batch.id)

    expect(Admin::BulkStageUpdates::RunService).to have_received(:call).with(bulk_stage_update: batch)
  end

  it 'drops a bulk stage update that no longer exists' do
    expect { described_class.perform_now(-1) }.not_to raise_error
  end
end
