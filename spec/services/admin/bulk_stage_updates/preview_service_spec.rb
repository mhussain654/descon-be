# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::PreviewService do
  def preview(from:, to:, candidates:, evidence:)
    choice = Admin::BulkStageUpdates::Choice.new(
      scope: Candidate.all,
      params: { from_stage_code: from, to_stage_code: to, candidate_ids: candidates.map(&:public_id), evidence: }
    )
    choice.validate!
    described_class.call(choice:)
  end

  it 'skips anyone whose flight is after the mobilized date or not yet left' do
    travel_to(Time.zone.parse('2026-12-11 08:00'))
    early, early_assignment = qatar_candidate_at('flight_details_uploaded')
    waiting, waiting_assignment = qatar_candidate_at('flight_details_uploaded')
    create(:candidate_flight_detail, candidate_assignment: early_assignment, flight_departure_at: 2.days.ago)
    create(:candidate_flight_detail, candidate_assignment: waiting_assignment, flight_departure_at: 2.days.from_now)

    result = preview(from: 'flight_details_uploaded', to: 'mobilized', candidates: [early, waiting],
                     evidence: { mobilized_on: 3.days.ago.to_date.iso8601 })

    expect(result).to include(candidate_count: 2, movable_count: 0, then_moves_to: [], fee_voucher: nil)
    expect(result[:skipped]).to contain_exactly({ reason: 'flight_mobilization_date_invalid', count: 1 },
                                                { reason: 'flight_not_departed', count: 1 })
  end

  it 'says a rejected QVC outcome keeps them at the stage' do
    candidate, assignment = qatar_candidate_at('qvc_appointment_booked')
    create(:candidate_qvc_attempt, candidate_assignment: assignment)

    result = preview(from: 'qvc_appointment_booked', to: 'qvc_completed_outcome_received', candidates: [candidate],
                     evidence: { qvc_outcome_code: 'rejected' })

    expect(result).to include(stays_at_stage: true, movable_count: 1, to_stage: include(action_type: 'qvc_outcome'))
  end
end
