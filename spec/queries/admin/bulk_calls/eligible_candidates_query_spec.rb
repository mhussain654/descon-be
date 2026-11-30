# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkCalls::EligibleCandidatesQuery do
  let(:voice) { create(:robocall_voice) }

  def query(params = nil, **options)
    described_class.new(scope: Candidate.all, params: ActionController::Parameters.new(params || options), voice:)
  end

  def verified = { filter: { status: 'verified' } }

  it 'covers every stage when no stage is chosen, so the other filters work on their own' do
    verified_one, = candidate_at('verified')
    fee_paid_one, = candidate_at('fee_paid')

    expect(query.call).to contain_exactly(verified_one, fee_paid_one)
    expect(query(filter: { status: ' ' }).stage_code).to be_nil
  end

  describe 'calling again' do
    def called_days_ago(days)
      candidate, assignment = candidate_at('verified')
      travel_to(days.days.ago) { call_with_voice(assignment, voice) }
      candidate
    end

    it 'takes those last called before the chosen day, oldest call first, never today\'s' do
      older = called_days_ago(5)
      newer = called_days_ago(2)
      called_days_ago(0)
      candidate_at('verified')

      recall = query(verified.merge(called: 'called', called_before: Date.current.iso8601))

      expect(recall.next_candidates(10).to_a).to eq([older, newer])
      expect(recall.summary).to eq(matching: 4, called: 3, remaining: 2)
      expect(recall.call_mode).to eq('called' => 'called', 'called_before' => Date.current.iso8601)
    end

    it 'moves the cutoff with the chosen day' do
      older = called_days_ago(5)
      called_days_ago(2)

      recall = query(verified.merge(called: 'called', called_before: 3.days.ago.to_date.iso8601))

      expect(recall.next_candidates(10).to_a).to eq([older])
    end

    it 'with everyone, takes the never-called first and then those due again' do
      due_again = called_days_ago(4)
      called_days_ago(0)
      never, = candidate_at('verified')

      everyone = query(verified.merge(called: 'all'))

      expect(everyone.next_candidates(10).to_a).to eq([never, due_again])
      expect(everyone.summary).to include(remaining: 2)
    end

    it 'refuses a future or malformed day' do
      expect { query(verified.merge(called: 'called', called_before: 2.days.from_now.to_date.iso8601)).summary }
        .to raise_error(InvalidQueryParameterError)
      expect { query(verified.merge(called: 'called', called_before: 'soon')).summary }
        .to raise_error(InvalidQueryParameterError)
    end
  end

  it 'lists only the active candidates at that stage' do
    at_stage, = candidate_at('verified')
    candidate_at('fee_paid')
    candidate_at('verified', active: false)

    expect(query(verified).call).to contain_exactly(at_stage)
  end

  it 'narrows by the candidate list filters (country, project, craft)' do
    qatar, = candidate_at('verified')
    other, other_assignment = candidate_at('verified')
    other_assignment.update!(country: Country.find_by(code: 'oman') || create(:country, code: 'oman'))

    result = query(filter: { status: 'verified', country_code: 'oman' }).call

    expect(result).to contain_exactly(other)
    expect(result).not_to include(qatar)
  end

  describe 'who counts as already called' do
    it 'counts a candidate with a call made with this voice, but not one made with another voice' do
      called, called_assignment = candidate_at('verified')
      other_voice_candidate, other_assignment = candidate_at('verified')
      untouched, = candidate_at('verified')
      call_with_voice(called_assignment, voice)
      call_with_voice(other_assignment, create(:robocall_voice))

      expect(query(verified).call).to contain_exactly(other_voice_candidate, untouched)
      expect(query(verified.merge(called: 'called')).call).to contain_exactly(called)
      expect(query(verified.merge(called: 'all')).call).to contain_exactly(called, other_voice_candidate, untouched)
    end

    it 'counts a candidate still queued in a bulk batch, but not one whose item was skipped or failed' do
      queued, queued_assignment = candidate_at('verified')
      skipped, skipped_assignment = candidate_at('verified')
      batch = create(:bulk_call_batch, robocall_voice: voice)
      create(:bulk_call_batch_item, bulk_call_batch: batch, candidate: queued, candidate_assignment: queued_assignment)
      create(:bulk_call_batch_item, bulk_call_batch: batch, candidate: skipped,
                                    candidate_assignment: skipped_assignment, status: 'skipped',
                                    skip_reason: 'stage_changed')

      expect(query(verified).call).to contain_exactly(skipped)
    end
  end

  it 'reports how many match, were called and remain' do
    _, first = candidate_at('verified')
    candidate_at('verified')
    candidate_at('verified')
    call_with_voice(first, voice)

    expect(query(verified).summary).to eq(matching: 3, called: 1, remaining: 2)
  end

  it 'picks the next candidates to call in a stable order, up to the limit' do
    people = Array.new(3) { candidate_at('verified').first }
    _, assignment = candidate_at('verified')
    call_with_voice(assignment, voice)

    picked = query(verified).next_candidates(2).to_a

    expect(picked.size).to eq(2)
    expect(picked).to all(satisfy { |candidate| people.include?(candidate) })
    expect(query(verified).next_candidates(2).to_a).to eq(picked)
  end

  it 'paginates and reports the totals' do
    Array.new(3) { candidate_at('verified') }
    list = query(verified.merge(page: { number: 2, size: 2 }))

    expect(list.call.size).to eq(1)
    expect(list.pagination).to eq(page: 2, per_page: 2, total_count: 3, total_pages: 2)
  end

  it 'rejects an oversized or invalid page, and an unknown called value' do
    expect { query(verified.merge(page: { size: 101 })).call }.to raise_error(InvalidQueryParameterError)
    expect { query(verified.merge(page: { number: 'x' })).call }.to raise_error(InvalidQueryParameterError)
    expect { query(verified.merge(called: 'maybe')).call }.to raise_error(InvalidQueryParameterError)
  end

  it 'exposes the stage and the narrowing filters for the batch record' do
    list = query(filter: { status: 'verified', country_code: 'qatar', project_code: '' })

    expect(list.stage_code).to eq('verified')
    expect(list.narrowing_filters).to eq('country_code' => 'qatar')
  end

  it 'has no narrowing filters when the filter param is absent' do
    expect(query.narrowing_filters).to eq({})
  end
end
