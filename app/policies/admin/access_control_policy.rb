# frozen_string_literal: true

module Admin
  # The developer's access control page: tiers, tier defaults, modules and the
  # access rules. Only a developer account, even if developer tools were handed
  # to someone else: these settings decide everyone's access, the developer's own
  # tier's included.
  class AccessControlPolicy < ApplicationPolicy
    def show? = developer?
    def update? = developer?

    private

    def developer? = permission_granted?('manage_access_control') && user.role == Role::DEVELOPER
  end
end
