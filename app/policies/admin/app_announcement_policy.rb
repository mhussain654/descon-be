# frozen_string_literal: true

module Admin
  # Staff-written app messages. The switches have a separate settings policy so
  # message access can be granted without allowing configuration changes.
  class AppAnnouncementPolicy < ApplicationPolicy
    def index? = allowed?
    def create? = allowed?
    def show? = allowed?
    def update? = allowed?

    private

    def allowed? = permission_granted?('manage_app_notifications')

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('manage_app_notifications')

        Admin::CampaignSelection.new(user).apply_to_campaign_records(scope, owner: :created_by)
      end
    end
  end
end
