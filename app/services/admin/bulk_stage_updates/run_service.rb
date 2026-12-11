# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # Moves each queued candidate of a bulk stage update in turn (CandidateMove),
    # each in its own transaction with their item, so one refused candidate
    # never stops the rest and a retried job picks up where it stopped without
    # moving anyone twice. A refused move is recorded as skipped with its error
    # code; an unexpected error too (as `unexpected_error`), reported for the
    # developers, so the page always finishes.
    class RunService < ApplicationService
      UNEXPECTED_ERROR = 'unexpected_error'

      def initialize(bulk_stage_update:)
        @batch = bulk_stage_update
      end

      def call
        return if @batch.status == 'completed'

        @batch.update!(status: 'running', started_at: @batch.started_at || Time.current)
        @batch.items.queued.includes(:candidate).find_each(order: :asc) { |item| process(item) }
        @batch.update!(status: 'completed', completed_at: Time.current)
      end

      private

      def process(item)
        BulkStageUpdate.transaction do
          CandidateMove.call(actor: @batch.created_by, candidate: item.candidate, bulk_stage_update: @batch,
                             request_id: "#{@batch.request_id}:#{item.candidate.public_id}")
          finish!(item, status: 'moved')
        end
      rescue BaseError => e
        skip!(item, e.code)
      rescue StandardError => e
        Rails.error.report(e, context: { bulk_stage_update_id: @batch.id, item_id: item.id })
        skip!(item, UNEXPECTED_ERROR)
      end

      def skip!(item, reason)
        BulkStageUpdate.transaction { finish!(item, status: 'skipped', skip_reason: reason) }
      end

      # Counted from the items, so the totals stay right whatever a retry repeats.
      def finish!(item, status:, skip_reason: nil)
        item.update!(status:, skip_reason:, processed_at: Time.current)
        counts = @batch.items.unscope(:order).group(:status).count
        @batch.update!(moved_count: counts.fetch('moved', 0), skipped_count: counts.fetch('skipped', 0))
      end
    end
  end
end
