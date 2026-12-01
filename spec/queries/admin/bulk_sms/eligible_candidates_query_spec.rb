# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkSms::EligibleCandidatesQuery do
  def query(params = nil, **options)
    described_class.new(scope: Candidate.all, params: ActionController::Parameters.new(params || options),
                        message_code: 'registered')
  end

  def verified = { filter: { status: 'verified' } }

  def sent_days_ago(days)
    candidate, assignment = candidate_at('verified')
    travel_to(days.days.ago) { sms_for(assignment, 'registered') }
    candidate
  end

  it 'covers every stage when no stage is chosen' do
    verified_one, = candidate_at('verified')
    fee_paid_one, = candidate_at('fee_paid')

    expect(query.call).to contain_exactly(verified_one, fee_paid_one)
    expect(query.stage_code).to be_nil
  end

  it 'lists only the active candidates at the stage that were not sent the message' do
    fresh, = candidate_at('verified')
    candidate_at('verified', active: false)
    candidate_at('fee_paid')
    sent_days_ago(1)

    expect(query(verified).call).to contain_exactly(fresh)
  end

  it 'counts a sent or waiting SMS, but not a failed or skipped one, nor another message' do
    sent, sent_assignment = candidate_at('verified')
    waiting, waiting_assignment = candidate_at('verified')
    failed, failed_assignment = candidate_at('verified')
    other, other_assignment = candidate_at('verified')
    sms_for(sent_assignment, 'registered')
    sms_for(waiting_assignment, 'registered', status: 'pending')
    sms_for(failed_assignment, 'registered', status: 'failed')
    sms_for(other_assignment, 'fee_pending')

    expect(query(verified).call).to contain_exactly(failed, other)
    expect(query(verified.merge(sent: 'sent')).call).to contain_exactly(sent, waiting)
    expect(query(verified).summary).to eq(matching: 4, sent: 2, remaining: 2)
  end

  it 'sends again to those last sent before the chosen day, oldest first, never today\'s' do
    older = sent_days_ago(5)
    newer = sent_days_ago(2)
    sent_days_ago(0)
    never, = candidate_at('verified')

    again = query(verified.merge(sent: 'sent', sent_before: Date.current.iso8601))
    everyone = query(verified.merge(sent: 'all'))

    expect(again.next_candidates(10).to_a).to eq([older, newer])
    expect(again.send_mode).to eq('sent' => 'sent', 'sent_before' => Date.current.iso8601)
    expect(everyone.next_candidates(10).to_a).to eq([never, older, newer])
  end

  it 'records the narrowing filters and search, and the plain mode' do
    list = query(filter: { status: 'verified', country_code: 'qatar', project_code: '' }, search: 'Ali')

    expect(list.narrowing_filters).to eq('country_code' => 'qatar', 'search' => 'Ali')
    expect(list.send_mode).to eq('sent' => 'not_sent')
    expect(query.narrowing_filters).to eq({})
  end

  it 'paginates and refuses bad parameters' do
    Array.new(3) { candidate_at('verified') }
    list = query(verified.merge(page: { number: 2, size: 2 }))

    expect(list.call.size).to eq(1)
    expect(list.pagination).to eq(page: 2, per_page: 2, total_count: 3, total_pages: 2)
    expect { query(verified.merge(page: { size: 101 })).call }.to raise_error(InvalidQueryParameterError)
    expect { query(verified.merge(page: { number: 'x' })).call }.to raise_error(InvalidQueryParameterError)
    expect { query(verified.merge(sent: 'maybe')).call }.to raise_error(InvalidQueryParameterError)
    expect { query(verified.merge(sent: 'sent', sent_before: 'soon')).summary }
      .to raise_error(an_instance_of(InvalidQueryParameterError).and(having_attributes(field: 'sent_before')))
  end
end
