# frozen_string_literal: true

module Admin
  module BulkSms
    # One bulk SMS batch with its per-status SMS counts. `counts` is passed in
    # (grouped for the whole page by the controller) so a list never runs one
    # count query per batch.
    class BatchSerializer
      def initialize(batch, counts:)
        @batch = batch
        @counts = counts
      end

      def as_json(*)
        identity.merge(
          counts: CandidateSmsDelivery::STATUSES.index_with { |status| @counts.fetch(status, 0) },
          send_interval_seconds: @batch.send_interval_seconds,
          sends_until: @batch.sends_until.utc.iso8601,
          created_by: { id: @batch.created_by.public_id, role: @batch.created_by.role },
          created_at: @batch.created_at.utc.iso8601
        )
      end

      private

      def identity
        {
          id: @batch.public_id, message_code: @batch.message_code, message_name: @batch.message_name,
          workflow_stage_code: @batch.workflow_stage_code, filters: @batch.filters,
          requested_limit: @batch.requested_limit, selected_count: @batch.selected_count
        }
      end
    end
  end
end
