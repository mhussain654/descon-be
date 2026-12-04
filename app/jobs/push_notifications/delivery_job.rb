# frozen_string_literal: true

module PushNotifications
  # Pushes one notification (DeliveryService). Only its id is in the job
  # arguments. When SNS cannot be reached it tries a few times, then gives up:
  # the notification stays in the candidate's in-app list.
  class DeliveryJob < ApplicationJob
    queue_as :default

    retry_on DeliveryService::RetryableError, wait: 2.minutes, attempts: 5 do |job, error|
      Rails.logger.warn("Push given up: #{error.message} #{job.arguments.first}")
    end

    def perform(candidate_notification_id:)
      DeliveryService.call(candidate_notification_id:)
    end
  end
end
