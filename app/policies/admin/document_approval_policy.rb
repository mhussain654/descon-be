# frozen_string_literal: true

module Admin
  # The Ready for approval list and "Approve N candidates", both only while
  # two-step approval is on and only for approvers. Approving a whole list takes
  # its own permission (Bulk document approval) and, as it also moves
  # candidates to their medical, `manage_workflow` too.
  class DocumentApprovalPolicy < ApplicationPolicy
    def candidates? = document_approver?
    def show? = document_approver?

    def create?
      document_approver? && permission_granted?('manage_workflow') &&
        permission_granted?('bulk_approve_candidate_documents')
    end

    def preview? = create?

    class Scope < Scope
      # A staff member follows the batches they started.
      def resolve
        return scope.none unless permission_granted?('approve_candidate_documents')

        scope.where(created_by: user)
      end
    end
  end
end
