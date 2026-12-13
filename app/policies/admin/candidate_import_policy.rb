# frozen_string_literal: true

module Admin
  class CandidateImportPolicy < ApplicationPolicy
    def index?
      permission_granted?('view_candidate_imports')
    end

    def show?
      index?
    end

    # An import adds candidates, so it needs both.
    def create?
      permission_granted?('import_candidates') && permission_granted?('manage_candidates')
    end

    alias preflight? create?
    alias commit? create?
    alias error_export? show?
    alias retry? create?

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('view_candidate_imports')

        scope.where(actor: user)
      end
    end
  end
end
