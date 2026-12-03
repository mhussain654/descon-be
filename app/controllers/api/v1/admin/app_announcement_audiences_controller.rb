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

          render_success(data: { recipient_count: audience(params.expect(audience: AUDIENCE_PARAMS)).recipients.size })
        end
      end
    end
  end
end
