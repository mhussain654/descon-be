# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateNotifications::Record do
  let(:candidate) { create(:candidate) }
  let(:assignment) { create(:candidate_assignment, candidate:) }

  def record(message_code: 'qvc_appointment', dedupe_key: 'qvc_appointment:1', variables: { date: '04-11-2026' })
    described_class.call(assignment:, message_code:, dedupe_key:, variables:)
  end

  it 'adds an unread notification for the candidate' do
    record

    expect(CandidateNotification.sole).to have_attributes(
      candidate:, candidate_assignment: assignment, message_code: 'qvc_appointment', read_at: nil,
      variables: { 'date' => '04-11-2026' }
    )
    expect(CandidateNotification.sole.public_id).to be_present
  end

  it 'lists the same event once, without breaking the surrounding transaction' do
    ActiveRecord::Base.transaction do
      2.times { record }
      expect(Candidate.count).to be_positive
    end

    expect(CandidateNotification.count).to eq(1)
  end

  it 'records nothing for a message without in-app wording' do
    record(message_code: 'kit_reminder')

    expect(CandidateNotification.count).to eq(0)
  end

  it 'records nothing for a notification that is off until a developer switches it on' do
    record(message_code: 'documents_submitted')

    expect(CandidateNotification.count).to eq(0)

    switch_on_notifications!('documents_submitted')
    record(message_code: 'documents_submitted')

    expect(CandidateNotification.sole.listed).to be(true)
  end

  describe 'as a developer set it' do
    before { allow(PushNotifications::Configuration).to receive(:enabled?).and_return(true) }

    def set(in_app:, push:)
      CandidateNotificationSetting.row_for('qvc_appointment').update!(in_app_enabled: in_app, push_enabled: push)
    end

    it 'lists and pushes when both are on' do
      set(in_app: true, push: true)

      expect { record }.to have_enqueued_job(PushNotifications::DeliveryJob)
      expect(CandidateNotification.sole.listed).to be(true)
    end

    it 'only lists when push is off' do
      set(in_app: true, push: false)

      expect { record }.not_to have_enqueued_job(PushNotifications::DeliveryJob)
      expect(CandidateNotification.listed.count).to eq(1)
    end

    it 'pushes without listing when the list is off' do
      set(in_app: false, push: true)

      expect { record }.to have_enqueued_job(PushNotifications::DeliveryJob)
      expect(CandidateNotification.sole.listed).to be(false)
    end

    it 'does nothing when both are off' do
      set(in_app: false, push: false)

      expect { record }.not_to have_enqueued_job(PushNotifications::DeliveryJob)
      expect(CandidateNotification.count).to eq(0)
    end
  end

  it 'records nothing for an inactive candidate' do
    candidate.update!(active: false)

    record

    expect(CandidateNotification.count).to eq(0)
  end

  describe 'through CandidateSms::ScheduleDelivery' do
    def schedule
      CandidateSms::ScheduleDelivery.call(
        assignment:, message_code: 'document_rejected', dedupe_key: 'document_rejected:1',
        variables: { document: 'CNIC' }, translations: { document: { 'en' => 'CNIC', 'ur' => 'شناختی کارڈ' } }
      )
    end

    it 'records the notification even when the SMS is switched off' do
      AppFeatureSetting.current.update!(progress_sms_enabled: false)

      schedule

      expect(CandidateSmsDelivery.sole.status).to eq('skipped')
      expect(CandidateNotification.sole.variables['document']).to eq('en' => 'CNIC', 'ur' => 'شناختی کارڈ')
      expect(CandidateSmsDelivery.sole.variables['document']).to eq('CNIC')
    end

    it 'lists a repeated event once' do
      2.times { schedule }

      expect(CandidateNotification.count).to eq(1)
    end
  end
end
