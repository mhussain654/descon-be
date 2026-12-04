# frozen_string_literal: true

module PushNotifications
  # Saves the phone's push token for an app session. One entry per phone and per
  # session: a token already saved (another sign-in, even another candidate on a
  # shared phone) moves here, and the session's older token is dropped.
  class RegisterDevice < ApplicationService
    def initialize(session:, token: nil, platform: nil)
      @session = session
      @token = token.to_s.strip
      @platform = platform.to_s
    end

    def call
      CandidatePushDevice.transaction do
        CandidatePushDevice.where(candidate_session: @session).where.not(token: @token).delete_all
        save_device!
      end
    rescue ActiveRecord::RecordNotUnique
      retry # the same phone registering twice at once
    end

    private

    def save_device!
      device = CandidatePushDevice.lock.find_or_initialize_by(token: @token)
      # A phone that moves to another session gets its SNS endpoint re-enabled on the next push.
      device.endpoint_arn = nil if device.candidate_session_id != @session.id
      device.update!(candidate_session: @session, platform: @platform)
    end
  end
end
