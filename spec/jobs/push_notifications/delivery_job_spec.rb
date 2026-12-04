# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PushNotifications::DeliveryJob do
  include ActiveJob::TestHelper

  it 'delivers the notification' do
    allow(PushNotifications::DeliveryService).to receive(:call)

    described_class.perform_now(candidate_notification_id: 7)

    expect(PushNotifications::DeliveryService).to have_received(:call).with(candidate_notification_id: 7)
  end

  it 'tries again later when SNS is busy or unreachable' do
    allow(PushNotifications::DeliveryService).to receive(:call)
      .and_raise(PushNotifications::DeliveryService::RetryableError, 'Throttled')

    expect { described_class.perform_now(candidate_notification_id: 7) }
      .to have_enqueued_job(described_class).with(candidate_notification_id: 7)
  end

  it 'gives up quietly after five attempts, logging only the notification id' do
    allow(PushNotifications::DeliveryService).to receive(:call)
      .and_raise(PushNotifications::DeliveryService::RetryableError, 'Throttled')
    allow(Rails.logger).to receive(:warn)

    perform_enqueued_jobs { described_class.perform_later(candidate_notification_id: 7) }

    expect(PushNotifications::DeliveryService).to have_received(:call).exactly(5).times
    expect(Rails.logger).to have_received(:warn).with(/Push given up: Throttled .*candidate_notification_id.*7/)
  end
end
