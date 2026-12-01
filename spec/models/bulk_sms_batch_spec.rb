# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BulkSmsBatch do
  it 'is valid from the factory and gets a public id' do
    batch = create(:bulk_sms_batch)

    expect(batch.public_id).to be_present
  end

  it 'refuses an unknown stage and non-positive counts' do
    batch = build(:bulk_sms_batch, workflow_stage_code: 'nowhere', requested_limit: 0, send_interval_seconds: 0)

    expect(batch).not_to be_valid
    expect(batch.errors.attribute_names).to include(:workflow_stage_code, :requested_limit, :send_interval_seconds)
  end

  it 'counts its SMS by status, zero-filled' do
    batch = create(:bulk_sms_batch)
    _, assignment = candidate_at('verified')
    sms_for(assignment, 'registered', status: 'pending', bulk_sms_batch: batch)

    expect(batch.status_counts).to eq('pending' => 1, 'sent' => 0, 'failed' => 0, 'skipped' => 0)
  end
end
