# frozen_string_literal: true

module Admin
  # Candidate campaigns: every active staff member may list them (to pick a
  # working campaign on their profile); creating one takes the Campaigns module
  # at write.
  class CampaignPolicy < ApplicationPolicy
    def index? = staff_authenticated?

    def create? = permission_granted?('create_campaigns')

    class Scope < Scope
      def resolve
        staff_authenticated? ? data_scope.campaigns(scope.all) : scope.none
      end
    end
  end
end
