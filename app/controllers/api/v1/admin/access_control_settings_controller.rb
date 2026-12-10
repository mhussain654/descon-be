# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Changes the access rules (cascade removal, minimum active Super Users)
      # from the developer's access control page. Every change is audited.
      class AccessControlSettingsController < ProtectedStaffController
        FIELDS = %w[cascade_removal min_active_super_users].freeze

        def update
          authorize :access_control, :update?, policy_class: ::Admin::AccessControlPolicy
          update_setting!
          render_success(data: ::Admin::AccessControl::SnapshotSerializer.new.as_json)
        end

        private

        def update_setting!
          ::AccessControlSetting.transaction do
            setting = ::AccessControlSetting.lock.find(::AccessControlSetting.current.id)
            before = setting.attributes.slice(*FIELDS)
            setting.update!(setting_params.merge(updated_by: current_user))
            record_audit!(setting, before)
          end
        end

        def setting_params = params.expect(access_control_setting: FIELDS.map(&:to_sym))

        def record_audit!(setting, before)
          after = setting.attributes.slice(*FIELDS)
          return if before == after

          ::Access::AuditTrail.record!(actor: current_user, entity: setting, action_code: 'access_rule_changed',
                                       request_id: request.request_id, changes: { before:, after: })
        end
      end
    end
  end
end
