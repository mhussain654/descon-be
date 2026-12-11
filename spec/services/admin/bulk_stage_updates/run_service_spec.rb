# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::RunService do
  before { ensure_staff_authorization_reference_data! }

  let(:actor) { create(:user, role: Role::DEVELOPER) }

  def batch_for(*candidates)
    BulkStageUpdate.create!(created_by: actor, from_stage_code: 'appeared_for_protection',
                            to_stage_code: 'ticket_handover', evidence: { 'ticket_handed_over_on' => '2026-12-11' },
                            candidate_count: candidates.size, request_id: 'req').tap do |batch|
      candidates.each.with_index(1) do |candidate, position|
        batch.items.create!(candidate:, candidate_assignment: candidate.current_assignment, position:)
      end
    end
  end

  it 'moves each candidate, skips a refused one with its error code, and finishes' do
    moved, = qatar_candidate_at('appeared_for_protection')
    refused, = qatar_candidate_at('ticket_handover')
    batch = batch_for(moved, refused)

    described_class.call(bulk_stage_update: batch)

    expect(batch.reload).to have_attributes(status: 'completed', moved_count: 1, skipped_count: 1)
    expect(moved.reload.status_code).to eq('ticket_handover')
    expect(batch.items.map { |item| [item.status, item.skip_reason] })
      .to eq([['moved', nil], %w[skipped workflow_transition_stale]])
  end

  it 'records an unexpected error as a skip, reports it and carries on' do
    first, = qatar_candidate_at('appeared_for_protection')
    second, = qatar_candidate_at('appeared_for_protection')
    batch = batch_for(first, second)
    allow(Admin::BulkStageUpdates::CandidateMove).to receive(:call).and_call_original
    allow(Admin::BulkStageUpdates::CandidateMove).to receive(:call).with(hash_including(candidate: first))
                                                                   .and_raise(RuntimeError, 'boom')
    allow(Rails.error).to receive(:report)

    described_class.call(bulk_stage_update: batch)

    expect(batch.items.first).to have_attributes(status: 'skipped', skip_reason: 'unexpected_error')
    expect(second.reload.status_code).to eq('ticket_handover')
    expect(Rails.error).to have_received(:report).with(instance_of(RuntimeError), context: hash_including(:item_id))
  end

  it 'moves nobody twice when run again' do
    candidate, = qatar_candidate_at('appeared_for_protection')
    batch = batch_for(candidate)
    described_class.call(bulk_stage_update: batch)

    expect { described_class.call(bulk_stage_update: batch.reload) }
      .not_to(change { [CandidateStageHistory.count, batch.reload.moved_count] })
  end
end
