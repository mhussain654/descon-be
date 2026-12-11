# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PushNotifications::DeliveryService do
  include ActiveJob::TestHelper

  let(:arn) { 'arn:aws:sns:ap-southeast-1:123456789012:app/GCM/test-android' }
  let(:candidate) { create(:candidate, preferred_locale: 'ur') }
  let(:assignment) { create(:candidate_assignment, candidate:) }
  let(:client) { Aws::SNS::Client.new(region: 'ap-southeast-1', stub_responses: true) }
  let(:gateway) { PushNotifications::SnsGateway.new(client:) }

  around { |example| with_env('SNS_ANDROID_PLATFORM_APPLICATION_ARN' => arn) { example.run } }

  before do
    AppFeatureSetting.current.update!(in_app_notifications_enabled: true)
    client.stub_responses(:create_platform_endpoint, endpoint_arn: "#{arn}/endpoint-1")
  end

  def phone(token: 'token-1', owner: candidate, revoked: false, expired: false, platform: 'android')
    session = create(:candidate_session, candidate: owner, revoked_at: (Time.current if revoked))
    create(:candidate_refresh_token, candidate_session: session,
                                     **(expired ? { expires_at: 1.minute.ago } : {}))
    CandidatePushDevice.create!(candidate_session: session, token:, platform:)
  end

  def notification(message_code: 'verified', key: SecureRandom.uuid)
    CandidateNotifications::Record.call(assignment:, message_code:, dedupe_key: key)
    CandidateNotification.find_by!(dedupe_key: key)
  end

  def deliver(record) = described_class.call(candidate_notification_id: record.id, gateway:)

  def published
    client.api_requests.select { |request| request[:operation_name] == :publish }.pluck(:params)
  end

  describe 'queueing' do
    it 'queues one push for a new notification, and none when the event is recorded again' do
      expect { 2.times { notification_once('same-event') } }
        .to have_enqueued_job(PushNotifications::DeliveryJob).exactly(:once)
    end

    it 'queues nothing while staff have notifications switched off' do
      AppFeatureSetting.current.update!(in_app_notifications_enabled: false)

      expect { notification }.not_to have_enqueued_job(PushNotifications::DeliveryJob)
    end

    it 'queues nothing on a server without push set up' do
      with_env('SNS_ANDROID_PLATFORM_APPLICATION_ARN' => '') do
        expect { notification }.not_to have_enqueued_job(PushNotifications::DeliveryJob)
      end
    end

    def notification_once(key)
      CandidateNotifications::Record.call(assignment:, message_code: 'verified', dedupe_key: key)
    end
  end

  it 'sends the in-app words in the candidate’s language, once, with where to open' do
    device = phone
    record = notification

    2.times { deliver(record) }

    expect(published.size).to eq(1)
    expect(published.first[:target_arn]).to eq("#{arn}/endpoint-1")
    message = JSON.parse(JSON.parse(published.first[:message]).fetch('GCM')).dig('fcmV1Message', 'message')
    words = CandidateNotifications::Content.call(notification: record, locale: 'ur')
    expect(message['notification']).to eq('title' => words[:title], 'body' => words[:body])
    expect(message['data']).to eq('notification_id' => record.public_id, 'target' => 'status')
    expect(device.reload.endpoint_arn).to eq("#{arn}/endpoint-1")
    expect(record.reload.pushed_at).to be_present
  end

  context 'with an iPhone' do
    def ios_arn = 'arn:aws:sns:ap-southeast-1:123456789012:app/APNS/test-ios'

    def endpoint_requests
      client.api_requests.select { |request| request[:operation_name] == :create_platform_endpoint }.pluck(:params)
    end

    it 'sends Apple’s format through the iPhone application, with the data where the app reads it' do
      with_env('SNS_IOS_PLATFORM_APPLICATION_ARN' => ios_arn) do
        phone(platform: 'ios')
        record = notification

        deliver(record)

        expect(endpoint_requests.first[:platform_application_arn]).to eq(ios_arn)
        apns = JSON.parse(JSON.parse(published.first[:message]).fetch('APNS'))
        words = CandidateNotifications::Content.call(notification: record, locale: 'ur')
        expect(apns['aps']).to eq('alert' => { 'title' => words[:title], 'body' => words[:body] }, 'sound' => 'default')
        expect(apns['body']).to eq('notification_id' => record.public_id, 'target' => 'status')
      end
    end

    it 'sends nothing to an iPhone on a server without the iPhone application, and still to Android' do
      phone(platform: 'ios')
      phone(token: 'token-2', platform: 'android')

      deliver(notification)

      expect(endpoint_requests.pluck(:platform_application_arn)).to eq([arn])
      expect(published.size).to eq(1)
    end

    it 'still queues pushes on a server with only the iPhone application' do
      with_env('SNS_ANDROID_PLATFORM_APPLICATION_ARN' => '', 'SNS_IOS_PLATFORM_APPLICATION_ARN' => ios_arn) do
        expect { notification }.to have_enqueued_job(PushNotifications::DeliveryJob)
      end
    end
  end

  it 'uses the language each phone’s app is shown in over the saved one' do
    phone.update!(locale: 'en')
    record = notification

    deliver(record)

    words = CandidateNotifications::Content.call(notification: record, locale: 'en')
    expect(published.first[:message]).to include(words[:title])
  end

  it 'skips signed-out and expired sessions and other candidates’ phones' do
    phone(token: 'signed-out', revoked: true)
    phone(token: 'expired', expired: true)
    phone(token: 'someone-else', owner: create(:candidate))

    deliver(notification)

    expect(published).to be_empty
  end

  it 'sends nothing for a notification already read, or after the switch is turned off' do
    phone
    read = notification
    read.mark_read!
    deliver(read)

    unsent = notification
    AppFeatureSetting.current.update!(in_app_notifications_enabled: false)
    deliver(unsent)

    expect(published).to be_empty
  end

  it 'sends a staff message without a title under the app name' do
    phone
    record = notification
    record.update!(message_code: 'announcement', variables: { 'body' => { 'en' => 'Office closed', 'ur' => 'بند' } })

    deliver(record)

    expect(published.first[:message]).to include(described_class::DEFAULT_TITLE)
  end

  it 'forgets a phone that can no longer be reached' do
    phone
    client.stub_responses(:publish, 'EndpointDisabled')

    deliver(notification)

    expect(CandidatePushDevice.count).to eq(0)
  end

  it 'asks for a retry when SNS is busy, leaving the notification unsent' do
    phone
    record = notification
    client.stub_responses(:publish, 'Throttled')

    expect { deliver(record) }.to raise_error(described_class::RetryableError)
    expect(record.reload.pushed_at).to be_nil
  end

  it 'reports a setup problem without retrying' do
    phone
    client.stub_responses(:publish, 'AuthorizationError')
    allow(Sentry).to receive(:capture_message)

    expect { deliver(notification) }.not_to raise_error
    expect(Sentry).to have_received(:capture_message).with(/AuthorizationError/, level: :error)
  end

  it 'still sends when the server may not re-enable endpoints' do
    phone
    client.stub_responses(:set_endpoint_attributes, 'AuthorizationError')

    deliver(notification)

    expect(published.size).to eq(1)
  end

  it 'queues a push for each recipient of a staff message' do
    announcement_audience = instance_double(Admin::AppAnnouncements::AudienceQuery,
                                            recipients: [[candidate.id, assignment.id]], filters: {},
                                            single_candidate?: false)
    content = { title_en: 'Notice', body_en: 'Office closed' }

    expect do
      AppAnnouncements::Send.call(actor: create(:user, role: 'developer'), content:,
                                  audience: announcement_audience, request_id: 'request-1')
    end.to have_enqueued_job(PushNotifications::DeliveryJob).exactly(:once)
  end
end
