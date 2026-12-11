# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # Runs a bulk stage update (RunService). Safe to run again: only items still
    # queued are moved.
    class RunJob < ApplicationJob
      queue_as :default

      discard_on ActiveRecord::RecordNotFound

      def perform(bulk_stage_update_id)
        RunService.call(bulk_stage_update: ::BulkStageUpdate.find(bulk_stage_update_id))
      end
    end
  end
end
