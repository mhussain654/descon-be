# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Bulk stage updates (docs/bulk-stage-update-plan.md): the history, newest
      # first, in the working campaign (`index`), one batch's progress and each
      # candidate's result (`show`), and moving the ticked candidates (`create`,
      # queued, 202). The candidates to tick are BulkStageUpdateCandidatesController's;
      # the confirm popup's summary is BulkStageUpdatePreviewsController's.
      class BulkStageUpdatesController < ProtectedStaffController
        include IdempotentRequestHandling
        include PageParameters

        PAGE_SIZE = 20

        def index
          authorize ::BulkStageUpdate, policy_class: ::Admin::BulkStageUpdatePolicy
          page = page_param(:number) || 1
          render_collection(data: history_page(page), pagination: pagination(page, PAGE_SIZE, history.count))
        end

        def show
          authorize ::BulkStageUpdate, policy_class: ::Admin::BulkStageUpdatePolicy
          batch = history.includes(:created_by, items: %i[candidate candidate_assignment])
                         .find_by!(public_id: params.expect(:id))
          render_success(data: serialized(batch, items: true))
        end

        def create
          authorize ::BulkStageUpdate, policy_class: ::Admin::BulkStageUpdatePolicy
          fingerprint = Digest::SHA256.hexdigest(bulk_stage_update_params.to_h.to_json)
          render_idempotent_response(scope: 'admin.bulk_stage_updates.create', subject: current_user,
                                     fingerprint:, required: true) do
            success_payload(data: serialized(create_batch!), status: :accepted)
          end
        end

        private

        def history_page(page)
          stages = ::WorkflowStage.all.index_by(&:code)
          history.includes(:created_by).newest_first.offset((page - 1) * PAGE_SIZE).limit(PAGE_SIZE)
                 .map { |record| serialized(record, stages:) }
        end

        def create_batch!
          ::Admin::BulkStageUpdates::CreateService.call(
            actor: current_user, campaign: campaign_selection.campaign, request_id: request.request_id,
            choice: ::Admin::BulkStageUpdates::Choice.new(scope: candidate_scope, params: bulk_stage_update_params)
          )
        end

        def bulk_stage_update_params
          @bulk_stage_update_params ||= params.expect(
            bulk_stage_update: [:from_stage_code, :to_stage_code, :note, { candidate_ids: [], evidence: {} }]
          )
        end

        def candidate_scope
          campaign_selection.apply(policy_scope(::Candidate, policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope))
        end

        def history
          campaign_selection.apply_to_campaign_records(
            policy_scope(::BulkStageUpdate, policy_scope_class: ::Admin::BulkStageUpdatePolicy::Scope),
            owner: :created_by
          )
        end

        def serialized(batch, **)
          ::Admin::BulkStageUpdates::BatchSerializer.new(batch, **).as_json
        end
      end
    end
  end
end
