# frozen_string_literal: true

module Admin
  class CandidateDocumentPolicy < ApplicationPolicy
    def access?
      permission_granted?('manage_candidate_documents')
    end

    # The final decision. With two-step approval on it is an approver's, who may
    # take it whether or not the document was marked ready first.
    def verify?
      two_step_approval? ? document_approver? : access?
    end

    # Marking a document ready for approval: only while two-step approval is on.
    def check?
      access? && two_step_approval?
    end

    def reject?
      access?
    end

    def extraction?
      access?
    end

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('manage_candidate_documents')

        data_scope.assignment_records(scope.current_version.joins(:submission_item).distinct)
      end
    end

    private

    def two_step_approval? = AppFeatureSetting.enabled?(:document_approval)
  end
end
