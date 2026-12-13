# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # Approves each queued candidate of a batch in turn, each in their own
    # transaction with their item, so one refused candidate never stops the rest
    # and a retried job carries on where it stopped. A refusal is recorded as
    # skipped with its code; an unexpected error too, reported for the developers.
    class RunService < ApplicationService
      UNEXPECTED_ERROR = 'unexpected_error'

      def initialize(batch:)
        @batch = batch
      end

      def call
        return if @batch.status == 'completed'

        @batch.update!(status: 'running', started_at: @batch.started_at || Time.current)
        @batch.items.queued.includes(:candidate).to_a.each { |item| process(item) }
        @batch.update!(status: 'completed', completed_at: Time.current)
      end

      private

      def process(item)
        DocumentApprovalBatch.transaction do
          finish!(item, **approve(item.candidate).to_h)
        end
      rescue BaseError => e
        finish!(item, skip_reason: e.code)
      rescue StandardError => e
        Rails.error.report(e, context: { document_approval_batch_id: @batch.id, item_id: item.id })
        finish!(item, skip_reason: UNEXPECTED_ERROR)
      end

      def approve(candidate)
        ApproveCandidateService.call(actor: @batch.created_by, candidate:, evidence: @batch.evidence,
                                     request_id: "#{@batch.request_id}:#{candidate.public_id}")
      end

      # Counted from the items, so the totals stay right whatever a retry repeats.
      def finish!(item, skip_reason:, stage_code: nil)
        DocumentApprovalBatch.transaction do
          item.reload.update!(status: skip_reason ? 'skipped' : 'approved', skip_reason:, stage_code:,
                              processed_at: Time.current)
          counts = @batch.items.unscope(:order).group(:status).count
          @batch.reload.update!(approved_count: counts.fetch('approved', 0), skipped_count: counts.fetch('skipped', 0))
        end
      end
    end
  end
end
