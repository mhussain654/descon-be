# frozen_string_literal: true

module Api
  module V1
    # Base class for staff-only API controllers: requires an authenticated staff user and
    # enforces that every action performs Pundit authorization (and scoping for index actions).
    class ProtectedStaffController < BaseController
      before_action :authenticate_current_user!
      after_action :verify_staff_pundit_usage!

      private

      # The signed-in staff member's working campaign, for candidate lists,
      # dashboards and reports (Admin::CampaignSelection).
      def campaign_selection
        @campaign_selection ||= ::Admin::CampaignSelection.new(current_user)
      end

      # The countries or campaigns the signed-in staff member covers, for
      # lookups by id that no policy scope narrows (Access::DataScope).
      def data_scope
        @data_scope ||= ::Access::DataScope.new(current_user)
      end

      # Fails the request if the action didn't call authorize (and, for index actions, policy_scope).
      def verify_staff_pundit_usage!
        verify_authorized
        verify_policy_scoped if action_name == 'index'
      end
    end
  end
end
