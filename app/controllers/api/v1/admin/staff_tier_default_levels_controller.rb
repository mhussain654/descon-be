# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Sets one tier's default level per module ({ module_code => level }, null
      # or none clearing it) from the developer's access control page.
      class StaffTierDefaultLevelsController < ProtectedStaffController
        def update
          authorize :access_control, :update?, policy_class: ::Admin::AccessControlPolicy
          role = ::Role.find_by!(code: params.expect(:staff_tier_code))
          ::Access::TierDefaultsService.call(actor: current_user, role:, levels: levels_param,
                                             request_id: request.request_id)
          render_success(data: ::Admin::AccessControl::SnapshotSerializer.new.as_json)
        end

        private

        def levels_param
          levels = params.require(:default_levels)[:levels]
          raise ValidationError.new(field: 'default_levels.levels') unless levels.is_a?(ActionController::Parameters)

          levels.to_unsafe_h.each do |code, level|
            raise ValidationError.new(field: "defaults.#{code}") unless level.nil? || level.is_a?(String)
          end
        end
      end
    end
  end
end
