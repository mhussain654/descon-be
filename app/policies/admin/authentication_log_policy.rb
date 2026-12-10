# frozen_string_literal: true

module Admin
  # Authorizes reading who signed in and when (staff logins, candidate OTPs
  # and app use): developers only (the developer-only
  # `view_authentication_logs` permission).
  class AuthenticationLogPolicy < ApplicationPolicy
    def index? = permission_granted?('view_authentication_logs')

    def show? = index?

    # Every row for staff with the sign-in logs; candidate rows narrowed to
    # the candidates they cover.
    class Scope < ApplicationPolicy::Scope
      def resolve
        return scope.none unless permission_granted?('view_authentication_logs')

        # Candidate sign-ins only for the candidates this person covers.
        scope.all.klass <= ::Candidate ? data_scope.candidates(scope) : scope
      end
    end
  end
end
