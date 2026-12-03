# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Turns the candidate app's notification bell on or off. The switch lives
      # on the App Settings row but has its own permission, so staff can be
      # given notifications without the payment and call switches. Audited.
      class AppNotificationSettingsController < ProtectedStaffController
        def show
          authorize_notifications

          render_success(data: serialized(::AppFeatureSetting.current))
        end

        def update
          authorize_notifications

          render_success(data: serialized(update_setting!))
        end

        private

        def authorize_notifications
          authorize(::AppAnnouncement, policy_class: ::Admin::AppAnnouncementPolicy)
        end

        def update_setting!
          ::AppFeatureSetting.transaction do
            record = ::AppFeatureSetting.lock.find(::AppFeatureSetting.current.id)
            record.update!(in_app_notifications_enabled: requested_state, updated_by: current_user)
            record_audit!(record)
            record
          end
        end

        def requested_state
          value = params.expect(app_notification_setting: [:in_app_enabled])[:in_app_enabled]
          return value if [true, false].include?(value)

          raise ValidationError.new(field: 'app_notification_setting.in_app_enabled')
        end

        def record_audit!(record)
          changes = record.saved_changes.slice('in_app_notifications_enabled')
          return if changes.empty?

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'AppFeatureSetting', entity_id: record.id,
            action_code: 'app_notification_setting_updated', request_id: request.request_id,
            occurred_at: Time.current, metadata: { changes: }
          )
        end

        def serialized(record) = { in_app_enabled: record.in_app_notifications_enabled }
      end
    end
  end
end
