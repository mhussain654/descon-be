# frozen_string_literal: true

module PushNotifications
  # The Amazon SNS calls: an endpoint for a phone's token, and one message to it.
  # Raises DeadDevice when the phone can no longer be reached (the app was
  # removed, or the token is not valid) and Unavailable when it is worth trying
  # again. Nothing here logs the token.
  class SnsGateway
    class DeadDevice < StandardError; end
    class Unavailable < StandardError; end
    class Rejected < StandardError; end

    TIMEOUT_SECONDS = 10
    ANDROID_CHANNEL = 'default'

    def initialize(client: nil)
      @client = client
    end

    # Sends `title` and `body` to the device, making its SNS endpoint first if needed.
    def deliver(device, title:, body:, data:)
      translate_errors do
        endpoint = device.endpoint_arn.presence || create_endpoint!(device)
        client.publish(target_arn: endpoint, message_structure: 'json', message: message(title:, body:, data:))
      end
    end

    private

    def client
      @client ||= Aws::SNS::Client.new(region: Configuration.region, http_open_timeout: TIMEOUT_SECONDS,
                                       http_read_timeout: TIMEOUT_SECONDS)
    end

    def create_endpoint!(device)
      arn = client.create_platform_endpoint(platform_application_arn: Configuration.platform_application_arn,
                                            token: device.token).endpoint_arn
      enable(arn)
      device.update!(endpoint_arn: arn)
      arn
    end

    # SNS keeps an endpoint it once disabled; a phone registering again switches it back on.
    # Best effort: a server role without this permission still sends to new endpoints.
    def enable(arn)
      client.set_endpoint_attributes(endpoint_arn: arn, attributes: { 'Enabled' => 'true' })
    rescue Aws::SNS::Errors::ServiceError => e
      Rails.logger.warn("Push endpoint not re-enabled: #{e.class.name}")
    end

    # Firebase HTTP v1 format, wrapped the way SNS expects it.
    def message(title:, body:, data:)
      android = { priority: 'HIGH', notification: { channel_id: ANDROID_CHANNEL } }
      fcm = { fcmV1Message: { message: { notification: { title:, body: }, data:, android: } } }
      { default: body, GCM: fcm.to_json }.to_json
    end

    def translate_errors
      yield
    rescue Aws::SNS::Errors::EndpointDisabled, Aws::SNS::Errors::InvalidParameter, Aws::SNS::Errors::NotFound => e
      raise DeadDevice, e.class.name
    rescue Aws::SNS::Errors::Throttled, Aws::SNS::Errors::InternalError, Seahorse::Client::NetworkingError => e
      raise Unavailable, e.class.name
    rescue Aws::Errors::ServiceError, Aws::Errors::MissingCredentialsError => e
      raise Rejected, e.class.name
    end
  end
end
