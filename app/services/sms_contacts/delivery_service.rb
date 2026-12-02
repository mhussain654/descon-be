# frozen_string_literal: true

module SmsContacts
  # Sends one queued Contact SMS through Sms::SendMessage and records the
  # outcome, the same way CandidateSms::DeliveryService does for candidates:
  # only a pending delivery is sent (a repeated job never sends twice), a
  # message whose template is not set up is skipped, and a network-level
  # failure raises RetryableError for DeliveryJob to retry.
  class DeliveryService < ApplicationService
    RetryableError = CandidateSms::DeliveryService::RetryableError
    RETRYABLE_ERROR_CODES = CandidateSms::DeliveryService::RETRYABLE_ERROR_CODES

    def initialize(sms_contact_delivery_id:)
      @delivery_id = sms_contact_delivery_id
    end

    def call
      SmsContactDelivery.transaction do
        delivery = SmsContactDelivery.lock.find_by(id: @delivery_id)
        next if delivery.blank? || !delivery.pending?

        record_result!(delivery, send_message(delivery))
      end
    end

    private

    def send_message(delivery)
      Sms::SendMessage.call(
        to: delivery.sms_contact.mobile_number, template: delivery.message_code, locale: delivery.locale,
        variables: delivery.variables.slice(*SmsTemplate.variables_for(delivery.message_code)),
        sender: StartBatch::SENDER
      )
    end

    def record_result!(delivery, result)
      if result.success?
        delivery.update!(status: 'sent', provider_reference: result.provider_reference, sent_at: Time.current)
      elsif result.error_code == 'not_configured'
        delivery.update!(status: 'skipped', error_code: result.error_code)
      elsif RETRYABLE_ERROR_CODES.include?(result.error_code)
        raise RetryableError, result.error_code
      else
        delivery.update!(status: 'failed', error_code: result.error_code)
      end
    end
  end
end
