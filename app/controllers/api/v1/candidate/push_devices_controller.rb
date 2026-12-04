# frozen_string_literal: true

module Api
  module V1
    module Candidate
      # The phone the candidate is signed in on, for push notifications. It is tied
      # to this app session, so signing out stops its pushes. Registering a token
      # again (a new sign-in on the same phone) moves it to the new session.
      class PushDevicesController < ProtectedController
        def update
          authorize current_candidate, policy_class: ::Candidates::PushDevicePolicy

          ::PushNotifications::RegisterDevice.call(session: current_candidate_session, **device_params)
          head :no_content
        end

        private

        def device_params = params.expect(push_device: %i[token platform locale]).to_h.symbolize_keys
      end
    end
  end
end
