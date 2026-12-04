# frozen_string_literal: true

module PushNotifications
  # Saves the phone's push token for an app session. One entry per phone and per
  # session: a token already saved (another sign-in, even another candidate on a
  # shared phone) moves here, and the session's older token is dropped.
  class RegisterDevice < ApplicationService
    def initialize(session:, token: nil, platform: nil, locale: nil)
      @session = session
      @token = token.to_s.strip
      @platform = platform.to_s
      # An older app sends none; a language we have no wording for counts as none.
      @locale = locale.to_s.presence_in(Candidate::PREFERRED_LOCALES)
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
      device.update!(candidate_session: @session, platform: @platform, locale: @locale)
    end
  end
end
