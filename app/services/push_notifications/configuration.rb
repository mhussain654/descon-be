# frozen_string_literal: true

module PushNotifications
  # Push goes out through Amazon SNS to one Android platform application. Without
  # its ARN (development, tests, a server not set up yet) nothing is sent.
  module Configuration
    module_function

    def platform_application_arn = ENV['SNS_ANDROID_PLATFORM_APPLICATION_ARN'].to_s.strip.presence

    # arn:aws:sns:<region>:<account>:app/GCM/<name>
    def region = platform_application_arn.to_s.split(':')[3]

    def configured? = region.present?

    # Whether a new notification should also be pushed: the server is set up and
    # staff have notifications switched on (the same switch as the in-app list).
    def enabled? = configured? && AppFeatureSetting.current.in_app_notifications_enabled
  end
end
