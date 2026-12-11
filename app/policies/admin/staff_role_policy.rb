# frozen_string_literal: true

module Admin
  # The tiers a staff member may give on the Users page: anyone who manages
  # staff users, and only active tiers at or below their own rank -- never the
  # developer tier, which is given only from the Rails console.
  class StaffRolePolicy < ApplicationPolicy
    def index? = permission_granted?('manage_staff_users')

    class Scope < ApplicationPolicy::Scope
      def resolve
        return scope.none unless user&.authorization_active? && user.permission?('manage_staff_users')

        scope.active.where(code: user.visible_staff_role_codes).where.not(code: ::Role::DEVELOPER)
      end
    end
  end
end
