# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Changes which levels a module offers and whether it is in use, from the
      # developer's access control page.
      class AccessModulesController < ProtectedStaffController
        def update
          authorize :access_control, :update?, policy_class: ::Admin::AccessControlPolicy
          ::Access::ModuleSettingsService.call(actor: current_user, request_id: request.request_id,
                                               access_module: ::AccessModule.find_by!(code: params.expect(:code)),
                                               attributes: module_params)
          render_success(data: ::Admin::AccessControl::SnapshotSerializer.new.as_json)
        end

        private

        def module_params = params.expect(access_module: [:active, { allowed_levels: [] }]).to_h
      end
    end
  end
end
