# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The confirm popup of "Approve all candidates"
      # (Admin::DocumentApprovals::PreviewService). Changes nothing.
      class DocumentApprovalPreviewsController < ProtectedStaffController
        include DocumentApprovalScope

        def create
          authorize ::DocumentApprovalBatch, :preview?, policy_class: ::Admin::DocumentApprovalPolicy
          query = ready_query(params.fetch(:document_approval, {}))
          render_success(data: ::Admin::DocumentApprovals::PreviewService.call(query:))
        end
      end
    end
  end
end
