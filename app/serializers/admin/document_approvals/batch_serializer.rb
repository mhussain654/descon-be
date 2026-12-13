# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # An "Approve all candidates" batch: progress and each candidate's result.
    class BatchSerializer
      def initialize(batch, items: false)
        @batch = batch
        @items = items
      end

      def as_json(*)
        json = { id: @batch.public_id, status: @batch.status, candidate_count: @batch.candidate_count,
                 approved_count: @batch.approved_count, skipped_count: @batch.skipped_count,
                 processed_count: @batch.processed_count, created_at: @batch.created_at,
                 completed_at: @batch.completed_at }
        @items ? json.merge(items: @batch.items.map { |item| item_json(item) }) : json
      end

      private

      def item_json(item)
        { candidate: { id: item.candidate.public_id, full_name: item.candidate.full_name },
          status: item.status, skip_reason: item.skip_reason,
          stage: item.stage_code && { code: item.stage_code, name: stages[item.stage_code]&.name_for } }
      end

      def stages = @stages ||= WorkflowStage.where(code: @batch.items.filter_map(&:stage_code).uniq).index_by(&:code)
    end
  end
end
