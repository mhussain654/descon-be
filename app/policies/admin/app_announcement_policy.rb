# frozen_string_literal: true

module Admin
  # The admin Notifications page: the app's notification switch and the messages
  # staff send to the app -- all the developer-only `manage_app_notifications`
  # permission, since one click reaches every candidate.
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

        scope.all
      end
    end
  end
end
