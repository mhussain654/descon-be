# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BulkStageUpdate do
  let(:batch) do
    described_class.new(created_by: build(:user), from_stage_code: 'medical_appointment', to_stage_code: 'medical_fit',
                        candidate_count: 1, request_id: 'req')
  end

  it 'takes at most one page of candidates' do
    batch.candidate_count = described_class::MAX_CANDIDATES + 1

    expect(batch).not_to be_valid
    expect(batch.errors).to include(:candidate_count)
  end

  it 'gets a public id and counts what is done' do
    batch.assign_attributes(moved_count: 2, skipped_count: 1, candidate_count: 3)
    batch.validate

    expect(batch.public_id).to be_present
    expect(batch.processed_count).to eq(3)
  end

  describe BulkStageUpdateItem do
    it 'needs a reason exactly when skipped' do
      item = described_class.new(status: 'skipped', position: 1)
      item.validate
      expect(item.errors).to include(:skip_reason)

      item.assign_attributes(status: 'moved', skip_reason: 'workflow_transition_stale')
      item.validate
      expect(item.errors).to include(:skip_reason)
    end
  end
end
