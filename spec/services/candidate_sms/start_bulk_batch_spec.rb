# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateSms::StartBulkBatch do
  include ActiveJob::TestHelper

  let(:actor) { create(:user, role: 'developer') }

  before do
    create(:sms_template, message_code: 'registered', template_id_en: '20001', template_id_ur: '20002')
    create(:sms_template, message_code: 'kit_reminder', custom: true, name_en: 'Kit reminder', enabled: false,
                          custom_variables: %w[name country], template_id_en: '22001')
  end

  def verified_query(message_code = 'registered', **params)
    Admin::BulkSms::EligibleCandidatesQuery.new(
      scope: Candidate.all, message_code:,
      params: ActionController::Parameters.new({ filter: { status: 'verified' } }.merge(params))
    )
  end

  def start(message_code = 'registered', limit: 10, query: verified_query(message_code))
    described_class.call(actor:, message_code:, query:, limit:)
  end

  it 'records the batch with one waiting SMS per candidate and queues them 3 seconds apart' do
    freeze_time
    first, = candidate_at('verified', full_name: 'Ali Khan')
    second, = candidate_at('verified', full_name: 'Bilal Ahmed')

    batch = start

    expect(batch).to have_attributes(message_code: 'registered', workflow_stage_code: 'verified', selected_count: 2,
                                     send_interval_seconds: 3, sends_until: 3.seconds.from_now,
                                     filters: { 'sent' => 'not_sent' })
    expect(batch.deliveries.order(:id).map(&:candidate)).to eq([first, second])
    expect(batch.deliveries).to all(have_attributes(status: 'pending', sent_by: actor, locale: 'en'))
    expect(enqueued_jobs.map { |job| Time.zone.at(job[:at]) }).to eq([Time.current, 3.seconds.from_now])
  end

  it 'fills the name and country a custom message uses, in the template language there is' do
    candidate, assignment = candidate_at('verified', full_name: 'Ali Khan', preferred_locale: 'ur')

    delivery = start('kit_reminder').deliveries.sole

    expect(delivery).to have_attributes(candidate:, locale: 'en',
                                        variables: { 'name' => 'Ali Khan', 'country' => assignment.country.name_en })
  end

  it 'uses the candidate\'s own language when the message has it' do
    candidate_at('verified', preferred_locale: 'ur')

    expect(start.deliveries.sole.locale).to eq('ur')
  end

  it 'queues a new batch behind one still sending, so the rate never doubles' do
    freeze_time
    create(:bulk_sms_batch, sends_until: 1.minute.from_now)
    candidate_at('verified')

    start

    expect(Time.zone.at(enqueued_jobs.sole[:at])).to eq(1.minute.from_now + 3.seconds)
  end

  it 'takes no one twice: a second batch goes on with the rest' do
    Array.new(3) { candidate_at('verified') }

    expect(start(limit: 2).selected_count).to eq(2)
    expect(start(limit: 2).selected_count).to eq(1)
    expect { start(limit: 2) }.to raise_error(BulkSmsNothingToSendError)
  end

  it 'refuses a message the system cannot fill on its own, or with no template' do
    create(:sms_template, message_code: 'medical_appointment', template_id_en: '20003')
    create(:sms_template, message_code: 'fee_pending', template_id_en: nil)
    candidate_at('verified')

    %w[medical_appointment fee_pending otp nope].each do |code|
      expect { start(code, query: verified_query) }
        .to raise_error(an_instance_of(ValidationError).and(having_attributes(field: 'bulk_sms.message_code')))
    end
    expect(BulkSmsBatch.count).to eq(0)
  end

  it 'refuses a limit outside 1 to 500' do
    [0, 501].each do |limit|
      expect { start(limit:) }
        .to raise_error(an_instance_of(ValidationError).and(having_attributes(field: 'bulk_sms.limit')))
    end
  end

  it 'lists only the messages a bulk SMS can send' do
    create(:sms_template, message_code: 'medical_appointment', template_id_en: '20003')

    expect(described_class.sendable_templates.map(&:message_code)).to contain_exactly('registered', 'kit_reminder')
  end
end
