# frozen_string_literal: true

module SmsContacts
  # Sends one Contact SMS queued by SmsContacts::StartBatch. Only the delivery's
  # id is in the job arguments; the number and values stay in the database. A
  # network-level failure is retried a few times, then the SMS is marked failed.
  class DeliveryJob < ApplicationJob
    queue_as :default

    retry_on DeliveryService::RetryableError, wait: 5.minutes, attempts: 5 do |job, error|
      SmsContactDelivery.where(id: job.arguments.first[:sms_contact_delivery_id], status: 'pending')
                        .update_all(status: 'failed', error_code: error.message, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    def perform(sms_contact_delivery_id:)
      DeliveryService.call(sms_contact_delivery_id:)
    end
  end
end
