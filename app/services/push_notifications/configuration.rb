# frozen_string_literal: true

module PushNotifications
  # Push goes out through Amazon SNS: one platform application for Android
  # (Firebase) and one for iPhone (Apple's APNs). A phone whose platform has no
  # ARN set (development, tests, a server not set up yet) is sent nothing.
  module Configuration
    module_function

    ARN_VARIABLES = {
      'android' => 'SNS_ANDROID_PLATFORM_APPLICATION_ARN',
      'ios' => 'SNS_IOS_PLATFORM_APPLICATION_ARN'
    }.freeze

    def platform_application_arn(platform)
      variable = ARN_VARIABLES[platform.to_s]
      ENV[variable].to_s.strip.presence if variable
    end

    # arn:aws:sns:<region>:<account>:app/GCM/<name> (or app/APNS/<name>)
    def region(platform) = platform_application_arn(platform).to_s.split(':')[3].presence

    def configured_for?(platform) = region(platform).present?

    def configured_platforms = ARN_VARIABLES.keys.select { |platform| configured_for?(platform) }

    def configured? = configured_platforms.any?

    # Whether a new notification should also be pushed: the server is set up and
    # staff have notifications switched on (the same switch as the in-app list).
    def enabled? = configured? && AppFeatureSetting.current.in_app_notifications_enabled
  end
end
