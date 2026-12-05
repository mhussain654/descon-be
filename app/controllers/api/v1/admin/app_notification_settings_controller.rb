# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The candidate app's notification switches: whether notifications are on at
      # all, and where the app shows them (the bell in the page headers, a tab in
      # the bottom bar). They live on the App Settings row but have their own permission, so
      # staff can be given notifications without the payment and call switches.
      # Only what is sent is changed. Audited.
      class AppNotificationSettingsController < ProtectedStaffController
        # API name => column.
        SWITCHES = {
          in_app_enabled: :in_app_notifications_enabled,
          bell_enabled: :notification_bell_enabled,
          tab_enabled: :notification_tab_enabled
        }.freeze

        def show
          authorize_setting(:show?)

          render_success(data: serialized(::AppFeatureSetting.current))
        end

        def update
          authorize_setting(:update?)

          render_success(data: serialized(update_setting!))
        end

        private

        def authorize_setting(action)
          authorize(::AppFeatureSetting, action, policy_class: ::Admin::AppNotificationSettingPolicy)
        end

        def update_setting!
          attributes = requested_attributes
          ::AppFeatureSetting.transaction do
            record = ::AppFeatureSetting.lock.find(::AppFeatureSetting.current.id)
            record.update!(attributes.merge(updated_by: current_user))
            record_audit!(record)
            record
          end
        end

        def requested_attributes
          sent = params.expect(app_notification_setting: SWITCHES.keys)
          sent.to_h.symbolize_keys.to_h { |name, value| [SWITCHES.fetch(name), boolean(name, value)] }
        end

        def boolean(name, value)
          return value if [true, false].include?(value)

          raise ValidationError.new(field: "app_notification_setting.#{name}")
        end

        def record_audit!(record)
          changes = record.saved_changes.slice(*SWITCHES.values.map(&:to_s))
          return if changes.empty?

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'AppFeatureSetting', entity_id: record.id,
            action_code: 'app_notification_setting_updated', request_id: request.request_id,
            occurred_at: Time.current, metadata: { changes: }
          )
        end

        def serialized(record) = SWITCHES.transform_values { |column| record.public_send(column) }
      end
    end
  end
end
