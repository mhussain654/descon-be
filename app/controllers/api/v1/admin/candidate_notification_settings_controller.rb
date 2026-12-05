# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Advanced settings → Notifications: for each automatic notification,
      # whether it goes to the app's list and to the phone, and its wording.
      # Developer-only. Audited.
      class CandidateNotificationSettingsController < ProtectedStaffController
        SWITCHES = %i[in_app_enabled push_enabled].freeze
        TEXTS = ::CandidateNotificationSetting::TEXT_FIELDS.map(&:to_sym).freeze

        def index
          authorize_settings

          saved = policy_scope(::CandidateNotificationSetting,
                               policy_scope_class: ::Admin::ReferenceDataPolicy::ManagedScope).index_by(&:message_code)
          render_success(data: ::CandidateNotifications::Catalog::CODES.map do |code|
            serialized(saved[code] || ::CandidateNotificationSetting.with_defaults(code))
          end)
        end

        def update
          authorize_settings

          render_success(data: serialized(update_setting!))
        end

        private

        def authorize_settings
          authorize(::CandidateNotificationSetting, :manage?, policy_class: ::Admin::ReferenceDataPolicy)
        end

        def message_code
          code = params.expect(:message_code)
          return code if ::CandidateNotifications::Catalog::CODES.include?(code)

          raise ActiveRecord::RecordNotFound
        end

        def update_setting!
          code = message_code
          attributes = requested_attributes
          ::CandidateNotificationSetting.transaction do
            record = ::CandidateNotificationSetting.lock.find(::CandidateNotificationSetting.row_for(code).id)
            record.update!(attributes.merge(updated_by: current_user))
            record_audit!(record)
            record
          end
        end

        # Only the fields sent are changed; a blank text goes back to the built-in wording.
        def requested_attributes
          sent = params.expect(candidate_notification_setting: [*SWITCHES, *TEXTS])
          sent.to_h.symbolize_keys.to_h do |name, value|
            [name, SWITCHES.include?(name) ? boolean(name, value) : value]
          end
        end

        def boolean(name, value)
          return value if [true, false].include?(value)

          raise ValidationError.new(field: "candidate_notification_setting.#{name}")
        end

        def record_audit!(record)
          changes = record.saved_changes.slice(*SWITCHES.map(&:to_s), *::CandidateNotificationSetting::TEXT_FIELDS)
          return if changes.empty?

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'CandidateNotificationSetting', entity_id: record.id,
            action_code: 'candidate_notification_setting_updated', request_id: request.request_id,
            occurred_at: Time.current, metadata: { message_code: record.message_code, changes: }
          )
        end

        def serialized(record)
          ::Admin::CandidateNotificationSettingSerializer.new(record).as_json
        end
      end
    end
  end
end
