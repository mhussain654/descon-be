# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The developer's access control page, all in one read: tiers, modules,
      # each tier's default levels and the access rules.
      class AccessControlsController < ProtectedStaffController
        def show
          authorize :access_control, :show?, policy_class: ::Admin::AccessControlPolicy
          render_success(data: ::Admin::AccessControl::SnapshotSerializer.new.as_json)
        end
      end
    end
  end
end
