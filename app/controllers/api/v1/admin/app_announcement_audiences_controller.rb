# frozen_string_literal: true

module Api
  module V1
    module Admin
      # How many candidates a message would reach, asked before sending it. A
      # POST so that a CNIC never travels in a URL.
      class AppAnnouncementAudiencesController < ProtectedStaffController
        include AppAnnouncementAudience

        def create
          authorize(::AppAnnouncement, :create?, policy_class: ::Admin::AppAnnouncementPolicy)

          render_success(data: { recipient_count: audience(audience_params).recipients.size })
        end

        private

        # Everyone, with no country or stage, arrives as an empty object, which `expect` calls missing.
        def audience_params
          given = params[:audience]
          return {} if given.is_a?(ActionController::Parameters) && given.empty?

          params.expect(audience: AUDIENCE_PARAMS)
        end
      end
    end
  end
end
