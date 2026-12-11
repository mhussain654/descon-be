# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # One bulk stage update: who ran it, from and to which stage, the values set
    # for all, progress, and (with `items: true`) each candidate's result.
    class BatchSerializer
      # `stages`: workflow stages by code, passed in by a list so it looks them up once.
      def initialize(batch, items: false, stages: nil)
        @batch = batch
        @items = items
        @stages = stages
      end

      def as_json(*)
        json = summary.merge(progress)
        @items ? json.merge(items: @batch.items.map { |item| item_json(item) }) : json
      end

      private

      def summary
        { id: @batch.public_id, status: @batch.status, created_by: ::Users::ActorReference.call(@batch.created_by),
          from_stage: stage(@batch.from_stage_code), to_stage: stage(@batch.to_stage_code),
          evidence: @batch.evidence, note: @batch.note }
      end

      def progress
        { candidate_count: @batch.candidate_count, moved_count: @batch.moved_count,
          skipped_count: @batch.skipped_count, processed_count: @batch.processed_count,
          created_at: @batch.created_at, started_at: @batch.started_at, completed_at: @batch.completed_at }
      end

      def stage(code) = { code:, name: stages[code] && Stages.stage_name(stages[code]) }

      def stages
        @stages ||= WorkflowStage.where(code: [@batch.from_stage_code, @batch.to_stage_code]).index_by(&:code)
      end

      def item_json(item)
        candidate = item.candidate
        { candidate: { id: candidate.public_id, full_name: candidate.full_name,
                       cnic: ::Candidates::CnicNormalizer.call(candidate.cnic),
                       registration_number: item.candidate_assignment.registration_number },
          status: item.status, skip_reason: item.skip_reason, processed_at: item.processed_at }
      end
    end
  end
end
