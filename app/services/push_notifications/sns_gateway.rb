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

    # Apple's sound for an arriving notification, so iPhones alert like Android does.
    IOS_SOUND = 'default'

    # `client` replaces the SNS client for every platform (tests).
    def initialize(client: nil)
      @client = client
      @clients = {}
    end

    # Sends `title` and `body` to the device, making its SNS endpoint first if needed.
    def deliver(device, title:, body:, data:)
      translate_errors do
        endpoint = device.endpoint_arn.presence || create_endpoint!(device)
        client_for(device).publish(target_arn: endpoint, message_structure: 'json',
                                   message: message(title:, body:, data:))
      end
    end

    private

    # Each platform application may be in its own region.
    def client_for(device)
      return @client if @client

      region = Configuration.region(device.platform)
      @clients[region] ||= Aws::SNS::Client.new(region:, http_open_timeout: TIMEOUT_SECONDS,
                                                http_read_timeout: TIMEOUT_SECONDS)
    end

    def create_endpoint!(device)
      application = Configuration.platform_application_arn(device.platform)
      arn = client_for(device).create_platform_endpoint(platform_application_arn: application,
                                                        token: device.token).endpoint_arn
      enable(device, arn)
      device.update!(endpoint_arn: arn)
      arn
    end

    # SNS keeps an endpoint it once disabled; a phone registering again switches it back on.
    # Best effort: a server role without this permission still sends to new endpoints.
    def enable(device, arn)
      client_for(device).set_endpoint_attributes(endpoint_arn: arn, attributes: { 'Enabled' => 'true' })
    rescue Aws::SNS::Errors::ServiceError => e
      Rails.logger.warn("Push endpoint not re-enabled: #{e.class.name}")
    end

    # One message for every kind of phone, wrapped the way SNS expects it: SNS
    # picks the part for the endpoint's platform. Android gets the Firebase HTTP
    # v1 format. iPhones get Apple's format, with the data under `body`, which is
    # where the app's notifications library reads a remote notification's data
    # from. APNS is the TestFlight and App Store app; APNS_SANDBOX a development build.
    def message(title:, body:, data:)
      android = { priority: 'HIGH', notification: { channel_id: ANDROID_CHANNEL } }
      fcm = { fcmV1Message: { message: { notification: { title:, body: }, data:, android: } } }
      apns = { aps: { alert: { title:, body: }, sound: IOS_SOUND }, body: data }.to_json
      { default: body, GCM: fcm.to_json, APNS: apns, APNS_SANDBOX: apns }.to_json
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
