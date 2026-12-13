# frozen_string_literal: true

module Admin
  class CandidateBankDetailPolicy < ApplicationPolicy
    def show?
      view_masked?
    end

    def access_proof?
      view_unmasked?
    end

    # The final decision: managing payments or, while two-step approval is on, approving documents.
    def verify?
      permission_granted?('manage_payments') || document_approver?
    end

    # Rejecting, with a reason, belongs to either step, as for a document.
    def reject?
      view_unmasked?
    end

    # Marking them ready for approval.
    def check?
      document_checker?
    end

    # Reviewing means comparing the full account number with the proof, so
    # whoever marks bank details ready sees both. Each full view is audited.
    def view_unmasked?
      permission_granted?('manage_payments') || document_checker?
    end

    def view_masked?
      permission_granted?('view_payments') || view_unmasked?
    end

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('view_payments') || permission_granted?('manage_payments')

        data_scope.assignment_records(scope.current_version)
      end
    end
  end
end
