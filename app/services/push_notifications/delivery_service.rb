# frozen_string_literal: true

module PushNotifications
  # Pushes one notification to the candidate's signed-in phones, in the language
  # each app is shown in and with the same words as its list. Sent once: a repeated
  # job does nothing. Nothing is sent when staff have switched notifications off,
  # the candidate is inactive, or they have already read it.
  class DeliveryService < ApplicationService
    class RetryableError < StandardError; end

    # A staff-written message may have no title.
    DEFAULT_TITLE = 'MPS Connect'

    def initialize(candidate_notification_id:, gateway: SnsGateway.new)
      @notification_id = candidate_notification_id
      @gateway = gateway
    end

    def call
      CandidateNotification.transaction do
        notification = CandidateNotification.lock.find_by(id: @notification_id)
        next unless sendable?(notification)

        deliver(notification)
        notification.update!(pushed_at: Time.current)
      end
    end

    private

    def sendable?(notification)
      notification.present? && notification.pushed_at.nil? && !notification.read? &&
        Configuration.enabled? && notification.candidate.active?
    end

    def deliver(notification)
      devices = CandidatePushDevice.reachable_for(notification.candidate)
      # A phone whose platform the server has no SNS application for is skipped.
      devices.where(platform: Configuration.configured_platforms).find_each do |device|
        send_to(device, notification, content_for(notification, device))
      end
    end

    # A phone that has not said which language its app is in gets the candidate's saved one.
    def content_for(notification, device)
      locale = device.locale.presence || CandidateSms::ScheduleDelivery.locale_for(notification.candidate)
      content = CandidateNotifications::Content.call(notification:, locale:)
      { title: content[:title].presence || DEFAULT_TITLE, body: content[:body] }
    end

    def send_to(device, notification, content)
      @gateway.deliver(device, **content,
                       data: { notification_id: notification.public_id, target: notification.target })
    rescue SnsGateway::DeadDevice
      device.destroy!
    rescue SnsGateway::Unavailable => e
      raise RetryableError, e.message
    rescue SnsGateway::Rejected => e
      # A setup problem (permissions, credentials): retrying would not help, so it is reported.
      Rails.logger.error("Push not sent: #{e.message} candidate_notification_id=#{notification.id}")
      Sentry.capture_message("Push notification rejected by SNS: #{e.message}", level: :error)
    end
  end
end
