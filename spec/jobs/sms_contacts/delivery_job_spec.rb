# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SmsContacts::DeliveryJob do
  include ActiveJob::TestHelper

  let(:developer) { create(:user, role: 'developer') }
  let(:contact) do
    SmsContact.create!(mobile_number: '+923001112222', full_name: 'Ali', created_by: developer)
  end
  let(:batch) do
    BulkSmsBatch.create!(created_by: developer, audience: 'contacts', message_code: 'registered', requested_limit: 1,
                         selected_count: 1, send_interval_seconds: 3, sends_until: Time.current)
  end
  let(:delivery) do
    SmsContactDelivery.create!(sms_contact: contact, bulk_sms_batch: batch, sent_by: developer,
                               message_code: 'registered', locale: 'ur', dedupe_key: "contact_sms:#{SecureRandom.uuid}")
  end

  def stub_send(**result)
    allow(Sms::SendMessage).to receive(:call).and_return(Sms::DeliveryResult.new(**result))
  end

  it 'texts the contact from the brand name and records the send.pk reference' do
    stub_send(success: true, provider_reference: '9001')

    described_class.perform_now(sms_contact_delivery_id: delivery.id)

    expect(delivery.reload).to have_attributes(status: 'sent', provider_reference: '9001')
    expect(Sms::SendMessage).to have_received(:call)
      .with(hash_including(to: '+923001112222', template: 'registered', locale: 'ur', sender: 'masking'))
  end

  it 'never sends a delivery twice' do
    stub_send(success: true, provider_reference: '9001')
    delivery.update!(status: 'sent')

    described_class.perform_now(sms_contact_delivery_id: delivery.id)

    expect(Sms::SendMessage).not_to have_received(:call)
  end

  it 'skips a message whose template is not set up, and fails on a send.pk refusal' do
    stub_send(success: false, error_code: 'not_configured')
    described_class.perform_now(sms_contact_delivery_id: delivery.id)
    expect(delivery.reload).to have_attributes(status: 'skipped', error_code: 'not_configured')

    delivery.update!(status: 'pending', error_code: nil)
    stub_send(success: false, error_code: 'invalid_number')
    described_class.perform_now(sms_contact_delivery_id: delivery.id)
    expect(delivery.reload).to have_attributes(status: 'failed', error_code: 'invalid_number')
  end

  it 'retries a network failure and marks the SMS failed once the retries run out' do
    stub_send(success: false, error_code: 'timeout')

    perform_enqueued_jobs { described_class.perform_later(sms_contact_delivery_id: delivery.id) }

    expect(Sms::SendMessage).to have_received(:call).exactly(5).times
    expect(delivery.reload).to have_attributes(status: 'failed', error_code: 'timeout')
  end
end
