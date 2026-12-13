# frozen_string_literal: true

module Api
  module V1
    module Admin
      # "Approve all candidates" on the Ready for approval list: start a batch
      # (`create`, queued, 202) and follow it (`show`).
      class DocumentApprovalsController < ProtectedStaffController
        include DocumentApprovalScope
        include IdempotentRequestHandling

        def show
          authorize ::DocumentApprovalBatch, policy_class: ::Admin::DocumentApprovalPolicy
          batch = policy_scope(::DocumentApprovalBatch, policy_scope_class: ::Admin::DocumentApprovalPolicy::Scope)
                  .includes(items: :candidate).find_by!(public_id: params.expect(:id))
          render_success(data: ::Admin::DocumentApprovals::BatchSerializer.new(batch, items: true).as_json)
        end

        def create
          authorize ::DocumentApprovalBatch, policy_class: ::Admin::DocumentApprovalPolicy
          fingerprint = Digest::SHA256.hexdigest(approval_params.to_h.to_json)
          render_idempotent_response(scope: 'admin.document_approvals.create', subject: current_user, fingerprint:,
                                     required: true) do
            success_payload(data: ::Admin::DocumentApprovals::BatchSerializer.new(create_batch!).as_json,
                            status: :accepted)
          end
        end

        private

        def create_batch!
          ::Admin::DocumentApprovals::CreateService.call(
            actor: current_user, campaign: campaign_selection.campaign, request_id: request.request_id,
            choice: ::Admin::DocumentApprovals::Choice.new(scope: candidate_scope, params: approval_params)
          )
        end

        def approval_params
          @approval_params ||= params.expect(document_approval: [{ candidate_ids: [], evidence: {} }])
        end
      end
    end
  end
end
