# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The confirm popup of the Bulk stage update page: what moving the ticked
      # candidates would do (Admin::BulkStageUpdates::PreviewService). Changes nothing.
      class BulkStageUpdatePreviewsController < ProtectedStaffController
        def create
          authorize ::BulkStageUpdate, :preview?, policy_class: ::Admin::BulkStageUpdatePolicy
          choice = ::Admin::BulkStageUpdates::Choice.new(scope: candidate_scope, params: preview_params)
          choice.validate!
          render_success(data: ::Admin::BulkStageUpdates::PreviewService.call(choice:))
        end

        private

        def preview_params
          params.expect(bulk_stage_update: [:from_stage_code, :to_stage_code, :note,
                                            { candidate_ids: [], evidence: {} }])
        end

        def candidate_scope
          campaign_selection.apply(policy_scope(::Candidate, policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope))
        end
      end
    end
  end
end
