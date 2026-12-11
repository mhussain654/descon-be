# frozen_string_literal: true

module Admin
  # The Bulk stage update page: read on its module (`view_bulk_stage_updates`)
  # shows the history of batches; write (`bulk_update_workflow_stage`) lists the
  # candidates to move, previews and runs a batch. Moving also takes
  # `manage_workflow`, the same as moving one candidate, which each move checks
  # again. Developer-only until a developer hands the module on.
  class BulkStageUpdatePolicy < ApplicationPolicy
    def index? = viewer?
    def show? = viewer?
    def create? = mover?
    def candidates? = mover?
    def preview? = mover?

    private

    def viewer? = permission_granted?('view_bulk_stage_updates')

    def mover? = permission_granted?('bulk_update_workflow_stage') && permission_granted?('manage_workflow')

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('view_bulk_stage_updates')

        data_scope.campaign_records(scope.all, owner: :created_by)
      end
    end
  end
end
