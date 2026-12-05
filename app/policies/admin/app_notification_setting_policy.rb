# frozen_string_literal: true

module Admin
  # Reading the switches is needed by staff who send app messages, so the compose
  # screen can explain when notifications are off. Changing them is a separate,
  # narrowly grantable permission.
  class AppNotificationSettingPolicy < ApplicationPolicy
    def show?
      permission_granted?('manage_app_notifications') ||
        permission_granted?('manage_app_notification_settings')
    end

    def update? = permission_granted?('manage_app_notification_settings')
  end
end
