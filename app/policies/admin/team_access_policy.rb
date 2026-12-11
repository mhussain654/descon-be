# frozen_string_literal: true

module Admin
  # The Team access page: who may see the people below them (team
  # assignments read) and change their access (team assignments write, plus
  # the delegation rules in Access::Delegation and Access::GrantService).
  class TeamAccessPolicy < ApplicationPolicy
    def index? = permission_granted?('view_team_access')

    def show? = index? && manages_record?

    def update? = permission_granted?('manage_team_access') && manages_record?

    private

    def manages_record? = Access::Delegation.new(user).manages?(record)

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('view_team_access')

        Access::Delegation.new(user).team(scope)
      end
    end
  end
end
