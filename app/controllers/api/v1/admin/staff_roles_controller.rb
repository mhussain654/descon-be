# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The tiers the signed-in staff member may give on the Users page: active
      # ones at or below their own rank, never the developer tier. Tiers a
      # developer added appear here with their own names.
      class StaffRolesController < ProtectedStaffController
        def index
          authorize ::Role, :index?, policy_class: ::Admin::StaffRolePolicy
          roles = policy_scope(::Role, policy_scope_class: ::Admin::StaffRolePolicy::Scope).order(rank: :desc)
          render_success(data: roles.map { |role| role_json(role) })
        end

        private

        def role_json(role) = { code: role.code, name: role.name_for, rank: role.rank, scope_kind: role.scope_kind }
      end
    end
  end
end
