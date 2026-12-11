# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::CandidateQuery do
  def query(stage_code, to_stage_code = nil, **)
    described_class.new(scope: Candidate.all, stage_code:, to_stage_code:, **)
  end

  it 'counts candidates at a stage by their next stage, leaving out stages not moved in bulk' do
    2.times { qatar_candidate_at('visa_issued_or_rejected') }
    qatar_candidate_at('qvc_completed_outcome_received')

    expect(query('visa_issued_or_rejected').next_stage_counts).to eq('protection_call' => 2)
    expect(query('qvc_completed_outcome_received').next_stage_counts).to eq({})
  end

  it 'holds a candidate whose visa was not issued, listing them last' do
    _, issued = qatar_candidate_at('visa_issued_or_rejected', candidate: { full_name: 'Zara' })
    _, rejected = qatar_candidate_at('visa_issued_or_rejected', candidate: { full_name: 'Adil' })
    create(:candidate_visa_decision, candidate_assignment: issued)
    create(:candidate_visa_decision, :rejected, candidate_assignment: rejected)

    listed = query('visa_issued_or_rejected', 'protection_call')

    expect(listed.page(offset: 0, limit: 10).map { |candidate| [candidate.full_name, candidate.hold_reason] })
      .to eq([['Zara', nil], %w[Adil visa_issued_required]])
    expect(listed.held_count).to eq(1)
  end

  it 'keeps to one craft, active candidates and the ticked ones when asked' do
    welder, assignment = qatar_candidate_at('medical_appointment')
    other, = qatar_candidate_at('medical_appointment')
    qatar_candidate_at('medical_appointment', candidate: { active: false }, craft: assignment.craft)

    expect(query('medical_appointment', 'medical_fit', craft_code: assignment.craft.code).scope).to eq([welder])
    expect(query('medical_appointment', 'medical_fit').page(offset: 0, limit: 10, public_ids: [other.public_id]))
      .to eq([other])
  end
end
