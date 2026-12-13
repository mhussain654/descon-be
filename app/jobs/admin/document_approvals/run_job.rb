# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # Runs an "Approve all candidates" batch (RunService). Safe to run again:
    # only items still queued are approved.
    class RunJob < ApplicationJob
      queue_as :default

      discard_on ActiveRecord::RecordNotFound

      def perform(batch_id)
        RunService.call(batch: ::DocumentApprovalBatch.find(batch_id))
      end
    end
  end
end
